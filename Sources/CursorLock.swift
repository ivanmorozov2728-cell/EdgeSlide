import Cocoa

// The tap and contact processing both run on the main run loop.
final class CursorLock {
    static let shared = CursorLock()
    private var port: CFMachPort?
    private var deadline: TimeInterval = 0
    private var anchor: CGPoint?
    private var detached = false
    private var watchdog: Timer?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func correctDrift() {
        guard let anchor, let location = CGEvent(source: nil)?.location,
              location != anchor else { return }
        CGWarpMouseCursorPosition(anchor)
    }

    func install() -> Bool {
        if let port, CFMachPortIsValid(port) {
            return true
        }
        guard AXIsProcessTrusted() else { return false }
        let mask = CGEventMask(1) << CGEventType.mouseMoved.rawValue
        for location in [CGEventTapLocation.cghidEventTap, .cgSessionEventTap] {
            guard let tap = CGEvent.tapCreate(tap: location, place: .headInsertEventTap,
                options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, _ in
                    let lock = CursorLock.shared
                    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                        lock.release()

                    } else if type == .mouseMoved, let anchor = lock.anchor, lock.now < lock.deadline {
                        // Dropping a move alone can leave the hardware cursor displaced.
                        event.location = anchor
                        event.setIntegerValueField(.mouseEventDeltaX, value: 0)
                        event.setIntegerValueField(.mouseEventDeltaY, value: 0)
                        lock.correctDrift()
                    }
                    return Unmanaged.passUnretained(event)
                }, userInfo: nil) else { continue }
            let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: false)
            port = tap
            return true
        }
        return false
    }

    func hold() {
        let time = now
        if anchor != nil && time >= deadline { release() }
        deadline = time + 0.25
        if anchor == nil {
            guard let point = CGEvent(source: nil)?.location else { return }
            anchor = point
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            // Some macOS sessions only allow disassociation in the foreground.
            // Keep the event tap and position check active in either case.
            detached = CGAssociateMouseAndMouseCursorPosition(0) == .success
            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                guard let self else { return }
                if self.now >= self.deadline || NSEvent.pressedMouseButtons != 0 {
                    self.release()
                }
            }
            watchdog = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        correctDrift()
    }

    func release() {
        guard anchor != nil else { return }
        if let port { CGEvent.tapEnable(tap: port, enable: false) }
        watchdog?.invalidate()
        watchdog = nil
        if anchor != nil && now < deadline && NSEvent.pressedMouseButtons == 0 {
            correctDrift()
        }
        anchor = nil
        deadline = 0
        if detached { CGAssociateMouseAndMouseCursorPosition(1) }
        detached = false
    }

    func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        if AXIsProcessTrustedWithOptions(options as CFDictionary) {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }
}
