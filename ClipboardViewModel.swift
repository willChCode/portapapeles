import Cocoa
import SwiftUI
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
            ClipboardMonitorService.shared.paste()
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
