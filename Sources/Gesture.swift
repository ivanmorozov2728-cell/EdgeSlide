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
    static let typingDelay = 0.30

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
        if phase == .waiting {
            samples += 1
            let elapsed = time - startTime
            let dx = abs(x-startX)
            // Let the fingertip settle. Ambiguous starts wait for more travel
            // without moving the control. Reject clear sideways intent early.
            if elapsed > 0.85 || dx > max(0.016, abs(dy) * 0.18) {
                phase = .blocked
                return nil
            }
            guard samples >= 3, elapsed >= 0.035, abs(dy) >= 0.05,
                  dx <= abs(dy) * 0.18 else { return nil }

            phase = .active
            referenceX = x
            referenceY = y
            lastY = y
            // Preserve a fast swipe's travel beyond the initial dead zone.
            return dy - (dy < 0 ? -0.04 : 0.04)
        }

        // Check the direction over short sections of the stroke instead of
        // accumulating small lateral deviations for the entire gesture.
        let lateral = abs(x-referenceX)
        let vertical = abs(y-referenceY)
        if lateral > max(0.014, vertical * 0.24) {
            phase = .blocked
            return nil
        }
        // A single noisy frame may pause output but cannot end the stroke.
        guard lateral <= max(0.008, vertical * 0.21) else { return nil }
        if vertical >= 0.06 {
            referenceX = x
            referenceY = y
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
