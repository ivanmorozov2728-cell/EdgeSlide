import Foundation

enum Control: String, CaseIterable {
    case brightness = "Яркость", volume = "Громкость", off = "Выключено"
    var icon: String {
        switch self {
        case .brightness: return "sun.max.fill"
        case .volume: return "speaker.wave.2.fill"
        case .off: return "minus.circle"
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
    static let typingDelay = 0.45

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
        if guarded && (broad || sinceKey < Self.typingDelay) {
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
        // Normalized coordinates have different physical scales. A slope of
        // 0.09 corresponds to about 8.5 degrees on a 1.65:1 trackpad.
        // Test both the full path and short segments, including after a turn.
        let dx = abs(x-startX)
        let segmentY = abs(y-referenceY)
        let localDrift = abs(x-referenceX)
        let tolerance = 0.004
        let offAxisStart = phase == .waiting && dx > max(tolerance, abs(dy) * 0.09)
        if dx > 0.014 || offAxisStart || localDrift > max(tolerance, segmentY * 0.09) {
            phase = .blocked
            return nil
        }
        if segmentY >= 0.035 {
            referenceX = x
            referenceY = y
        }
        if phase == .waiting {
            samples += 1
            if time - startTime > 0.85 {
                phase = .blocked
                return nil
            }
            guard samples >= 3, time - startTime >= 0.075, abs(dy) >= 0.075 else { return nil }
            phase = .active
            lastY = y
            return dy.sign == .minus ? -0.01 : 0.01
        }
        guard abs(dy) >= 0.002 else { return nil }
        lastY = y
        return dy
    }
}

struct LevelTicks {
    private var previous: Int?
    mutating func changed(_ level: Double) -> Bool {
        let value = Int((level * 100).rounded())
        defer { previous = value }
        return previous != nil && previous != value
    }
}
