import Foundation

/// Critically damped motion for one coordinate. Changing the target preserves
/// velocity so repeated shortcuts and swipe releases stay continuous.
public struct Spring: Equatable {
    public var value: Double
    public var velocity: Double
    public var target: Double {
        didSet { if target != oldValue { glide = nil; retargeted = true } }
    }
    public var stiffness: Double {
        didSet { if stiffness != oldValue { glide = nil } }
    }

    /// Ease the goal forward during a move from rest. A single large step
    /// would spend most of the travel while apps are busy changing focus.
    private struct Glide: Equatable {
        var goal: Double
        let speed: Double
        var remaining: Double
    }
    private var glide: Glide?
    /// Aimed at a new target that no step has moved towards yet.
    private var retargeted = false
    /// Slower than this counts as starting from rest: it's only the tail of
    /// the previous move, not momentum anyone would miss.
    private static let slow = 200.0

    public init(_ value: Double) {
        self.value = value
        velocity = 0
        target = value
        stiffness = layoutStiffness
    }

    public var isSettled: Bool {
        abs(value - target) < 1.0 && abs(velocity) < 20.0
    }

    public mutating func step(_ dt: Double) {
        guard dt > 0 else { return }
        if isSettled { settle(); return }

        // Start moving immediately, then feed in the rest over 160 ms.
        // A swipe or an interruption already has momentum and skips this.
        if retargeted && stiffness == layoutStiffness && abs(velocity) < Spring.slow {
            let duration = 0.16
            let goal = value + (target - value) * 0.2
            glide = Glide(goal: goal, speed: (target - goal) / duration, remaining: duration)
        }
        retargeted = false
        var time = dt
        if var g = glide {
            let h = min(time, g.remaining)
            advance(h, goal: g.goal, speed: g.speed)
            g.goal += g.speed * h
            g.remaining -= h
            glide = g.remaining > 0 ? g : nil
            time -= h
        }
        if time > 0 { advance(time, goal: target, speed: 0) }
        // The engine stops ticking as soon as isSettled becomes true.
        // Clear residual velocity now, before the next shortcut retargets us.
        if isSettled { settle() }
    }

    private mutating func settle() {
        glide = nil
        retargeted = false
        value = target
        velocity = 0
    }

    /// Exact solution for a stationary or constant-speed goal. Subtracting
    /// its steady-state path leaves a homogeneous critically damped spring.
    private mutating func advance(_ dt: Double, goal: Double, speed: Double) {
        let omega = stiffness.squareRoot()
        let path = goal - 2 * speed / omega
        let offset = value - path
        let slope = velocity - speed + omega * offset
        let decay = exp(-omega * dt)
        value = path + speed * dt + (offset + slope * dt) * decay
        velocity = speed + (velocity - speed - omega * slope * dt) * decay
    }
}

public let layoutStiffness = 1024.0
/// Keep the target tracking delay below one 60 Hz refresh at steady speed.
public let followStiffness = 16_900.0
