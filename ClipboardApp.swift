import SwiftUI
import SwiftData

// Extensión para definir nuestra notificación personalizada de atajo global.
extension Notification.Name {
    public static let toggleClipboardWindow = Notification.Name("toggleClipboardWindow")
    public static let clipboardWindowOpened = Notification.Name("clipboardWindowOpened")
    public static let clipboardWindowClosed = Notification.Name("clipboardWindowClosed")
}

class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool {
        return true
    }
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
    var mainWindow: NSPanel?
    var container: ModelContainer?
    var settingsWindow: NSWindow?
    var eventMonitor: Any?
    var localEventMonitor: Any?
    
    override init() {
        super.init()
        AppDelegate.shared = self
    }
    
    public func closePopover() {
        if let mainWindow = mainWindow, mainWindow.isVisible {
            NotificationCenter.default.post(name: .clipboardWindowClosed, object: nil)
            
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.15
                mainWindow.animator().alphaValue = 0.0
            }, completionHandler: {
                mainWindow.orderOut(nil)
                mainWindow.alphaValue = 1.0 // Restore for next time
                if let monitor = self.eventMonitor {
                    NSEvent.removeMonitor(monitor)
                    self.eventMonitor = nil
                }
                if let localMonitor = self.localEventMonitor {
                    NSEvent.removeMonitor(localMonitor)
                    self.localEventMonitor = nil
                }
            })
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
            
            // Forzar centrado manual exacto y bajarlo bastante
            if let screen = NSScreen.main {
                let x = screen.visibleFrame.midX - (window.frame.width / 2)
                let y = screen.visibleFrame.midY - (window.frame.height / 2) - 100 // 100 pts por debajo del centro exacto
                window.setFrameOrigin(NSPoint(x: x, y: y))
            }
            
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
        
        // Configurar el NSPanel (Ventana flotante principal)
        let contentView = ContentView()
            .modelContainer(container)
        
        let hostingController = NSHostingController(rootView: contentView)
        
        let panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 450, height: 550),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.transient, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.contentViewController = hostingController
        
        // Para que el ContentView dibuje sus bordes y fondo redondeados
        hostingController.view.wantsLayer = true
        hostingController.view.layer?.cornerRadius = 14
        hostingController.view.layer?.masksToBounds = true
        
        self.mainWindow = panel
        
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
        
        // Observar cuando la aplicación pierde el foco (Command-Tab o clic fuera)
        NotificationCenter.default.addObserver(self, selector: #selector(appDidResignActive), name: NSApplication.didResignActiveNotification, object: nil)
    }
    
    @objc func appDidResignActive() {
        closePopover()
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
        
        if data == lastRegisteredShortcutData && lastRegisteredShortcutData != nil {
            return
        }
        self.lastRegisteredShortcutData = data
        
        if let data = data,
           let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data) {
            keyCode = UInt32(shortcut.keyCode)
            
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
        guard let panel = mainWindow else { return }
        
        let theme = UserDefaults.standard.string(forKey: "appTheme") ?? "dark"
        panel.appearance = NSAppearance(named: theme == "light" ? .vibrantLight : .vibrantDark)
        
        if panel.isVisible {
            closePopover()
        } else {
            NSApp.activate(ignoringOtherApps: true)
            
            if let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main {
                // Usamos `frame` en lugar de `visibleFrame` para ignorar el Dock.
                // Espaciado uniforme de 16px abajo y a la izquierda.
                panel.setFrameOrigin(NSPoint(x: screen.frame.minX + 16, y: screen.frame.minY + 16))
            }
            
            panel.alphaValue = 0.0
            panel.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.15
                panel.animator().alphaValue = 1.0
            })
            // Hacer que se cierre automáticamente cuando hacemos clic fuera, comportándose como popover
            panel.makeFirstResponder(panel.contentViewController?.view)
            
            NotificationCenter.default.post(name: .clipboardWindowOpened, object: nil)
            
            if eventMonitor == nil {
                eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                    self?.closePopover()
                }
            }
            
            if localEventMonitor == nil {
                localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                    if event.keyCode == 53 { // 53 is ESC
                        self?.closePopover()
                        return nil // Consume event
                    }
                    return event
                }
            }
        }
    }
}
