import SwiftUI
import SwiftData

// Extensión para definir nuestra notificación personalizada de atajo global.
extension Notification.Name {
    public static let toggleClipboardWindow = Notification.Name("toggleClipboardWindow")
}

@main
struct ClipboardApp: App {
    // Adaptador de AppDelegate para poder manejar NSStatusItem y NSPopover con total control
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        // Usamos un Settings vacío para que no se abra ninguna ventana principal al iniciar
        Settings {
            EmptyView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    public static private(set) var shared: AppDelegate?
    var statusItem: NSStatusItem?
    let popover = NSPopover()
    var container: ModelContainer?
    var settingsWindow: NSWindow?
    
    override init() {
        super.init()
        AppDelegate.shared = self
    }
    
    public func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }
    
    public func openSettingsWindow() {
        if settingsWindow == nil {
            let settingsView = SettingsView()
            let hostingController = NSHostingController(rootView: settingsView)
            
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 440),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.center()
            window.title = "Ajustes"
            window.titlebarAppearsTransparent = true
            window.backgroundColor = .white
            window.contentViewController = hostingController
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Solicitar permisos de Accesibilidad al iniciar para que funcione el pegado automático
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        let isAccessibilityEnabled = AXIsProcessTrustedWithOptions(options)
        if !isAccessibilityEnabled {
            print("⚠️ Permisos de accesibilidad denegados. El pegado automático no funcionará hasta que se habiliten.")
        }
        
        // Inicializar SwiftData manualmente
        do {
            // Intentar crear el contenedor con configuración por defecto (persistente)
            let config = ModelConfiguration(isStoredInMemoryOnly: false)
            container = try ModelContainer(for: ClipboardItem.self, configurations: config)
        } catch {
            print("⚠️ Error al inicializar SwiftData: \(error). Limpiando almacén local y reintentando...")
            let storeURL = URL.applicationSupportDirectory.appending(path: "default.store")
            try? FileManager.default.removeItem(at: storeURL)
            container = try? ModelContainer(for: ClipboardItem.self)
        }
        
        guard let container = container else { return }
        
        // Iniciar el monitoreo activo del portapapeles general
        ClipboardMonitorService.shared.startMonitoring(with: container)
        
        // Configurar el Popover (Ventana flotante)
        let contentView = ContentView()
            .modelContainer(container)
        
        popover.contentViewController = NSHostingController(rootView: contentView)
        popover.behavior = .transient // Se cierra automáticamente al hacer clic en otra parte de la pantalla
        popover.contentSize = NSSize(width: 450, height: 550)
        popover.appearance = NSAppearance(named: .vibrantDark) // Fuerza el efecto cristal oscuro nativo de macOS
        popover.setValue(true, forKey: "shouldHideAnchor") // Oculta la flecha deformada
        
        // Configurar el icono permanente en la barra de menús
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            if let image = NSImage(systemSymbolName: "paperclip", accessibilityDescription: "Portapapeles") {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "📎"
            }
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        
        // Registrar el atajo global basado en UserDefaults
        registerGlobalHotkey()
        
        // Observar cambios en UserDefaults para actualizar el atajo en tiempo real
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged), name: UserDefaults.didChangeNotification, object: nil)
    }
    
    @objc func defaultsChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.registerGlobalHotkey()
        }
    }
    
    private var lastRegisteredShortcutData: Data?

    func registerGlobalHotkey() {
        var keyCode: UInt32 = 9 // V
        var modifiers: UInt32 = 768 // Cmd + Shift
        
        let data = UserDefaults.standard.data(forKey: "customOpenShortcut")
        
        // Solo registrar si los datos cambiaron para evitar llamadas excesivas
        if data == lastRegisteredShortcutData && lastRegisteredShortcutData != nil {
            return
        }
        self.lastRegisteredShortcutData = data
        
        if let data = data,
           let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data) {
            keyCode = UInt32(shortcut.keyCode)
            
            // We need to convert NSEvent.ModifierFlags to Carbon modifiers.
            // Maccy uses MASShortcut or Carbon directly.
            // Carbon modifiers: cmd=256, shift=512, option=2048, ctrl=4096
            var carbonModifiers: UInt32 = 0
            let flags = shortcut.eventModifiers
            if flags.contains(.command) { carbonModifiers |= 256 }
            if flags.contains(.shift) { carbonModifiers |= 512 }
            if flags.contains(.option) { carbonModifiers |= 2048 }
            if flags.contains(.control) { carbonModifiers |= 4096 }
            
            modifiers = carbonModifiers
        }
        
        GlobalHotkeyManager.shared.register(keyCode: keyCode, modifiers: modifiers) { [weak self] in
            self?.togglePopover(nil)
        }
    }
    
    @objc func togglePopover(_ sender: AnyObject?) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            let theme = UserDefaults.standard.string(forKey: "appTheme") ?? "dark"
            popover.appearance = NSAppearance(named: theme == "light" ? .vibrantLight : .vibrantDark)
            
            if let button = statusItem?.button {
                // Intentamos darle foco al buscador sin activar completamente la app para no robar el cursor de otras apps
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
                popover.contentViewController?.view.window?.makeKey()
            }
        }
    }
}
