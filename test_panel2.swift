import AppKit

class FloatingPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect, styleMask: [.borderless], backing: .buffered, defer: false)
        self.isFloatingPanel = true
        self.level = .popUpMenu
        self.backgroundColor = .red
        self.isOpaque = false
        self.hasShadow = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
    override var canBecomeKey: Bool { return true }
    override var canBecomeMain: Bool { return true }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()

class AppDelegate: NSObject, NSApplicationDelegate {
    lazy var panel = FloatingPanel(contentRect: NSRect(x: 100, y: 100, width: 400, height: 400))
    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.makeKeyAndOrderFront(nil)
        print("Panel shown: \(panel.isVisible)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            NSApp.terminate(nil)
        }
    }
}
