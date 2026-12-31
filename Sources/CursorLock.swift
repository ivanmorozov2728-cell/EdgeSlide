import Cocoa

// The tap and contact processing both run on the main run loop.
final class CursorLock {
    static let shared = CursorLock()
    private var port: CFMachPort?
    private var clicks = ClickGuard()
    private var expiry: Timer?
    var buttonsPressed: Bool {
        let buttons = NSEvent.pressedMouseButtons
        return clicks.swallowing ? buttons & ~1 != 0 : buttons != 0
    }

    private func syncPort() {
        guard let port else { return }
        let needed = anchor != nil || clicks.swallowing || clicks.armed(at:now)
        if CGEvent.tapIsEnabled(tap:port) != needed { CGEvent.tapEnable(tap:port,enable:needed) }
    }

    func beginTap(_ token: UInt64, at time: Double) {
        guard port != nil else { return }
        clicks.begin(token,at:time)
        syncPort()
        expiry?.invalidate()
        let timer = Timer(fire:Date(timeIntervalSinceNow:0.33),interval:0,repeats:false) { [weak self] _ in self?.syncPort() }
        expiry = timer
        RunLoop.main.add(timer,forMode:.common)
    }

    func endTap(at time: Double) { clicks.lift(at:time) }
    func cancelTap() {
        clicks.cancel()
        expiry?.invalidate()
        expiry = nil
        syncPort()
    }

    private func intercept(_ event: ClickGuard.ButtonEvent) -> Bool {
        let blocked = clicks.suppress(event,token:latestContact(),at:now)
        if event != .drag { syncPort() }
        return blocked
    }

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
        let types: [CGEventType] = [.mouseMoved,.leftMouseDown,.leftMouseDragged,.leftMouseUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        for location in [CGEventTapLocation.cghidEventTap, .cgSessionEventTap] {
            guard let tap = CGEvent.tapCreate(tap: location, place: .headInsertEventTap,
                options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, _ in
                    let lock = CursorLock.shared
                    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                        lock.clicks = ClickGuard()
                        lock.release()
                    } else if type == .leftMouseDown && lock.intercept(.down) {
                        return nil
                    } else if type == .leftMouseDragged && lock.intercept(.drag) {
                        return nil
                    } else if type == .leftMouseUp && lock.intercept(.up) {
                        return nil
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
            syncPort()
            // Some macOS sessions only allow disassociation in the foreground.
            // Keep the event tap and position check active in either case.
            detached = CGAssociateMouseAndMouseCursorPosition(0) == .success
            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                guard let self else { return }
                if self.now >= self.deadline || self.buttonsPressed {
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
        watchdog?.invalidate()
        watchdog = nil
        if anchor != nil && now < deadline && NSEvent.pressedMouseButtons == 0 {
            correctDrift()
        }
        anchor = nil
        syncPort()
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
