import SwiftUI
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: UInt
    
    // Convert to native NSEvent.ModifierFlags
    var eventModifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifiers)
    }
    
    var keyString: String {
        return Shortcut.stringForModifiers(modifiers) + Shortcut.stringForKeyCode(keyCode)
    }
    
    static func stringForModifiers(_ modifiers: UInt) -> String {
        var str = ""
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        if flags.contains(.control) { str += "⌃" }
        if flags.contains(.option) { str += "⌥" }
        if flags.contains(.shift) { str += "⇧" }
        if flags.contains(.command) { str += "⌘" }
        return str
    }
    
    static func stringForKeyCode(_ keyCode: UInt16) -> String {
        // Special keys
        switch Int(keyCode) {
        case kVK_Space: return "Espacio"
        case kVK_Delete: return "⌫"
        case kVK_ForwardDelete: return "⌦"
        case kVK_Return: return "↵"
        case kVK_Escape: return "⎋"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_Tab: return "⇥"
        default: break
        }
        
        // Use TIS to get the actual character for the current keyboard layout
        let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        let layoutData = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        
        guard let data = layoutData else { return "" }
        let keyboardLayout = unsafeBitCast(data, to: CFData.self)
        let layoutPtr = CFDataGetBytePtr(keyboardLayout)
        
        var deadKeyState: UInt32 = 0
        let maxChars = 4
        var chars = [UniChar](repeating: 0, count: maxChars)
        var length = 0
        
        let result = UCKeyTranslate(
            unsafeBitCast(layoutPtr, to: UnsafePointer<UCKeyboardLayout>.self),
            keyCode,
            UInt16(kUCKeyActionDown),
            0, // No modifiers for base character
            UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysBit),
            &deadKeyState,
            maxChars,
            &length,
            &chars
        )
        
        if result == noErr && length > 0 {
            let str = String(utf16CodeUnits: chars, count: length)
            return str.uppercased()
        }
        
        return ""
    }
}
