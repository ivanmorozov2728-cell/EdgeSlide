import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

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
    @Published var options = Options.load() {
        didSet {
            if let data = try? JSONEncoder().encode(options) { UserDefaults.standard.set(data,forKey:"options11") }
            if options.pauseMouse != oldValue.pauseMouse { mouse.enable(options.pauseMouse) }
            if oldValue.glow && !options.glow { glow.hide() }
            configureInput()
            if oldValue.compact != options.compact {
                pollingChanged()
                if !options.compact { refreshLight(); refreshSound() }
                updateBar()
            }
            if options.useExceptions != oldValue.useExceptions || options.exceptions != oldValue.exceptions { contextChanged() }
        }
    }
    let glow = Glow()
    let mixer = AppMixer()
    private var routed = false
    private let mouse = MouseWatcher()
    private var mousePresent = false
    @Published var reason: String?
    var running: Bool { enabled && connected && reason == nil }
    var status: String { !connected ? "Трекпад не найден" : !enabled ? "На паузе" : reason ?? "Жесты включены" }
    @Published var calibration: Side?
    @Published var samples = [Double]()
    @Published var notice: String?
    private var path: TouchPath?
    private var pair = TapPair()
    private var restored: [Control:Double] = [:]
    private var mediaDelta = 0.0
    private var mediaPlayer = Player.automatic
    private(set) var barFeedback: (String,String)?
    private var clearFeedback: DispatchWorkItem?

    func monitor() {
        mouse.changed = { [weak self] value in
            self?.mousePresent = value
            self?.contextChanged()
        }
        mouse.enable(options.pauseMouse)
        contextChanged()
    }
    @objc func contextChanged() {
        var next: String?
        if mousePresent && options.pauseMouse { next = "Пауза · подключена мышь" }
        if options.useExceptions, let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           let name = options.exceptions[id] { next = "Пауза · " + name }
        if reason != next {
            reason = next
            configureInput()
            cancelStroke()
            updateBar()
        }
    }

    func setEnabled(_ value: Bool) {
        enabled = value
        configureInput()
        cancelStroke()
        updateBar()
    }
    func cancelStroke() {
        let hadVolume = volumeGate.pending != nil || (active != nil && target == .volume)
        discardVolume()
        contactOutput = nil
        CursorLock.shared.cancelTap()
        CursorLock.shared.release()
        if path != nil { gesture.cancel() }
        pending = nil
        current = nil
        path = nil
        pair.previous = nil
        if active != nil { active = nil }
        if hadVolume { refreshSound() }
        mediaDelta = 0
    }
    func calibrate(_ side: Side?) {
        cancelStroke()
        samples = []
        calibration = side
        notice = nil
        error = nil
    }
    func addException() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath:"/Applications")
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url:url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier {
                options.exceptions[id] = url.deletingPathExtension().lastPathComponent
            }
        }
        options.useExceptions = true
    }

    @AppStorage("speed") var speed = 1.0
    @Published var blockTapClicks = UserDefaults.standard.object(forKey:"blockTapClicks") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(blockTapClicks,forKey:"blockTapClicks")
            if !blockTapClicks { CursorLock.shared.cancelTap() }
        }
    }
    @AppStorage("protection") var protection = true
    @Published var haptics = HapticSettings.load() {
        didSet { haptics.save() }
    }
    private var ticks = LevelTicks()
    private var swipeHaptics = SwipeHaptics(level:0)

    private func tick() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime:.now)
    }

    @AppStorage("enabled") var enabled = true
    let preview = TouchPreview()
    @Published var active: Side?
    @Published var cursorReady = false
    @Published var connected = false
    @Published var error: String?
    @Published var light: Double?
    @Published var sound: Double?
    @Published var login = SMAppService.mainApp.status == .enabled
    var updateBar: () -> Void = {}
    var pollingChanged: () -> Void = {}
    var visible = false {
        didSet {
            guard oldValue != visible else { return }
            configureInput()
            pollingChanged()
        }
    }
    var padVisible = false { didSet { configureInput() } }
    private var previewing = false
    private var lastToken: UInt64?
    private func configureInput() {
        previewing = visible && padVisible && options.showTouch
        if previewing {
            configureEdges(.max,.max,.max,.max)
            return
        }
        preview.show(nil)
        guard running else { configureEdges(0,0,0,0); return }
        func width(_ side: Side) -> UInt16 {
            let band = options.strips[side.rawValue]
            return band.responds ? UInt16(min(1000,max(0,ceil(band.width * 10)))) : 0
        }
        configureEdges(width(.left),width(.right),width(.top),width(.bottom))
    }
    private var gesture = EdgeGesture()
    private var current: Double?
    private var target = Control.off
    private var lastWrite = 0.0
    private var pending: Double?
    private var volumeGate = VolumeGate()
    private var soundJob: DispatchWorkItem?
    private var contactOutput: UInt32?
    private var restoreOutput: UInt32?
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private func discardVolume() {
        soundJob?.cancel()
        soundJob = nil
        volumeGate.cancel()
    }

    func outputChanged() {
        discardVolume()
        restored[.volume] = nil
        restoreOutput = nil
        pair.previous = nil
        if contactOutput != nil { cancelStroke() }
        mixer.check()
        refreshSound()
    }

    private func serviceVolume() {
        guard volumeGate.pending != nil else {
            soundJob?.cancel()
            soundJob = nil
            return
        }
        let delay = volumeGate.due - now
        if delay > 0 {
            // One timer per output interval, independent of the number of frames.
            if soundJob == nil {
                let job = DispatchWorkItem { [weak self] in
                    self?.soundJob = nil
                    self?.serviceVolume()
                }
                soundJob = job
                DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:job)
            }
            return
        }
        soundJob?.cancel()
        soundJob = nil
        guard let write = volumeGate.take(now:now,output:Levels.device),
              Levels.writeVolume(write) else {
            outputChanged()
            error = "Регулировка остановлена. Проверьте аудиовыход."
            return
        }
        if active == nil { refreshSound() }
    }

    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            login = SMAppService.mainApp.status == .enabled
            error = login == on ? nil : "Проверьте «Объекты входа» в Системных настройках."
        } catch { self.error = "Не удалось изменить автозапуск. Проверьте «Объекты входа»." }
    }

    func connect() {
        cancelStroke()
        stopPad()
        gesture = EdgeGesture()
        preview.show(nil)
        active = nil
        pending = nil
        connected = startPad { count, id, x, y, token, broad in
            let time = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                Model.shared.frame(Int(count), Int(id), Double(x), Double(y), token, time, broad != 0)
            }
        } == 1
        configureInput()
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
        guard active == nil || target != .brightness else { return }
        let value = Levels.get(.brightness)
        if light != value { light = value; updateBar() }
    }

    func refreshSound() {
        guard volumeGate.pending == nil, active == nil || target != .volume else { return }
        let value = Levels.get(.volume)
        if sound != value { sound = value; updateBar() }
    }

    func label(_ control: Control) -> String {
        guard let value = control == .brightness ? light : sound else { return "—" }
        return "\(Int((value*100).rounded()))%"
    }

    private func display(_ side: Side, _ action: Control, _ level: Double, text: String? = nil) {
        if options.glow { glow.show(side,value:level,color:options.color(action),options:options) }
        if options.compact || action.media || action == .keyboard {
            barFeedback = (action.icon,text ?? "\(Int((level*100).rounded()))%")
            clearFeedback?.cancel()
            let job = DispatchWorkItem { [weak self] in
                self?.barFeedback = nil
                self?.updateBar()
            }
            clearFeedback = job
            DispatchQueue.main.asyncAfter(deadline:.now()+1.1,execute:job)
        }
        updateBar()
    }

    private func vibrate(_ value: Double, token: UInt64, time: TimeInterval) {
        guard swipeHaptics.advance(to:value), haptics.swipe, running,
              now - time < 0.05, contactActive(token) != 0 else { return }
        tick()
    }

    private func flush() {
        guard let level = pending, let side = active else { return }
        pending = nil
        lastWrite = ProcessInfo.processInfo.systemUptime
        if target == .volume {
            volumeGate.offer(level,now:now)
            serviceVolume()
            guard volumeGate.device != nil else { return }
        } else if !Levels.set(target, level) {
            current = nil
            error = "Не удалось изменить уровень «\(target.rawValue)» на этом устройстве."
            return
        }
        guard ticks.changed(level) else { return }
        if target == .brightness { light = level }
        if target == .volume { sound = level }
        display(side,target,level)
    }

    @AppStorage("shotMode") var shotMode = ShotMode.full
    @AppStorage("shotClipboard") var shotClipboard = false
    @AppStorage("silentShot") var silentShot = true
    @Published private(set) var capturing = false
    private var captureProcess: Process?

    private func feedback(_ symbol: String, _ label: String) {
        clearFeedback?.cancel()
        barFeedback = (symbol,label)
        updateBar()
        let reset = DispatchWorkItem { [weak self] in
            self?.barFeedback = nil
            self?.updateBar()
        }
        clearFeedback = reset
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5,execute:reset)
    }

    func playback(_ command: Shortcut) {
        guard command == .pause || command == .play else { return }
        do {
            let pause = command == .pause
            if options.player != .automatic || sendPlaybackCommand(pause ? 1 : 0) == 0 {
                _ = try options.player.send(.seek,delta:0,playback:command)
            }
            feedback(pause ? "pause.fill" : "playpause.fill","")
        } catch {
            self.error = error.localizedDescription
            feedback("exclamationmark.triangle","Нет ответа")
        }
    }

    private var screenAccess = ScreenAccess()
    @Published private(set) var screenAuthorized: Bool?

    func checkScreenPermission() {
        let authorized = CGPreflightScreenCaptureAccess()
        if screenAuthorized != authorized { screenAuthorized = authorized }
    }

    func openScreenPermissionSettings() {
        // Only a deliberate press in Settings can explicitly request consent.
        if !CGPreflightScreenCaptureAccess() && CGRequestScreenCaptureAccess() {
            checkScreenPermission()
            return
        }
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    private func showScreenAccessError() {
        error = "macOS не подтвердила доступ к экрану. Откройте «Команды» → «Настройки записи экрана…», разрешите доступ для установленной копии EdgeSlide и перезапустите её."
        feedback("lock.fill","Проверьте доступ")
    }

    func screenshot() {
        guard !capturing else { return }
        if screenAccess.waiting {
            checkScreenPermission()
            guard screenAccess.canAttempt(authorized:screenAuthorized == true) else {
                showScreenAccessError()
                return
            }
        }
        cancelStroke()
        glow.hide()
        error = nil
        let mode = shotMode
        let clipboard = shotClipboard
        let silent = silentShot
        capturing = true
        // Allow the status menu to disappear before starting the capture.
        DispatchQueue.main.asyncAfter(deadline:.now()+0.22) { [weak self] in
            guard let self else { return }
            // macOS checks the actual capture request. A cached preflight
            // result alone cannot tell us whether the requested output exists.
            let initialChange = clipboard ? NSPasteboard.general.changeCount : 0
            let process = Process()
            process.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture")
            do {
                var file: URL?
                if !clipboard {
                    let desktop = try FileManager.default.url(for:.desktopDirectory,in:.userDomainMask,appropriateFor:nil,create:false)
                    let date = DateFormatter()
                    date.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
                    file = desktop.appendingPathComponent("EdgeSlide "+date.string(from:Date())+".png")
                }
                let destination = file
                process.arguments = mode.arguments(destination:destination,silent:silent)
                process.terminationHandler = { [weak self] finished in
                    let completed = finished.terminationReason == .exit && finished.terminationStatus == 0
                    DispatchQueue.main.async {
                        guard let self else { return }
                        self.captureProcess = nil
                        self.capturing = false
                        let delivered: Bool
                        if let destination {
                            let info = try? destination.resourceValues(forKeys:[.fileSizeKey])
                            delivered = (info?.fileSize ?? 0) > 0
                        } else {
                            let board = NSPasteboard.general
                            delivered = board.changeCount != initialChange &&
                                board.availableType(from:[.png,.tiff]) != nil
                        }
                        if completed && delivered {
                            if self.screenAuthorized != true { self.screenAuthorized = true }
                            self.feedback("camera.fill",clipboard ? "В буфере · ⌘V" : "На рабочем столе")
                        } else if !CGPreflightScreenCaptureAccess() {
                            // screencapture already triggered the system permission flow.
                            // Do not immediately ask again, or re-prompt on every tap.
                            self.screenAuthorized = false
                            self.screenAccess.denied()
                            self.showScreenAccessError()
                        } else if mode == .full {
                            self.error = clipboard
                                ? "Снимок не попал в буфер обмена. Попробуйте сохранить PNG на рабочий стол."
                                : "PNG не создан. Проверьте доступ к рабочему столу или выберите буфер обмена."
                            self.feedback("exclamationmark.triangle","Ошибка")
                        } else {
                            self.feedback("camera","Снимок отменён")
                        }
                    }
                }
                try process.run()
                self.captureProcess = process
            } catch {
                self.capturing = false
                self.error = error.localizedDescription
                self.feedback("exclamationmark.triangle","Ошибка")
            }
        }
    }
    func stopCapture() {
        if let process = captureProcess, process.isRunning { process.terminate() }
    }

    private func shortcut(_ shortcut: Shortcut, side: Side) {
        guard shortcut != .off else { return }
        if shortcut == .screenshot { screenshot(); return }
        if shortcut == .play || shortcut == .pause { playback(shortcut); return }
        let action: Control = shortcut == .mute ? .volume : shortcut == .keys ? .keyboard : .brightness
        let low = action == .brightness ? options.dimLevel : 0
        if action == .volume {
            guard let id = contactOutput, id != 0, id == Levels.device else { outputChanged(); return }
            if restoreOutput != id { restored[.volume] = nil }
            restoreOutput = id
        }
        guard let before = Levels.get(action) else { error = "Недоступно · " + action.rawValue; return }
        let level: Double
        if before > low + 0.005 {
            restored[action] = before
            level = low
        } else { level = restored[action] ?? (action == .volume ? 0.2 : 0.5) }
        if action == .volume, let id = contactOutput {
            discardVolume()
            volumeGate.begin(device:id,external:Levels.external(id),initial:before)
            volumeGate.offer(level,now:now)
            serviceVolume()
            guard volumeGate.device != nil else { return }
        } else if !Levels.set(action,level) { error = "Недоступно · " + action.rawValue; return }
        refresh()
        display(side,action,level)
    }

    private func finish(_ time: Double) {
        CursorLock.shared.endTap(at:time)
        CursorLock.shared.release()
        if path == nil {
            gesture = EdgeGesture()
            pair.previous = nil
            return
        }
        defer {
            contactOutput = nil
            active = nil
            gesture = EdgeGesture()
            path = nil
            pending = nil
            current = nil
            mediaDelta = 0
        }
        guard let path, gesture.phase != .blocked else { pair.previous = nil; return }
        let side = path.side
        let index = side.rawValue
        if calibration == side {
            guard path.acceptable else { notice = "Проведите дальше и ровнее вдоль края"; return }
            samples.append(path.slope)
            notice = nil
            if samples.count == 3 {
                options.strips[index].calibration = Strip.fit(samples.sorted()[1])
                options.strips[index].useCalibration = true
                calibration = nil
                notice = "Калибровка сохранена · " + side.name
            }
            return
        }
        if active == nil {
            let tap = options.strips[index].shortcut(in:path.zone)
            guard tap != .off else { pair.previous = nil; return }
            if pair.accept(path,end:time,interval:options.interval) {
                shortcut(tap,side:side)
            }
            return
        }
        if options.adapt && path.acceptable { options.strips[index].learn(path.slope) }
        if routed { return }
        if target.media {
            guard abs(mediaDelta) > 0.001 else { return }
            do {
                if let level = try mediaPlayer.send(target,delta:mediaDelta) {
                    display(side,target,level)
                }
            } catch { self.error = error.localizedDescription }
        } else {
            flush()
            active = nil
            if target == .volume { refreshSound() }
            if target == .brightness { refreshLight() }
        }
    }

    func frame(_ count: Int, _ id: Int, _ x: Double, _ y: Double, _ token: UInt64, _ time: TimeInterval, _ broad: Bool) {
        if previewing { preview.show(count == 1 ? CGPoint(x:x,y:1-y) : nil) }
        defer {
            if !previewing && count > 0 && gesture.phase == .blocked { ignoreContact(token) }
        }
        if count > 0 && gesture.phase == .blocked { return }
        guard running, !capturing, !CursorLock.shared.buttonsPressed else {
            cancelStroke()
            gesture = EdgeGesture()
            if count > 0 { gesture.cancel() }
            return
        }
        if count == 0 { finish(time); return }
        guard count == 1 else { cancelStroke(); gesture.cancel(); return }
        if path == nil {
            // A filtered-out contact between taps breaks the pair.
            if let lastToken, token != lastToken &+ 1 { pair.previous = nil }
            lastToken = token
            guard let side = hitSide(x,y,strips:options.strips), calibration == nil || calibration == side else {
                pair.previous = nil
                gesture.cancel()
                return
            }
            let config = options.strips[side.rawValue]
            let (u,v) = side.axes(x,y)
            let zone = tapZone(side,position:v,strips:options.strips)
            let tap = config.shortcut(in:zone)
            guard config.action != .off || tap != .off else {
                pair.previous = nil
                gesture.cancel()
                return
            }
            contactOutput = (config.action == .volume || tap == .mute || config.action == .player) ? Levels.device : nil
            path = TouchPath(side:side,id:id,start:time,u:u,v:v,zone:zone)
            gesture = EdgeGesture()
            gesture.horizontal = side.horizontal
            gesture.cooldown = options.cooldown
            gesture.tolerance = options.strips[side.rawValue].tolerance(adaptive:options.adapt)
        }
        guard let stroke = path else { return }
        let side = stroke.side
        let strip = options.strips[side.rawValue]
        let (u,v) = side.axes(x,y)
        path?.track(u,v)
        var sinceKey = TimeInterval.infinity
        if protection {
            sinceKey = min(CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.keyDown),
                           CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.keyUp))
        }
        guard strip.enabled, id == stroke.id, u <= strip.width/100 + 0.035,
              !protection || (!broad && sinceKey >= options.cooldown) else {
            cancelStroke(); gesture.cancel(); return
        }
        if calibration != nil {
            if options.lock { CursorLock.shared.hold() }
            return
        }
        if gesture.phase == .idle && blockTapClicks && strip.shortcut(in:stroke.zone) != .off {
            CursorLock.shared.beginTap(token,at:time)
        }
        let delta = gesture.move(1,id,u,v,width:strip.width/100,time:time,protection:protection,broad:broad,sinceKey:sinceKey)
        if gesture.phase == .blocked { cancelStroke(); return }
        if gesture.phase == .waiting, pair.previous != nil, haptics.doubleTap,
           strip.shortcut(in:stroke.zone) != .off, contactActive(token) != 0,
           path?.takeTapFeedback(pair:pair,at:time,interval:options.interval) == true {
            tick()
        }
        if options.lock { CursorLock.shared.hold() }
        guard gesture.phase == .active else { return }
        if active == nil { CursorLock.shared.cancelTap() }
        pair.previous = nil
        guard strip.action != .off else { cancelStroke(); return }
        guard let delta else {
            if pending != nil && time-lastWrite >= 1.0/60 { flush() }
            return
        }
        if active == nil {
            target = strip.action
            active = side
            error = nil
            routed = target == .player && mixer.active
            if routed {
                current = mixer.level
                swipeHaptics = SwipeHaptics(level:mixer.level)
                ticks = LevelTicks()
                _ = ticks.changed(mixer.level)
            } else if target.media {
                guard let resolved = options.player.resolved else {
                    error = "Откройте выбранный проигрыватель."
                    cancelStroke()
                    return
                }
                mediaPlayer = resolved
            } else {
                if target == .volume {
                    guard let id = contactOutput, id != 0, Levels.device == id,
                          let start = Levels.volumeLevel(id) else { outputChanged(); return }
                    discardVolume()
                    volumeGate.begin(device:id,external:Levels.external(id),initial:start)
                    current = start
                } else {
                    current = Levels.get(target)
                }
                ticks = LevelTicks()
                if let current { _ = ticks.changed(current); swipeHaptics = SwipeHaptics(level:current) }
                else { error = "Недоступно · " + target.rawValue }
            }
        }
        let scale = SlideScale(side:side, strips:options.strips, sharedSpeed:options.independent ? nil : speed)
        let increment = scale.increment(delta, endingAt:v)
        if routed {
            guard mixer.active else { cancelStroke(); return }
            let value = min(1,max(0,mixer.level+increment))
            mixer.level = value
            vibrate(value,token:token,time:time)
            if ticks.changed(value) {
                display(side,target,value)
            }
            return
        }
        if target.media {
            let span = target == .seek ? options.seekSeconds : 1
            mediaDelta = min(span,max(-span,mediaDelta + increment*span))
            if time-lastWrite > 1.0/25 {
                lastWrite = time
                let label = target == .seek ? String(format:"%+.1f с",mediaDelta) : String(format:"%+.0f%%",mediaDelta*100)
                display(side,target,abs(mediaDelta)/span,text:label)
            }
            return
        }
        guard let current else { return }
        let level = min(1,max(target == .brightness ? 0.02 : 0,current+increment))
        guard level != current else { return }
        self.current = level
        pending = level
        vibrate(level,token:token,time:time)
        if time-lastWrite >= 1.0/60 { flush() }
    }
}
