import AppKit

class ScrollInterceptor {
    static let shared = ScrollInterceptor()
    
    var isConsumingCurrentGesture = false
    
    func shouldConsume(event: NSEvent, popoverIsOpen: Bool) -> Bool {
        // If a popover is open, and we get a scroll event, start consuming this entire gesture
        if popoverIsOpen {
            isConsumingCurrentGesture = true
        }
        
        if isConsumingCurrentGesture {
            // Check if this is the end of the gesture (user lifted fingers and inertia stopped)
            // Sometimes phase is ended, sometimes momentumPhase is ended.
            // Actually, if phase == .ended, it might transition to momentumPhase.
            // If both are .none after a gesture, the gesture is fully over?
            // Actually, a simpler way is to just use a timeout: if no scroll event for 0.2s, gesture is over.
        }
        
        return isConsumingCurrentGesture
    }
}
