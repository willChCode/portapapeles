import Cocoa
import SwiftUI
import SwiftData
import Observation

/// ViewModel responsivo para la interfaz del Administrador de Portapapeles.
/// Utiliza la macro `@Observable` nativa de Swift 5.9+ para un rendimiento óptimo.
@Observable
public final class ClipboardViewModel {
    
    public enum ViewTab: String, CaseIterable {
        case history = "Historial"
        case favorites = "Favoritos"
    }
    
    /// Pestaña activa (Historial o Favoritos).
    public var selectedTab: ViewTab = .history
    
    /// Carpeta actualmente seleccionada en la vista de Favoritos (nil = Todas).
    public var selectedFolder: String? = nil
    
    /// Carpetas creadas manualmente por el usuario.
    public var customFolders: Set<String> = []
    
    /// Texto ingresado en el buscador superior.
    public var searchText: String = ""
    
    /// Elementos seleccionados para pegado múltiple.
    public var multiSelectedItems: [PersistentIdentifier] = []
    
    public func resetState() {
        selectedTab = .history
        selectedFolder = nil
        searchText = ""
        multiSelectedItems.removeAll()
    }
    
    public init() {}
    
    /// Filtra la lista de elementos persistidos en memoria de forma reactiva.
    public func filteredItems(_ items: [ClipboardItem]) -> [ClipboardItem] {
        var result = items
        
        // 1. Filtrar por pestaña (Historial o Favoritos)
        if selectedTab == .favorites {
            result = result.filter { $0.isFavorite }
            
            // 2. Filtrar por carpeta si está seleccionada
            if let folder = selectedFolder {
                result = result.filter { $0.folderName == folder }
            }
        }
        
        // 3. Filtrar por búsqueda de texto
        if !searchText.isEmpty {
            result = result.filter { item in
                item.content.localizedCaseInsensitiveContains(searchText) ||
                item.type.displayName.localizedCaseInsensitiveContains(searchText) ||
                (item.folderName?.localizedCaseInsensitiveContains(searchText) ?? false)
            }
        }
        
        return result
    }
    
    /// Obtiene las carpetas disponibles entre los favoritos guardados y las creadas por el usuario.
    public func availableFolders(_ items: [ClipboardItem]) -> [String] {
        let favoriteItems = items.filter { $0.isFavorite }
        var foldersSet = customFolders
        
        for item in favoriteItems {
            if let folder = item.folderName, !folder.isEmpty {
                foldersSet.insert(folder)
            } else {
                foldersSet.insert("General")
            }
        }
        
        return Array(foldersSet).sorted()
    }
    
    /// Crea una nueva carpeta y opcionalmente se la asigna a un elemento.
    public func createOrAssignFolder(name: String, for item: ClipboardItem?) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        customFolders.insert(trimmed)
        selectedFolder = trimmed
        if let item = item {
            setFolder(item: item, folderName: trimmed)
        }
    }
    
    /// Alterna el estado de favorito de un elemento.
    public func toggleFavorite(_ item: ClipboardItem) {
        Task {
            await ClipboardMonitorService.shared.toggleFavorite(item: item)
        }
    }
    
    /// Asigna una carpeta a un elemento.
    public func setFolder(item: ClipboardItem, folderName: String?) {
        if let folder = folderName {
            customFolders.insert(folder)
        }
        Task {
            await ClipboardMonitorService.shared.setFolder(item: item, folderName: folderName)
        }
    }
    
    /// Proceso de inyección al seleccionar un ítem de la lista:
    /// 1. Copia el contenido seleccionado al NSPasteboard general.
    /// 2. Desactiva (oculta) la aplicación para retornar el foco a la aplicación anterior del usuario.
    /// 3. Simula una pulsación de tecla virtual Cmd + V en la aplicación receptora.
    @MainActor
    public func selectItem(_ item: ClipboardItem) {
        // 1. Copiar al portapapeles del sistema
        ClipboardMonitorService.shared.copyToClipboard(item: item)
        
        // 2. Cerrar el popover del menú de la barra de estado y retirar foco
        AppDelegate.shared?.closePopover()
        NSApp.hide(nil)
        
        // 3. Pegar automáticamente mediante simulación de eventos sintéticos si está habilitado
        if UserDefaults.standard.object(forKey: "autoPaste") == nil || UserDefaults.standard.bool(forKey: "autoPaste") {
            // Un pequeño retraso cooperativo permite que NSApp.hide termine su animación 
            // y que macOS devuelva el foco a la app anterior, sin bloquear el hilo principal.
            Task {
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
                ClipboardMonitorService.shared.paste()
            }
        }
    }
    
    /// Alterna la selección múltiple de un elemento.
    @MainActor
    public func toggleMultiSelection(for item: ClipboardItem) {
        if let index = multiSelectedItems.firstIndex(of: item.id) {
            multiSelectedItems.remove(at: index)
        } else {
            if multiSelectedItems.count < 10 {
                multiSelectedItems.append(item.id)
            }
        }
    }
    
    /// Pega todos los elementos seleccionados múltiplemente.
    @MainActor
    public func pasteMultiSelectedItems(allItems: [ClipboardItem]) {
        guard !multiSelectedItems.isEmpty else { return }
        
        let itemsToPaste = multiSelectedItems.compactMap { id in allItems.first(where: { $0.id == id }) }
        
        multiSelectedItems.removeAll()
        AppDelegate.shared?.closePopover()
        NSApp.hide(nil)
        
        let autoPaste = UserDefaults.standard.object(forKey: "autoPaste") == nil || UserDefaults.standard.bool(forKey: "autoPaste")
        
        Task {
            var currentTextGroup: [String] = []
            
            for item in itemsToPaste {
                if let imageData = item.imageData {
                    // Si hay textos acumulados, pegarlos primero
                    if !currentTextGroup.isEmpty {
                        await pasteTextGroup(currentTextGroup, autoPaste: autoPaste)
                        currentTextGroup.removeAll()
                    }
                    // Pegar la imagen de forma secuencial
                    await pasteImage(imageData, autoPaste: autoPaste)
                } else {
                    currentTextGroup.append(item.content)
                }
            }
            
            // Pegar cualquier texto sobrante
            if !currentTextGroup.isEmpty {
                await pasteTextGroup(currentTextGroup, autoPaste: autoPaste)
            }
        }
    }
    
    @MainActor
    private func pasteTextGroup(_ texts: [String], autoPaste: Bool) async {
        let combined = texts.joined(separator: "\n\n")
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(combined, forType: .string)
        ClipboardMonitorService.shared.changeCount = pb.changeCount
        
        if autoPaste {
            ClipboardMonitorService.shared.paste()
            try? await Task.sleep(nanoseconds: 250_000_000) // 250ms para asegurar que la app receptora procese el texto
        }
    }
    
    @MainActor
    private func pasteImage(_ imageData: Data, autoPaste: Bool) async {
        let pb = NSPasteboard.general
        pb.clearContents()
        
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let tempFile = tempDir.appendingPathComponent("Imagen_Copiada_\(UUID().uuidString).png")
        do {
            var finalData = imageData
            if let bitmap = NSBitmapImageRep(data: imageData),
               let pngData = bitmap.representation(using: .png, properties: [:]) {
                finalData = pngData
            }
            try finalData.write(to: tempFile)
            pb.writeObjects([tempFile as NSURL])
        } catch {
            pb.setData(imageData, forType: .tiff)
        }
        
        ClipboardMonitorService.shared.changeCount = pb.changeCount
        
        if autoPaste {
            ClipboardMonitorService.shared.paste()
            try? await Task.sleep(nanoseconds: 400_000_000) // 400ms de pausa fuerte para imágenes pesadas
        }
    }
    
    /// Elimina todo el historial del portapapeles en segundo plano.
    public func clearHistory() {
        Task {
            await ClipboardMonitorService.shared.clearHistory()
        }
    }
    
    /// Cierra completamente la aplicación.
    public func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}
