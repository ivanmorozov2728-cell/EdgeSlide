import SwiftUI
import ServiceManagement

final class TouchPreview: ObservableObject {
    @Published private(set) var point: CGPoint?
    private var last = 0.0
    func show(_ next: CGPoint?) {
        guard point != next else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let point, let next {
            guard now - last >= 1.0/30,
                  abs(point.x-next.x) + abs(point.y-next.y) > 0.002 else { return }
        }
        last = now
        point = next
    }
}

final class Model: ObservableObject {
    static let shared = Model()
    @AppStorage("left") var left = Control.brightness
    @AppStorage("right") var right = Control.volume
    @AppStorage("leftWidth") var leftWidth = 10.0
    @AppStorage("rightWidth") var rightWidth = 10.0
    @AppStorage("speed") var speed = 1.25
    @AppStorage("protection") var protection = true
    @AppStorage("haptics") var haptics = true
    private var ticks = LevelTicks()

    func previewTick() {
        if tickPad() == 0 {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    @AppStorage("enabled") var enabled = true
    let preview = TouchPreview()
    @Published var activeLeft: Bool?
    @Published var cursorReady = false
    @Published var connected = false
    @Published var error: String?
    @Published var light: Double?
    @Published var sound: Double?
    @Published var login = SMAppService.mainApp.status == .enabled
    var updateBar: () -> Void = {}
    var visible = false {
        didSet { if !visible { preview.show(nil) } }
    }
    private var gesture = EdgeGesture()
    private var current: Double?
    private var target = Control.off
    private var lastWrite = 0.0
    private var pending: Double?

    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            login = SMAppService.mainApp.status == .enabled
            error = login == on ? nil : "Проверьте «Объекты входа» в Системных настройках."
        } catch { self.error = "Не удалось изменить автозапуск. Проверьте «Объекты входа»." }
    }

    func connect() {
        CursorLock.shared.release()
        stopPad()
        gesture = EdgeGesture()
        preview.show(nil)
        activeLeft = nil
        pending = nil
        connected = startPad { count, id, x, y, token, broad in
            let time = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                Model.shared.frame(Int(count), Int(id), Double(x), Double(y), token, time, broad != 0)
            }
        } == 1
        refresh()
    }

    func refreshAccess() {
        let ready = CursorLock.shared.install()
        if cursorReady != ready { cursorReady = ready }
    }

    func refresh() {
        refreshAccess()
        refreshLight()
        refreshSound()
        updateBar()
    }

    func refreshLight() {
        guard activeLeft == nil || target != .brightness else { return }
        let value = Levels.get(.brightness)
        if light != value { light = value; updateBar() }
    }

    func refreshSound() {
        guard activeLeft == nil || target != .volume else { return }
        let value = Levels.get(.volume)
        if sound != value { sound = value; updateBar() }
    }

    func label(_ control: Control) -> String {
        guard let value = control == .brightness ? light : sound else { return "—" }
        return "\(Int((value*100).rounded()))%"
    }

    private func flush() {
        guard let level = pending else { return }
        pending = nil
        lastWrite = ProcessInfo.processInfo.systemUptime
        guard Levels.set(target, level) else {
            current = nil
            error = "Не удалось изменить уровень «\(target.rawValue)» на этом устройстве."
            return
        }
        guard ticks.changed(level) else { return }
        if haptics { previewTick() }
        if target == .brightness { light = level } else { sound = level }
        updateBar()
    }

    func frame(_ count: Int, _ id: Int, _ x: Double, _ y: Double, _ token: UInt64, _ time: TimeInterval, _ broad: Bool) {
        if visible { preview.show(count == 1 ? CGPoint(x:x,y:1-y) : nil) }
        defer {
            if !visible && count > 0 && gesture.phase == .blocked { ignoreContact(token) }
        }
        if count > 0 && gesture.phase == .blocked { return }
        guard enabled, NSEvent.pressedMouseButtons == 0 else {
            CursorLock.shared.release()
            gesture = EdgeGesture()
            if count > 0 { gesture.cancel() }
            activeLeft = nil
            pending = nil
            return
        }
        let width = (x < 0.5 ? leftWidth : rightWidth)/100
        if count == 1 && gesture.phase == .idle && (x < 0.5 ? left : right) == .off {
            gesture.cancel()
            return
        }
        let protect = protection
        var sinceKey = TimeInterval.infinity
        if protect && count == 1 && (gesture.phase != .idle || min(x,1-x) <= width) {
            // Only elapsed durations, never key codes or text. No keyboard tap.
            sinceKey = min(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:.keyDown),
                           CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:.keyUp))
        }
        let delta = gesture.move(count,id,x,y,width:width,time:time,
                                 protection:protect,broad:broad,sinceKey:sinceKey)
        // Start on first edge contact, before the vertical threshold is crossed.
        if gesture.locksCursor(leftAction: left, rightAction: right) {
            CursorLock.shared.hold()
        } else {
            CursorLock.shared.release()
        }
        if gesture.phase != .active {
            if activeLeft != nil {
                if gesture.phase == .idle { flush() } else { pending = nil }
                activeLeft = nil
                if target == .volume { refreshSound() } else { refreshLight() }
            }
            return
        }
        guard let delta else {
            // Complete the last throttled step even when the finger stops.
            if pending != nil && ProcessInfo.processInfo.systemUptime - lastWrite >= 1.0/60 { flush() }
            return
        }
        if activeLeft == nil {
            target = gesture.left ? left : right
            guard target != .off else { return }
            activeLeft = gesture.left
            current = Levels.get(target)
            ticks = LevelTicks()
            if let current { _ = ticks.changed(current) }
            error = current == nil ? "Регулировка «\(target.rawValue)» недоступна на этом устройстве." : nil
        }
        guard let current else { return }
        let level = min(1,max(target == .brightness ? 0.02 : 0,current + delta * speed))
        guard level != current else { return }
        self.current = level
        pending = level
        if ProcessInfo.processInfo.systemUptime - lastWrite >= 1.0/60 { flush() }
    }
}
