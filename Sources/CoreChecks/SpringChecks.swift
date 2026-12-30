import SlideScrollCore

private func settleTime(_ stiffness: Double, dt: Double) -> Double {
    var s = Spring(0)
    s.stiffness = stiffness
    s.target = 500
    var t = 0.0
    while !s.isSettled {
        s.step(dt)
        expect(s.value <= 501, "overshot to \(s.value)")
        t += dt
        if t > 2 { expect(false, "never settled"); break }
    }
    return t
}

func layoutSpringIsGentle() {
    let t = settleTime(layoutStiffness, dt: 1.0 / 60)
    expect((0.25..<0.6).contains(t), "settled in \(t)s")
}

func followSpringIsTightAndSurvivesLateFrames() {
    expect(settleTime(followStiffness, dt: 1.0 / 120) < 0.25)
    // A 33 ms hitch must not blow up a stiff spring.
    expect(settleTime(followStiffness, dt: 1.0 / 30) < 0.3)
}

func layoutMotionSpreadsTravelAcrossFrames() {
    for hz in [60.0, 120.0] {
        var s = Spring(0)
        for _ in 0..<Int(hz * 0.4) {
            s.target = 836
            s.stiffness = layoutStiffness
            let before = s.value
            s.step(1 / hz)
            expect(s.value >= before && s.value - before < 4300 / hz, "uneven layout step at \(hz) Hz")
        }
        expect(s.isSettled, "repeated layout pass restarted motion")
    }
    var s = Spring(0)
    s.target = 836
    s.step(0.1)
    expect(s.value < 345 && s.value > 255, "too much travel during focus change")
    s.target = -100
    for _ in 0..<50 { s.step(1 / 60) }
    expect(s.value == -100, "interrupted transition used stale target")
}

func layoutTimingIsIndependentOfFrameRate() {
    var one = Spring(0)
    one.target = 836
    var many = one
    one.step(0.2)
    for _ in 0..<24 { many.step(1 / 120) }
    expect(abs(one.value - many.value) < 0.001)
    expect(abs(one.velocity - many.velocity) < 0.001)
    expect(one.value > 0.85 * one.target)
    let speed = many.velocity
    many.target = 1200
    expect(many.velocity == speed)
    many.step(1 / 120)
    expect(many.value > one.value)
}

func swipeTracksMovingTarget() {
    var s = Spring(0)
    s.stiffness = followStiffness
    for i in 1...30 {
        s.target = Double(i) * 10
        s.step(1 / 60)
    }
    expect(s.target - s.value < 10, "more than a frame behind")
    s.stiffness = layoutStiffness
    s.target = 400
    for _ in 0..<30 { s.step(1 / 60) }
    expect(s.value == 400)
}

func parkedWindowStartsNextMoveFromRest() {
    var s = Spring(8)
    for destination in [-820.0, 8, -820, 8] {
        s.target = destination
        for _ in 0..<60 {
            if s.isSettled { break }
            let previous = s.value
            s.step(1 / 60)
            expect(abs(s.value - previous) < 72, "jump after changing focus")
        }
        expect(s.value == destination && s.velocity == 0, "residual motion after the clock stopped")
    }
}

/// Moving again just before the last move has fully come to rest starts as
/// gently as from a standstill, instead of leaping.
func moveFromTailStartsGently() {
    func biggestStep(velocity: Double) -> Double {
        var s = Spring(1671)
        s.velocity = velocity
        s.target = 844
        var biggest = 0.0
        for _ in 0..<60 {
            let before = s.value
            s.step(1.0 / 60)
            biggest = max(biggest, abs(s.value - before))
        }
        return biggest
    }
    let rest = biggestStep(velocity: 0)
    for v in [-60.0, -20, 1, 30, 60] {
        expect(biggestStep(velocity: v) < rest * 1.1, "leapt when starting at \(v) pt/s")
    }
}
