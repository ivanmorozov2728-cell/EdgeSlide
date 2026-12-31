import Foundation

// Main-thread state machine. Preview every step but keep only one hardware
// target. The rate limit survives lifts, reversals and rapid short gestures.
struct VolumeGate {
    struct Write: Equatable {
        let device: UInt32
        let value: Double
    }
    private(set) var device: UInt32?
    private(set) var pending: Write?
    private(set) var due = 0.0
    private var nextWrite = 0.0
    private var external = true
    private var sent = -1

    mutating func begin(device: UInt32, external: Bool, initial: Double) {
        cancel()
        guard device != 0, initial.isFinite else { return }
        self.device = device
        self.external = external
        sent = Int((initial*100).rounded())
    }

    mutating func offer(_ level: Double, now: Double) {
        guard let device, level.isFinite else { return }
        let percent = Int((max(0,min(1,level))*100).rounded())
        guard percent != sent else { pending = nil; return }
        let write = Write(device:device,value:Double(percent)/100)
        guard write != pending else { return }
        // Fix the deadline on the first change. Subsequent samples replace
        // only the value, so a continuous swipe cannot postpone delivery.
        if pending == nil { due = max(nextWrite,now) }
        pending = write
    }

    mutating func take(now: Double, output: UInt32) -> Write? {
        guard let request = pending else { return nil }
        guard request.device == output, now - due < 0.5 else { cancel(); return nil }
        guard now >= due else { return nil }
        pending = nil
        sent = Int((request.value*100).rounded())
        nextWrite = now + (external ? 0.2 : 0.04)
        return request
    }

    mutating func cancel() {
        device = nil
        pending = nil
        sent = -1
    }
}
