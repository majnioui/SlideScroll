import Foundation
import SlideScrollCore

/// Feed a 100 Hz swipe moving 0.01 per frame, with these finger counts.
private func swipe(_ counts: [Int]) -> (events: [SwipeTracker.Event], recoveries: Int) {
    var tracker = SwipeTracker(), events: [SwipeTracker.Event] = [], recoveries = 0
    for (i, n) in counts.enumerated() {
        if let e = tracker.frame(count: n, fingers: 4, x: 0.2 + 0.01 * Double(i), y: 0.5, at: Double(i) * 0.01) { events.append(e) }
        if tracker.recovered != nil { recoveries += 1 }
    }
    return (events, recoveries)
}

private func travel(_ events: [SwipeTracker.Event]) -> Double {
    events.reduce(0) { if case .moved(let d) = $1 { return $0 + d }; return $0 }
}

private func ends(_ events: [SwipeTracker.Event]) -> Int {
    events.filter { if case .ended = $0 { return true }; return false }.count
}

func swipeSurvivesLostFinger() {
    let whole = [Int](repeating: 4, count: 20)
    var dropped = whole
    dropped[10] = 3
    dropped[11] = 3
    let a = swipe(whole + [0]), b = swipe(dropped + [0])
    expect(ends(a.events) == 1 && ends(b.events) == 1, "a lost finger ended the swipe")
    expect(b.events.last == b.events.first { if case .ended = $0 { return true }; return false }, "ended early")
    expect(abs(travel(a.events) - travel(b.events)) < 1e-9, "travel was lost with the finger")
    expect(a.recoveries == 0 && b.recoveries == 1)
    guard case .ended(let v)? = b.events.last else { return expect(false, "no end") }
    expect(abs(v - 1) < 0.05, "speed jumped after the dropout")
}

func swipeEndsWhenFingersLift() {
    let down = [Int](repeating: 4, count: 10)
    // All at once: right away.
    expect(ends(swipe(down + [0]).events) == 1)
    // One after the other: once, and not later than the last finger.
    expect(ends(swipe(down + [3, 2, 0]).events) == 1)
    // One finger stays off: it was lifted.
    expect(ends(swipe(down + [3, 3, 3, 3]).events) == 0)
    expect(ends(swipe(down + [3, 3, 3, 3, 3, 3]).events) == 1)
    // Back only after a long gap with no frames: a new gesture.
    var t = SwipeTracker()
    for i in 0..<5 { _ = t.frame(count: 4, fingers: 4, x: 0.01 * Double(i), y: 0.5, at: 0.01 * Double(i)) }
    _ = t.frame(count: 3, fingers: 4, x: 0, y: 0, at: 0.05)
    guard case .ended? = t.frame(count: 4, fingers: 4, x: 0.9, y: 0.5, at: 0.5) else {
        return expect(false, "leapt to where new fingers landed")
    }
}

/// A steady swipe moves the strip by the same amount every frame, whatever
/// the trackpad's rate and however late its reports arrive.
func steadySwipeMovesEvenly() {
    for (reportEvery, refresh) in [(0.008, 60.0), (0.011, 60), (0.008, 120), (0.011, 120)] {
        var path = SwipePath()
        // The trackpad's clock is 5 s behind ours.
        var reports: [(t: Double, late: Double)] = []
        for i in 0..<200 {
            let unevenness = Double(i * 7 % 5)
            reports.append((t: Double(i) * reportEvery, late: 0.001 + unevenness * 0.0004))
        }
        var next = 0, shown: [Double] = []
        for n in 6..<60 {
            let t = Double(n) / refresh
            while next < reports.count, reports[next].t + reports[next].late <= t {
                path.add(1500 * reports[next].t, at: reports[next].t, arrived: reports[next].t + reports[next].late + 5)
                next += 1
            }
            if let p = path.position(at: t + 5 - SwipePath.delay) { shown.append(p) }
        }
        let steps = zip(shown, shown.dropFirst()).map { $1 - $0 }.dropFirst(3)
        let even = 1500 / refresh
        expect(steps.allSatisfy { abs($0 - even) < even * 0.02 }, "uneven at \(reportEvery * 1000) ms and \(Int(refresh)) Hz")
    }
}
