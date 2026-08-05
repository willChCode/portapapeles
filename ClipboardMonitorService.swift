import Cocoa
import SwiftData
import Foundation

/// Actor en segundo plano de SwiftData para realizar operaciones de base de datos de forma segura
/// en un hilo secundario sin congelar la interfaz de usuario.
@ModelActor
public actor ClipboardModelActor {
    
    /// Inserta un nuevo elemento de portapapeles y aplica el límite automático de 50.
    public func insertAndPrune(content: String, imageData: Data? = nil) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty && imageData == nil { return }
        
        // 1. Obtener los elementos actuales ordenados de más reciente a más antiguo
        let fetchDescriptor = FetchDescriptor<ClipboardItem>(
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        
        do {
            let items = try modelContext.fetch(fetchDescriptor)
            
            // Deduplicación consecutiva: si el elemento más reciente es idéntico, no insertar.
            if let lastItem = items.first {
                if imageData != nil, lastItem.imageData == imageData { return }
                if imageData == nil, lastItem.content == trimmed { return }
            }
            
            // 2. Crear y guardar el nuevo elemento
            let newItem = ClipboardItem(content: trimmed, imageData: imageData)
            modelContext.insert(newItem)
            
            // 3. Aplicar límite estricto a los NO favoritos (los favoritos nunca se borran)
            let nonFavorites = items.filter { !$0.isFavorite }
            let maxCapacity = UserDefaults.standard.integer(forKey: "maxHistoryItems")
            let limit = maxCapacity <= 0 ? 50 : maxCapacity
            // Como 'items' no incluye el newItem recién insertado, sumamos 1 a la cuenta actual
            if nonFavorites.count + 1 > limit {
                let oldestFirst = nonFavorites.sorted(by: { $0.timestamp < $1.timestamp })
                let itemsToDelete = (nonFavorites.count + 1) - limit
                
                for i in 0..<itemsToDelete {
                    if i < oldestFirst.count {
                        modelContext.delete(oldestFirst[i])
                    }
                }
            }
            
            // Guardar cambios en el almacenamiento persistente
            try modelContext.save()
        } catch {
            print("⚠️ Error en ClipboardModelActor al guardar o purgar: \(error)")
        }
    }
    
    /// Vacía el historial de portapapeles (por defecto conserva los favoritos).
    public func clearAll(preserveFavorites: Bool = true) {
        do {
            if preserveFavorites {
                let fetchDescriptor = FetchDescriptor<ClipboardItem>(
                    predicate: #Predicate<ClipboardItem> { !$0.isFavorite }
                )
                let itemsToDelete = try modelContext.fetch(fetchDescriptor)
                for item in itemsToDelete {
                    modelContext.delete(item)
                }
            } else {
                try modelContext.delete(model: ClipboardItem.self)
            }
            try modelContext.save()
        } catch {
            print("⚠️ Error al limpiar el historial en SwiftData: \(error)")
        }
    }
    
    /// Alterna el estado de favorito de un elemento.
    public func toggleFavorite(itemId: UUID) {
        let fetchDescriptor = FetchDescriptor<ClipboardItem>(
            predicate: #Predicate<ClipboardItem> { $0.id == itemId }
        )
        do {
            if let item = try modelContext.fetch(fetchDescriptor).first {
                item.isFavorite.toggle()
                if item.isFavorite && (item.folderName == nil || item.folderName?.isEmpty == true) {
                    item.folderName = "General"
                }
                try modelContext.save()
            }
        } catch {
            print("⚠️ Error al cambiar estado de favorito: \(error)")
        }
    }
    
    /// Asigna una carpeta a un elemento.
    public func setFolder(itemId: UUID, folderName: String?) {
        let fetchDescriptor = FetchDescriptor<ClipboardItem>(
            predicate: #Predicate<ClipboardItem> { $0.id == itemId }
        )
        do {
            if let item = try modelContext.fetch(fetchDescriptor).first {
                item.folderName = folderName
                if folderName != nil {
                    item.isFavorite = true
                }
                try modelContext.save()
            }
        } catch {
            print("⚠️ Error al asignar carpeta: \(error)")
        }
    }
}

/// Servicio en segundo plano para escuchar el portapapeles general, filtrar duplicados y contraseñas,
/// y realizar pegados simulados con CGEvent.
public final class ClipboardMonitorService {
    public static let shared = ClipboardMonitorService()
    
    public var changeCount = NSPasteboard.general.changeCount
    private var monitoringTask: Task<Void, Never>?
    private var modelActor: ClipboardModelActor?
    
    private init() {}
    
    /// Inicializa el actor de fondo y comienza el ciclo de monitoreo.
    public func startMonitoring(with container: ModelContainer) {
        self.modelActor = ClipboardModelActor(modelContainer: container)
        
        // Detener monitoreo previo si existe
        stopMonitoring()
        
        // Ejecuta un bucle cooperativo en un hilo de fondo (background)
        monitoringTask = Task.detached(priority: .background) { [weak self] in
            while !Task.isCancelled {
                do {
                    // Frecuencia de muestreo configurable (0.5 segundos)
                    try await Task.sleep(nanoseconds: 500_000_000)
                    await self?.checkPasteboard()
                } catch {
                    break
                }
            }
        }
        
        print("🔍 Servicio de Monitoreo del Portapapeles iniciado.")
    }
    
    /// Detiene el ciclo de monitoreo en segundo plano.
    public func stopMonitoring() {
        monitoringTask?.cancel()
        monitoringTask = nil
    }
    
    /// Compara el changeCount del portapapeles e inserta nuevos elementos válidos.
    private func checkPasteboard() async {
        let pasteboard = NSPasteboard.general
        let currentChangeCount = pasteboard.changeCount
        
        guard currentChangeCount != changeCount else { return }
        changeCount = currentChangeCount
        
        // FILTRO DE SEGURIDAD: Ignorar si el portapapeles contiene datos marcados como sensibles (contraseñas, etc.)
        let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        if let types = pasteboard.types, types.contains(concealedType) {
            print("🔒 Contenido sensible omitido (ConcealedType).")
            return
        }
        
        // 1. Verificar si hay imagen
        if let image = pasteboard.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage,
           let tiffData = image.tiffRepresentation {
            if let bitmap = NSBitmapImageRep(data: tiffData),
               let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) {
                await modelActor?.insertAndPrune(content: "Imagen Copiada", imageData: jpegData)
            } else {
                await modelActor?.insertAndPrune(content: "Imagen Copiada", imageData: tiffData)
            }
            return
        }
        
        // 2. Obtener texto plano del portapapeles general
        if let text = pasteboard.string(forType: .string) {
            await modelActor?.insertAndPrune(content: text)
        }
    }
    
    /// Copia el elemento seleccionado de vuelta al portapapeles del sistema.
    public func copyToClipboard(item: ClipboardItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        
        if let imageData = item.imageData {
            pasteboard.setData(imageData, forType: .tiff)
        } else {
            pasteboard.setString(item.content, forType: .string)
        }
        
        // Actualizamos localmente changeCount para evitar auto-detectarlo como un nuevo elemento.
        self.changeCount = pasteboard.changeCount
    }
    
    private func isSandboxed() -> Bool {
        return ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }
    
    /// Simula el pegado automático simulando el atajo Command + V del teclado.
    /// Ejecutado en el MainActor para coordinar con el cierre de la ventana flotante.
    @MainActor
    public func paste() {
        if isSandboxed() {
            // Solución para Mac App Store (Sandbox habilitado): Ping al wCliply Helper
            print("🚀 Enviando ping al wCliply Helper para auto-pegar...")
            let notificationName = Notification.Name("com.solutiai.wcliply.helper.paste")
            DistributedNotificationCenter.default().postNotificationName(
                notificationName,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
        } else {
            // Solución de bajo nivel para Desarrollo Local / Distribución Directa (No Sandbox)
            let source = CGEventSource(stateID: .combinedSessionState)
            
            // Deshabilitar eventos locales del teclado mientras se pega para evitar interferencias
            source?.setLocalEventsFilterDuringSuppressionState([.permitLocalMouseEvents, .permitSystemDefinedEvents],
                                                               state: .eventSuppressionStateSuppressionInterval)
            
            let vCode: CGKeyCode = 0x09 // Tecla 'V'
            let cmdFlag = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x000008)
            
            guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vCode, keyDown: true) else {
                return
            }
            keyDown.flags = cmdFlag
            
            guard let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vCode, keyDown: false) else {
                return
            }
            keyUp.flags = cmdFlag
            
            // Publicar eventos en la sesión actual
            keyDown.post(tap: .cgSessionEventTap)
            keyUp.post(tap: .cgSessionEventTap)
        }
    }
    
    /// Elimina el historial del portapapeles a través del actor de fondo (preservando favoritos por defecto).
    public func clearHistory(preserveFavorites: Bool = true) async {
        await modelActor?.clearAll(preserveFavorites: preserveFavorites)
    }
    
    /// Alterna el estado de favorito de un elemento.
    public func toggleFavorite(item: ClipboardItem) async {
        await modelActor?.toggleFavorite(itemId: item.id)
    }
    
    /// Asigna o cambia la carpeta de un elemento.
    public func setFolder(item: ClipboardItem, folderName: String?) async {
        await modelActor?.setFolder(itemId: item.id, folderName: folderName)
    }
}
