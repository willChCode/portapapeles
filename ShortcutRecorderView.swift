import SwiftUI
import Carbon.HIToolbox

struct ShortcutRecorderView: View {
    @Binding var shortcut: Shortcut?
    var defaultShortcut: Shortcut? = nil
    @State private var isRecording = false
    private let id = UUID()
    
    var body: some View {
        HStack(spacing: 6) {
            Text(shortcut?.keyString ?? "")
                .font(.system(size: 13, weight: .regular, design: .default))
                .padding(.leading, 14)
                .frame(minWidth: 80, alignment: .center)
            
            Button(action: {
                if let def = defaultShortcut {
                    shortcut = def
                } else {
                    shortcut = nil
                }
            }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.4))
            }
            .buttonStyle(.plain)
            .padding(.trailing, 8)
            .onHover { hovering in
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.03))
                .overlay(
                    Capsule().stroke(isRecording ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: isRecording ? 2 : 1)
                        .padding(isRecording ? -1 : 0) // Focus ring effect
                )
                .animation(.easeInOut(duration: 0.15), value: isRecording)
        )
        .onHover { hovering in
            if hovering { NSCursor.iBeam.push() } else { NSCursor.pop() }
        }
        .onTapGesture {
            isRecording = true
            NotificationCenter.default.post(name: NSNotification.Name("ShortcutRecorderBeganRecording"), object: id)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ShortcutRecorderBeganRecording"))) { notification in
            if let senderId = notification.object as? UUID, senderId != id {
                isRecording = false
            }
        }
        .background(
            ShortcutRecorderNSView(isRecording: $isRecording, shortcut: $shortcut, defaultShortcut: defaultShortcut)
                .frame(width: 0, height: 0)
        )
    }
}
struct ShortcutRecorderNSView: NSViewRepresentable {
    @Binding var isRecording: Bool
    @Binding var shortcut: Shortcut?
    var defaultShortcut: Shortcut? = nil
    
    func makeNSView(context: Context) -> NSView {
        let view = KeyInterceptView()
        view.onKeyDown = { event in
            guard isRecording else { return false }
            
            // Ignore if only modifiers are pressed
            let keyCode = event.keyCode
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            
            let isModifierOnly = [
                kVK_Shift, kVK_RightShift,
                kVK_Control, kVK_RightControl,
                kVK_Option, kVK_RightOption,
                kVK_Command, kVK_RightCommand,
                kVK_Function
            ].contains(Int(keyCode))
            
            if isModifierOnly {
                return true // Don't stop recording, just ignore
            }
            
            // Esc cancels recording
            if keyCode == kVK_Escape && modifiers.isEmpty {
                isRecording = false
                return true
            }
            
            // Delete clears shortcut or resets to default
            if keyCode == kVK_Delete && modifiers.isEmpty {
                if let def = defaultShortcut {
                    shortcut = def
                } else {
                    shortcut = nil
                }
                isRecording = false
                return true
            }
            
            // Record the shortcut
            shortcut = Shortcut(keyCode: keyCode, modifiers: modifiers.rawValue)
            isRecording = false
            
            return true // Event consumed
        }
        
        view.onFlagsChanged = { event in
            // Handle modifier flag changes if needed, but we mainly care about KeyDown
        }
        
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        if isRecording {
            nsView.window?.makeFirstResponder(nsView)
        }
    }
}

class KeyInterceptView: NSView {
    var onKeyDown: ((NSEvent) -> Bool)?
    var onFlagsChanged: ((NSEvent) -> Void)?
    
    override var acceptsFirstResponder: Bool { true }
    
    override func keyDown(with event: NSEvent) {
        if let handler = onKeyDown, handler(event) {
            return
        }
        super.keyDown(with: event)
    }
    
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let handler = onKeyDown, handler(event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
    
    override func flagsChanged(with event: NSEvent) {
        onFlagsChanged?(event)
        super.flagsChanged(with: event)
    }
}
