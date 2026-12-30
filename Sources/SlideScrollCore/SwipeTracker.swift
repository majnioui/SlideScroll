/// Turns finger positions, frame by frame, into horizontal swipes.
///
/// Trackpads now and then lose sight of a finger for a frame or so while it's
/// still down. Ending the swipe there would snap the strip mid-gesture, so a
/// swipe is held for a moment while some of its fingers are missing.
public struct SwipeTracker {
    public enum Event: Equatable {
        /// Moved by this fraction of the trackpad's width.
        case moved(Double)
        /// Let go, at this speed in trackpad widths per second.
        case ended(Double)
    }

    /// Horizontal travel, as a fraction of trackpad width, before a swipe is recognised.
    static let startThreshold = 0.015
    /// Longest a finger can go missing before it counts as lifted, in seconds.
    static let holdTime = 0.040

    /// Average finger position and timestamp from the last full frame.
    private var prev: (x: Double, y: Double, t: Double)?
    /// Movement before the swipe direction is decided.
    private var pending = (x: 0.0, y: 0.0)
    private var swiping = false
    /// Smoothed horizontal speed in trackpad widths per second.
    private var velocity = 0.0
    /// Since when fingers have been missing, and the fewest seen.
    private var missing: (since: Double, fewest: Int)?

    /// The last frame ended a dropout during a swipe: the fewest fingers
    /// seen, and how long it lasted in seconds.
    public private(set) var recovered: (fewest: Int, lasted: Double)?

    public init() {}

    /// A frame with `count` fingers down, of the `fingers` that make a swipe,
    /// averaging at `x`, `y`. The position only matters when all are down.
    public mutating func frame(count: Int, fingers: Int, x: Double, y: Double, at t: Double) -> Event? {
        recovered = nil
        guard count == fingers else { return incomplete(count, at: t) }
        if let m = missing {
            missing = nil
            if t - m.since > SwipeTracker.holdTime {
                // Too long to be a dropout: these fingers start afresh.
                let ended = end()
                prev = (x, y, t)
                return ended
            }
            if swiping { recovered = (m.fewest, t - m.since) }
        }
        defer { prev = (x, y, t) }
        guard let prev else { return nil }
        let (dx, dy) = (x - prev.x, y - prev.y)
        if swiping {
            velocity = 0.7 * velocity + 0.3 * (dx / max(t - prev.t, 1e-3))
            return .moved(dx)
        }
        pending.x += dx
        pending.y += dy
        guard abs(pending.x) > SwipeTracker.startThreshold, abs(pending.x) > 2 * abs(pending.y) else { return nil }
        swiping = true
        // Only what's past the threshold, so the strip doesn't start with a leap.
        return .moved(pending.x - (pending.x < 0 ? -1 : 1) * SwipeTracker.startThreshold)
    }

    private mutating func incomplete(_ count: Int, at t: Double) -> Event? {
        // Nothing to hold on to, or every finger is up: that's a real lift.
        guard prev != nil, count > 0 else { return end() }
        let since = missing?.since ?? t
        missing = (since, min(missing?.fewest ?? count, count))
        return t - since > SwipeTracker.holdTime ? end() : nil
    }

    private mutating func end() -> Event? {
        let ended = swiping ? Event.ended(velocity) : nil
        self = SwipeTracker()
        return ended
    }
}
