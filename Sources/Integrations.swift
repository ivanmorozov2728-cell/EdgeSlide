import Cocoa
import IOKit.hid

enum Player: String, Codable, CaseIterable {
    case automatic = "Автоматически", music = "Музыка", spotify = "Spotify", quick = "QuickTime Player"
    var bundle: String {
        switch self {
        case .music: return "com.apple.Music"
        case .spotify: return "com.spotify.client"
        case .quick: return "com.apple.QuickTimePlayerX"
        case .automatic: return ""
        }
    }
    var running: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier:bundle).isEmpty }
    var resolved: Player? {
        if self != .automatic { return running ? self : nil }
        let open = [Player.spotify,.music,.quick].filter { $0.running }
        return open.first { $0.bundle == NSWorkspace.shared.frontmostApplication?.bundleIdentifier } ?? open.first
    }
    // Only fixed application IDs and numerical values enter these commands.
    // Send once on lift so a slow player never stalls the cursor lock.
    func send(_ action: Control, delta: Double, playback: Shortcut? = nil) throws -> Double? {
        guard let app = resolved else { throw Failure("Откройте выбранный проигрыватель.") }
        let quick = app == .quick
        let body: String
        if playback == .pause {
            body = "pause"
        } else if playback == .play {
            body = quick ? "if playing then\npause\nelse\nplay\nend if" : "playpause"
        } else {
            let property = action == .seek ? (quick ? "current time" : "player position") : (quick ? "audio volume" : "sound volume")
            let scale = action == .player && !quick ? 100.0 : 1.0
            let limit = action == .seek ? (quick ? "duration" : app == .spotify ? "(duration of current track) / 1000.0" : "duration of current track") : String(scale)
            body = """
            set maximumLevel to \(limit)
            if maximumLevel <= 0 then error "Unavailable"
            set requestedLevel to (\(property) as real) + (\(delta * scale))
            if requestedLevel < 0 then set requestedLevel to 0
            if requestedLevel > maximumLevel then set requestedLevel to maximumLevel
            set \(property) to \(scale == 100 ? "round requestedLevel" : "requestedLevel")
            return requestedLevel / maximumLevel
            """
        }
        let command = """
        with timeout of 2 seconds
        tell application id "\(app.bundle)"
        \(quick ? "tell front document" : "")
        \(body)
        \(quick ? "end tell" : "")
        end tell
        end timeout
        """
        var details: NSDictionary?
        guard let result = NSAppleScript(source:command)?.executeAndReturnError(&details), details == nil else {
            let code = details?[NSAppleScript.errorNumber] as? Int ?? 0
            throw Failure(code == -1743 ? "Разрешите управление в настройках macOS → Автоматизация." : "Нет ответа от \(app.rawValue). Откройте трек или видео (\(code)).")
        }
        return playback != nil ? nil : result.doubleValue
    }

    struct Failure: LocalizedError {
        let message: String
        init(_ value: String) { message = value }
        var errorDescription: String? { message }
    }
}

final class MouseWatcher {
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    private var listening = false
    var changed: (Bool) -> Void = { _ in }
    private func scan() {
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        changed(devices.contains { d in
            let product = IOHIDDeviceGetProperty(d,kIOHIDProductKey as CFString) as? String ?? ""
            let builtIn = IOHIDDeviceGetProperty(d,kIOHIDBuiltInKey as CFString) as? Bool ?? false
            let transport = IOHIDDeviceGetProperty(d,kIOHIDTransportKey as CFString) as? String ?? ""
            return !builtIn && !product.lowercased().contains("trackpad") &&
                (transport == "USB" || transport.hasPrefix("Bluetooth"))
        })
    }
    func enable(_ on: Bool) {
        guard on != listening else { return }
        listening = on
        guard on else {
            IOHIDManagerUnscheduleFromRunLoop(manager,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
            changed(false)
            return
        }
        IOHIDManagerSetDeviceMatching(manager,[kIOHIDDeviceUsagePageKey:1,kIOHIDDeviceUsageKey:2] as CFDictionary)
        let notify: IOHIDDeviceCallback = { ctx,_,_,_ in
            guard let ctx else { return }
            let watcher = Unmanaged<MouseWatcher>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async { if watcher.listening { watcher.scan() } }
        }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager,notify,ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager,notify,ctx)
        IOHIDManagerScheduleWithRunLoop(manager,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
        scan()
    }
}

// A session deliberately ends on output changes, sleep, quit or process exit.
// Never resume audio routing on launch.
final class AppMixer: ObservableObject {
    @Published var choices = [Int32:String]()
    @Published var pid: Int32 = 0
    var activityChanged: () -> Void = {}
    @Published private(set) var active = false {
        didSet { if active != oldValue { activityChanged() } }
    }
    @Published var message: String?
    @Published var level = 1.0 {
        didSet { if active { changeGain(Float(level)) } }
    }
    private var output: UInt32 = 0
    private var started = 0.0
    private var app: NSRunningApplication?

    func scan() {
        guard !active else { return }
        var values = [Int32](repeating:0,count:256)
        let count = activeAudioPIDs(&values,256)
        choices = [:]
        for id in values.prefix(Int(count)) {
            if let name = NSRunningApplication(processIdentifier:id)?.localizedName {
                choices[id] = name
            } else { choices[id] = "Аудиопроцесс" }
        }
        if choices[pid] == nil { pid = 0 }
    }
    func start() {
        guard !active, pid > 0 else { return }
        scan()
        guard pid > 0 else { message = "Воспроизведение остановлено. Обновите список."; return }
        output = Levels.device
        let status = beginMix(pid,output,Float(level))
        if status != 0 {
            message = status == -5 ? "Нужен совместимый стереовыход." : "Не удалось подключить процесс (\(status)). Проверьте доступ к системному аудио."
            return
        }
        app = NSRunningApplication(processIdentifier:pid)
        message = nil
        started = ProcessInfo.processInfo.systemUptime
        active = true
    }
    func check() {
        guard active else { return }
        if output != Levels.device || app?.isTerminated == true || audioProcess(pid) == 0 ||
            mixStatus() < 0 || (mixStatus() == 0 && ProcessInfo.processInfo.systemUptime-started > 4) {
            stop()
            message = "Маршрут остановлен. Проверьте приложение, аудиовыход и разрешение."
        }
    }
    func stop() {
        if active { endMix() }
        active = false
        app = nil
        message = nil
    }
}
