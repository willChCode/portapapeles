import re

def fix_content_view():
    path = "ContentView.swift"
    with open(path, "r") as f:
        content = f.read()

    # 1. Fix the .onChange deprecations in ContentView
    content = content.replace("onChange(of: geo.frame(in: .global).minY) { _ in", "onChange(of: geo.frame(in: .global).minY) { _, _ in")
    
    # We will replace the hoverState onChange with NotificationCenter again
    pattern_hover_preview = r"\.onChange\(of: hoverState\.previewItemId\) \{ newValue in\s*if newValue == item\.id \{\s*CustomFloatingPanelManager\.shared\.showPreview\(for: item, appTheme: appTheme\)\s*\}\s*\}"
    replace_hover_preview = """.onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TogglePreview"))) { notification in
            if let targetId = notification.object as? SwiftData.PersistentIdentifier, targetId == item.id {
                if CustomFloatingPanelManager.shared.activePreviewItemId == item.id {
                    CustomFloatingPanelManager.shared.hideAll()
                } else {
                    CustomFloatingPanelManager.shared.showPreview(for: item, appTheme: appTheme)
                }
            }
        }"""
    content = re.sub(pattern_hover_preview, replace_hover_preview, content)

    pattern_hover_fav = r"\.onChange\(of: hoverState\.favoritesPopoverItemId\) \{ newValue in\s*if newValue == item\.id \{\s*CustomFloatingPanelManager\.shared\.showFavorites\(for: item, appTheme: appTheme, onToggleFavorite: \{ onToggleFavorite\?\(\) \}, onSetFolder: \{ f in onSetFolder\?\(f\) \}, onRequestNewFolder: \{ onRequestNewFolder\?\(\) \}, availableFolders: availableFolders\)\s*\}\s*\}"
    replace_hover_fav = """.onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ToggleFavorites"))) { notification in
            if let targetId = notification.object as? SwiftData.PersistentIdentifier, targetId == item.id {
                if CustomFloatingPanelManager.shared.activeFavoritesItemId == item.id {
                    CustomFloatingPanelManager.shared.hideAll()
                } else {
                    CustomFloatingPanelManager.shared.showFavorites(for: item, appTheme: appTheme, onToggleFavorite: { onToggleFavorite?() }, onSetFolder: { f in onSetFolder?(f) }, onRequestNewFolder: { onRequestNewFolder?() }, availableFolders: availableFolders)
                }
            }
        }"""
    content = re.sub(pattern_hover_fav, replace_hover_fav, content)

    # Fix ?? warning
    content = content.replace('Text(item.content ?? "").font', 'Text(item.content).font')

    # Add NSPopover observer
    if "NSPopover.willCloseNotification" not in content:
        content = content.replace('.onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DeleteItem")))', '.onReceive(NotificationCenter.default.publisher(for: NSPopover.willCloseNotification)) { _ in\n            CustomFloatingPanelManager.shared.hideAll()\n        }\n        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DeleteItem")))')

    # Fix GlobalShortcutHandlers logic
    pattern_fav_shortcut = r"if keyCode == favoriteShortcut\.keyCode.*?return nil // Consume event\n\s*\}"
    replace_fav_shortcut = """if keyCode == favoriteShortcut.keyCode && modifiers.rawValue == favoriteShortcut.modifiers {
                    if let hovered = GlobalState.hoveredItemId {
                        NotificationCenter.default.post(name: NSNotification.Name("ToggleFavorites"), object: hovered)
                    } else {
                        CustomFloatingPanelManager.shared.hideAll()
                    }
                    return nil // Consume event
                }"""
    content = re.sub(pattern_fav_shortcut, replace_fav_shortcut, content, flags=re.DOTALL)

    pattern_prev_shortcut = r"if keyCode == previewShortcut\.keyCode.*?return nil // Consume event\n\s*\}"
    replace_prev_shortcut = """if keyCode == previewShortcut.keyCode && modifiers.rawValue == previewShortcut.modifiers {
                    if let hovered = GlobalState.hoveredItemId {
                        NotificationCenter.default.post(name: NSNotification.Name("TogglePreview"), object: hovered)
                    } else {
                        CustomFloatingPanelManager.shared.hideAll()
                    }
                    return nil // Consume event
                }"""
    content = re.sub(pattern_prev_shortcut, replace_prev_shortcut, content, flags=re.DOTALL)

    # Re-apply CustomFloatingPanelManager animations
    pattern_hide_all = r"func hideAll\(\) \{\s*if previewPanel != nil \{\s*previewPanel\?\.close\(\); previewPanel = nil\s*DispatchQueue\.main\.async \{ self\.activePreviewItemId = nil \}\s*\}\s*if favoritesPanel != nil \{\s*favoritesPanel\?\.close\(\); favoritesPanel = nil\s*DispatchQueue\.main\.async \{ self\.activeFavoritesItemId = nil \}\s*\}\s*\}"
    replace_hide_all = """func hideAll() {
        if let pPanel = previewPanel {
            self.previewPanel = nil
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.15
                pPanel.animator().alphaValue = 0.0
            }, completionHandler: {
                pPanel.close()
            })
            DispatchQueue.main.async { self.activePreviewItemId = nil }
        }
        if let fPanel = favoritesPanel {
            self.favoritesPanel = nil
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.15
                fPanel.animator().alphaValue = 0.0
            }, completionHandler: {
                fPanel.close()
            })
            DispatchQueue.main.async { self.activeFavoritesItemId = nil }
        }
    }"""
    content = re.sub(pattern_hide_all, replace_hide_all, content)

    pattern_position_show = r"panel\.setFrameOrigin\(newOrigin\); panel\.makeKeyAndOrderFront\(nil\)"
    replace_position_show = """panel.setFrameOrigin(newOrigin)
        panel.alphaValue = 0.0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: CAMediaTimingFunctionName.easeOut)
            panel.animator().alphaValue = 1.0
        }"""
    content = content.replace(pattern_position_show, replace_position_show)

    with open(path, "w") as f:
        f.write(content)

def fix_settings_view():
    path = "SettingsView.swift"
    with open(path, "r") as f:
        content = f.read()
    content = content.replace(".onChange(of: openShortcut) { newValue in", ".onChange(of: openShortcut) { _, newValue in")
    content = content.replace(".onChange(of: favoriteShortcut) { newValue in", ".onChange(of: favoriteShortcut) { _, newValue in")
    content = content.replace(".onChange(of: previewShortcut) { newValue in", ".onChange(of: previewShortcut) { _, newValue in")
    content = content.replace(".onChange(of: clearShortcut) { newValue in", ".onChange(of: clearShortcut) { _, newValue in")
    with open(path, "w") as f:
        f.write(content)

def fix_clipboard_app():
    path = "ClipboardApp.swift"
    with open(path, "r") as f:
        content = f.read()
    if "shouldHideAnchor" not in content:
        content = content.replace("popover.appearance = NSAppearance(named: .vibrantDark)", 'popover.appearance = NSAppearance(named: .vibrantDark)\n        popover.setValue(true, forKey: "shouldHideAnchor")')
    with open(path, "w") as f:
        f.write(content)

fix_content_view()
fix_settings_view()
fix_clipboard_app()

