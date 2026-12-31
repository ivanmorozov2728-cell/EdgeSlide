// Reserve only the short contact and the tap-to-click events macOS may
// deliver after lift. Never drop an up whose down reached the application.
struct ClickGuard {
    enum ButtonEvent { case down, drag, up }
    private var contact: UInt64?
    private var deadline = 0.0
    private(set) var swallowing = false

    mutating func begin(_ token: UInt64, at now: Double) {
        contact = token
        deadline = now + 0.31
    }

    mutating func lift(at now: Double) {
        deadline = min(deadline, now + 0.12)
    }

    mutating func cancel() { contact = nil }

    func armed(at now: Double) -> Bool { contact != nil && now <= deadline }

    mutating func suppress(_ event: ButtonEvent, token: UInt64, at now: Double) -> Bool {
        switch event {
        case .down:
            swallowing = contact == token && armed(at:now)
            return swallowing
        case .drag:
            return swallowing
        case .up:
            defer { swallowing = false }
            return swallowing
        }
    }
}
