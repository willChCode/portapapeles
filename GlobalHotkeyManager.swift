import Carbon
import Cocoa

/// Administrador nativo para registrar y escuchar atajos de teclado globales (Hotkeys)
/// utilizando las APIs de Carbon de macOS. Esto elimina la necesidad de librerías externas.
public final class GlobalHotkeyManager {
    public static let shared = GlobalHotkeyManager()
    
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?
    
    private init() {}
    
    /// Registra un atajo de teclado global.
    /// - Parameters:
    ///   - keyCode: El código de tecla física de macOS (ej. 9 para la tecla 'V').
    ///   - modifiers: Máscaras de modificación de Carbon (ej. `cmdKey` | `shiftKey`).
    ///   - onTrigger: Callback que se ejecuta cuando se presiona la combinación de teclas.
    public func register(keyCode: UInt32, modifiers: UInt32, onTrigger: @escaping () -> Void) {
        self.onTrigger = onTrigger
        
        // Limpiamos cualquier registro previo antes de registrar uno nuevo
        unregister()
        
        // Definimos el tipo de evento a escuchar: pulsación de HotKey
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        
        // Bloque del handler de eventos (Callback C puro)
        let eventHandlerUPP: EventHandlerUPP = { (nextHandler, event, userData) -> OSStatus in
            guard let event = event else { return OSStatus(eventNotHandledErr) }
            
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            
            // Si el evento corresponde a nuestro HotKeyID asignado (id: 1)
            if status == noErr && hotKeyID.id == 1 {
                DispatchQueue.main.async {
                    GlobalHotkeyManager.shared.onTrigger?()
                }
                return OSStatus(noErr)
            }
            
            return OSStatus(eventNotHandledErr)
        }
        
        // Registrar el manejador de eventos a nivel aplicación
        let target = GetApplicationEventTarget()
        let result = InstallEventHandler(
            target,
            eventHandlerUPP,
            1,
            &eventType,
            nil,
            &handlerRef
        )
        
        guard result == noErr else {
            print("⚠️ Error: No se pudo instalar el manejador de eventos Carbon.")
            return
        }
        
        // Creamos un ID único para nuestro atajo (Signature 'CLIP' = 1128352080 en representación UInt32)
        let hotKeyID = EventHotKeyID(signature: OSType(1128352080), id: 1)
        
        var ref: EventHotKeyRef?
        let registerResult = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            target,
            0,
            &ref
        )
        
        if registerResult == noErr {
            self.hotKeyRef = ref
            print("🚀 Atajo global (Carbon) registrado exitosamente.")
        } else {
            print("⚠️ Error: No se pudo registrar el Hotkey global. Código Carbon: \(registerResult)")
        }
    }
    
    /// Desregistra el hotkey y libera los recursos del manejador de eventos.
    public func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = handlerRef {
            RemoveEventHandler(handler)
            handlerRef = nil
        }
    }
    
    deinit {
        unregister()
    }
}
