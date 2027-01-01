import Foundation

enum Control: String, CaseIterable, Codable {
    case brightness = "Яркость", volume = "Громкость", off = "Выключено"
    case keyboard = "Подсветка клавиатуры", seek = "Перемотка", player = "Громкость приложения"
    var media: Bool { self == .seek || self == .player }
    var icon: String {
        switch self {
        case .brightness: return "sun.max.fill"
        case .volume: return "speaker.wave.2.fill"
        case .off: return "minus.circle"
        case .keyboard: return "keyboard"
        case .seek: return "forward.fill"
        case .player: return "music.note"
        }
    }
}

struct EdgeGesture {
    enum Phase { case idle, waiting, active, blocked }
    private(set) var phase = Phase.idle
    private var startX = 0.0, lastY = 0.0
    private var referenceX = 0.0, referenceY = 0.0
    private var identity = 0
    private var startTime = 0.0
    private var samples = 0
    private var guarded = true
    static let typingDelay = 0.65
    static let deadZone = 0.04
    var cooldown = Self.typingDelay
    var tolerance = 0.18
    var horizontal = false

    mutating func cancel() { phase = .blocked }
    private(set) var left = false

    func locksCursor(leftAction: Control, rightAction: Control) -> Bool {
        (phase == .waiting || phase == .active) && (left ? leftAction : rightAction) != .off
    }

    mutating func move(_ count: Int, _ id: Int, _ x: Double, _ y: Double, width: Double,
                       time: TimeInterval, protection: Bool = true, broad: Bool = false,
                       sinceKey: TimeInterval = .infinity) -> Double? {
        if count == 0 { phase = .idle; return nil }
        guard count == 1, phase != .blocked else { phase = .blocked; return nil }
        if phase == .idle { guarded = protection }
        if guarded && (broad || sinceKey < cooldown) {
            phase = .blocked
            return nil
        }
        if phase == .idle {
            startTime = time
            samples = 1
            left = x < 0.5
            guard min(x,1-x) <= width else { phase = .blocked; return nil }
            identity = id
            startX = x
            referenceX = x
            referenceY = y
            lastY = y
            phase = .waiting
            return nil
        }
        guard identity == id, (left ? x : 1-x) <= width + 0.035 else {
            phase = .blocked
            return nil
        }
        let dy = y-lastY
        if phase == .waiting {
            samples += 1
            let elapsed = time - startTime
            let dx = abs(x-startX) * (horizontal ? 0.42 : 1)
            // Let the fingertip settle. Ambiguous starts wait for more travel
            // without moving the control. Reject clear sideways intent early.
            if elapsed > 0.85 || dx > max(0.016, abs(dy) * tolerance) {
                phase = .blocked
                return nil
            }
            guard samples >= 3, elapsed >= 0.035, abs(dy) >= 0.05,
                  dx <= abs(dy) * tolerance else { return nil }

            phase = .active
            referenceX = x
            referenceY = y
            lastY = y
            // Preserve a fast swipe's travel beyond the initial dead zone.
            return dy - (dy < 0 ? -Self.deadZone : Self.deadZone)
        }

        // Check the direction over short sections of the stroke instead of
        // accumulating small lateral deviations for the entire gesture.
        let lateral = abs(x-referenceX) * (horizontal ? 0.42 : 1)
        let vertical = abs(y-referenceY)
        if lateral > max(0.014, vertical * (tolerance + 0.06)) {
            phase = .blocked
            return nil
        }
        // A single noisy frame may pause output but cannot end the stroke.
        guard lateral <= max(0.008, vertical * (tolerance + 0.03)) else { return nil }
        if vertical >= 0.06 {
            referenceX = x
            referenceY = y
        }
        guard abs(dy) >= 0.002 else { return nil }
        lastY = y
        return dy
    }
}

struct HapticSettings: Codable, Equatable {
    var swipe: Bool
    var doubleTap: Bool

    static func load(from store: UserDefaults = .standard) -> Self {
        if let data = store.data(forKey:"gestureHaptics"),
           let saved = try? JSONDecoder().decode(Self.self,from:data) { return saved }
        let enabled = store.object(forKey:"haptics") as? Bool ?? true
        let mix = store.data(forKey:"hapticMix").flatMap {
            try? JSONDecoder().decode([String:String].self,from:$0)
        }
        let silent = mix?["step"] == "silent" && mix?["landmark"] == "silent"
        return Self(swipe:enabled && !silent, doubleTap:enabled && store.string(forKey:"tapHaptic") != "off")
    }

    func save(to store: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { store.set(data,forKey:"gestureHaptics") }
    }
}

struct SwipeHaptics {
    private var mark: Int
    private var direction = 0

    init(level: Double) { mark = Int((level * 100).rounded()) }

    mutating func advance(to level: Double) -> Bool {
        let percent = level * 100
        let next = Int(percent.rounded())
        guard next != mark else { return false }
        let sign = next > mark ? 1 : -1
        // Ignore small reversals at the rounding boundary.
        if sign == -direction && abs(percent - Double(mark)) < 0.8 { return false }
        direction = sign
        mark = next
        return true
    }
}

struct ScreenAccess {
    private(set) var waiting = false

    mutating func canAttempt(authorized: Bool) -> Bool {
        if authorized { waiting = false }
        return !waiting
    }

    mutating func denied() { waiting = true }
}

struct LevelTicks {
    private var previous: Int?
    mutating func changed(_ level: Double) -> Bool {
        let value = Int((level * 100).rounded())
        defer { previous = value }
        return previous != nil && previous != value
    }
}

enum Side: Int, CaseIterable, Codable {
    case left, right, top, bottom
    var horizontal: Bool { self == .top || self == .bottom }
    var name: String { ["Слева","Справа","Сверху","Снизу"][rawValue] }
    var icon: String { ["rectangle.lefthalf.inset.filled","rectangle.righthalf.inset.filled","rectangle.tophalf.inset.filled","rectangle.bottomhalf.inset.filled"][rawValue] }
    func axes(_ x: Double, _ y: Double) -> (Double,Double) {
        switch self {
        case .left: return (x,y)
        case .right: return (1-x,y)
        case .top: return (1-y,x)
        case .bottom: return (y,x)
        }
    }
}

enum Shortcut: String, Codable, CaseIterable {
    case screenshot = "Снимок экрана", pause = "Только пауза"
    case off = "Выключено", mute = "Звук вкл. / выкл.", dim = "Минимум / вернуть", play = "Пуск / пауза", keys = "Подсветка вкл. / выкл."
}

enum TapZone { case whole, first, second }

struct TapSplit: Codable {
    var enabled = true
    var boundary = 50.0
    var first: Shortcut
    var second: Shortcut
}

struct Strip: Codable {
    var enabled: Bool
    var action: Control
    var width = 10.0
    var speed = 1.0
    var tap = Shortcut.off
    // Older preferences store one shortcut. Both zones inherit it until edited.
    var splitTaps: TapSplit?
    var zones: TapSplit {
        get { splitTaps ?? TapSplit(first:tap,second:tap) }
        set { splitTaps = newValue }
    }
    var hasTap: Bool { zones.enabled ? zones.first != .off || zones.second != .off : tap != .off }
    var responds: Bool { enabled && (action != .off || hasTap) }

    func shortcut(in zone: TapZone) -> Shortcut {
        switch zone {
        case .whole: return tap
        case .first: return zones.first
        case .second: return zones.second
        }
    }

    var reversed = false
    var calibration: Double?
    var learned = 0.18
    var useCalibration = true

    func tolerance(adaptive: Bool) -> Double {
        let baseline = useCalibration ? calibration ?? 0.18 : 0.18
        return adaptive ? baseline * 0.6 + learned * 0.4 : baseline
    }
    mutating func learn(_ slope: Double) {
        learned = learned * 0.92 + 0.08 * Self.fit(slope)
    }
    static func fit(_ slope: Double) -> Double { min(0.23,max(0.14,slope * 1.6 + 0.10)) }
}

struct TouchPath {
    let side: Side
    let id: Int
    let start: Double
    let u: Double
    let v: Double
    var zone: TapZone = .whole
    private(set) var tapFeedbackSent = false
    var across = 0.0
    var along = 0.0
    mutating func track(_ x: Double, _ y: Double) {
        across = max(across,abs(x-u))
        along = max(along,abs(y-v))
    }
    var slope: Double { across * (side.horizontal ? 0.42 : 1) / max(0.001,along) }
    var acceptable: Bool { along >= 0.16 && slope < 0.32 }
    private var withinTapBounds: Bool { across < 0.018 && along < 0.022 }
    func isTap(_ now: Double) -> Bool {
        (0.025...0.19).contains(now-start) && withinTapBounds
    }

    // AppKit can suppress a pulse after lift. Wait for a second stable sample
    // but leave actual command recognition to TapPair.accept on release.
    mutating func takeTapFeedback(pair: TapPair, at time: Double, interval: Double) -> Bool {
        guard !tapFeedbackSent, (0.012...0.19).contains(time-start), withinTapBounds,
              pair.matches(self, at:time, interval:interval) else { return false }
        tapFeedbackSent = true
        return true
    }
}

struct TapPair {
    var previous: TouchPath?

    func matches(_ path: TouchPath, at time: Double, interval: Double) -> Bool {
        guard let prior = previous else { return false }
        return prior.side == path.side && prior.zone == path.zone &&
            time-prior.start <= interval + 0.18 &&
            path.start-prior.start <= interval && path.start > prior.start &&
            abs(path.u-prior.u) < 0.045 && abs(path.v-prior.v) < 0.075
    }

    mutating func accept(_ path: TouchPath, end: Double, interval: Double) -> Bool {
        guard path.isTap(end) else { previous = nil; return false }
        if matches(path, at:end, interval:interval) {
            previous = nil
            return true
        }
        previous = path
        return false
    }
}

func hitSide(_ x: Double, _ y: Double, strips: [Strip]) -> Side? {
    // Side bands own the corners when both axes are enabled.
    Side.allCases.first { side in
        let band = strips[side.rawValue]
        return band.responds
            && side.axes(x,y).0 <= band.width/100
    }
}

func tapZone(_ side: Side, position: Double, strips: [Strip]) -> TapZone {
    let split = strips[side.rawValue].zones
    guard split.enabled else { return .whole }
    let track = SlideScale(side:side,strips:strips)
    let fraction = split.boundary / 100
    let first = side.horizontal ? position < track.lower + fraction * (track.upper-track.lower)
                                : position > 1 - fraction
    return first ? .first : .second
}

// The side bands own the corners, so the top and bottom sliders have
// a shorter usable track. Keep the activation threshold in physical units.
struct SlideScale {
    let lower: Double
    let upper: Double
    let multiplier: Double

    init(side: Side, strips: [Strip], sharedSpeed: Double? = nil) {
        func inset(_ side: Side) -> Double {
            let strip = strips[side.rawValue]
            return strip.responds ? strip.width / 100 : 0
        }
        lower = side.horizontal ? inset(.left) : 0
        upper = side.horizontal ? 1 - inset(.right) : 1
        let band = strips[side.rawValue]
        multiplier = (sharedSpeed ?? band.speed) * (band.reversed ? -1 : 1)
            / (upper - lower - EdgeGesture.deadZone)
    }

    func increment(_ delta: Double, endingAt position: Double) -> Double {
        func clamp(_ value: Double) -> Double { min(upper,max(lower,value)) }
        return (clamp(position) - clamp(position-delta)) * multiplier
    }
}

enum ShotMode: String, CaseIterable {
    case full = "Основной экран", area = "Область", window = "Окно"

    func arguments(destination: URL?, silent: Bool) -> [String] {
        var args = silent ? ["-x"] : []
        switch self {
        case .full: args += ["-m"]
        case .area: args += ["-i"]
        case .window: args += ["-i","-W"]
        }
        if let destination { args += ["-t","png",destination.path] }
        else { args += ["-c"] }
        return args
    }
}
