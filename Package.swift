// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "wcliply",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "wcliply", targets: ["wcliply"])
    ],
    targets: [
        .executableTarget(
            name: "wcliply",
            path: ".",
            exclude: [
                "GUIDE.md",
                "Package.swift",
                "build_app.sh",
                "ClipboardManager.app",
                "wcliply.app",
                "MyIcon.iconset",
                "AppIcon.icns",
                "ContentView_backup.swift",
                "output.txt",
                "test_panel2",
                "test_panel2.swift",
                "test_panel3",
                "test_panel3.swift",
                "test_scroll_interceptor.swift"
            ],
            sources: [
                "Shortcut.swift",
                "ShortcutRecorderView.swift",
                "ClipboardItem.swift",
                "GlobalHotkeyManager.swift",
                "ClipboardMonitorService.swift",
                "ClipboardViewModel.swift",
                "ContentView.swift",
                "SettingsView.swift",
                "ClipboardApp.swift"
            ]
        )
    ]
)
