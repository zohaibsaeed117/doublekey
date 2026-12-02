// Decides which key events are switch chatter and should be dropped.
//
// A keyDown is chatter when the same key was released less than `threshold`
// ago and no other key was pressed in between. The keyUp that belongs to a
// dropped keyDown is dropped as well, so apps never see half a keystroke.
//
// A keyDown is also dropped when the same key is already down and was pressed
// less than `duplicateWindow` ago. Wireless keyboards produce this when a key
// press packet is sent twice; a real second press always has a keyUp first.
struct Debouncer {
    var thresholdNs: UInt64
    private(set) var blocked = 0

    private var lastUp = [UInt64](repeating: 0, count: 256)
    private var swallowUp = [Bool](repeating: false, count: 256)
    private var lastDown = -1
    private var isDown = [Bool](repeating: false, count: 256)
    private var downAt = [UInt64](repeating: 0, count: 256)

    /// How long a key that is still down blocks a repeated keyDown. Longer than
    /// `thresholdNs` because a resent packet can arrive late; bounded so a lost
    /// keyUp can't block the key for good.
    static let duplicateWindowNs: UInt64 = 500_000_000

    init(thresholdMs: Int) {
        thresholdNs = UInt64(thresholdMs) * 1_000_000
    }

    /// Returns true if the event should reach the system.
    /// `shortcut` is true when Command, Control or Option is held. Shortcuts are
    /// never debounced: system hotkeys like Command-Space (Spotlight) must
    /// always get their keyDown, and chatter on a shortcut is rare and harmless.
    mutating func keyDown(_ code: Int, at t: UInt64, shortcut: Bool = false) -> Bool {
        let k = code & 0xFF
        if shortcut {
            lastDown = k
            swallowUp[k] = false
            isDown[k] = true
            downAt[k] = t
            return true
        }
        if isDown[k], t >= downAt[k], t - downAt[k] < Debouncer.duplicateWindowNs {
            blocked += 1
            return false
        }
        if k == lastDown, lastUp[k] != 0, t >= lastUp[k], t - lastUp[k] < thresholdNs {
            swallowUp[k] = true
            blocked += 1
            return false
        }
        lastDown = k
        isDown[k] = true
        downAt[k] = t
        return true
    }

    /// Returns true if the event should reach the system.
    mutating func keyUp(_ code: Int, at t: UInt64) -> Bool {
        let k = code & 0xFF
        isDown[k] = false
        // Track the swallowed release too, so a burst of several bounces is caught.
        lastUp[k] = t
        if swallowUp[k] {
            swallowUp[k] = false
            return false
        }
        return true
    }
}
