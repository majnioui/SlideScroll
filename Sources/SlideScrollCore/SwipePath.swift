/// Where a swipe has taken the strip over time, to read off at any moment.
///
/// The trackpad reports fingers at its own rate, so some frames of the display
/// get two reports and some one. Moving by whatever came in since the last
/// frame makes a steady swipe judder. Instead each frame asks where the
/// fingers were at one fixed time before it, between two reports.
public struct SwipePath {
    /// How far back to look: just over the time between two reports and the
    /// time they take to arrive, so there's nearly always one on either side.
    public static let delay = 0.014

    private var points: [(t: Double, position: Double)] = []
    /// From the trackpad's clock to ours: the report that arrived soonest
    /// after it was taken says most about the difference.
    private var clockOffset = Double.infinity

    public init() {}

    public var isEmpty: Bool { points.isEmpty }

    /// The strip is at `position` as of a report taken at `t` on the
    /// trackpad's clock, which reached us at `arrived` on ours.
    public mutating func add(_ position: Double, at t: Double, arrived: Double) {
        clockOffset = min(clockOffset, arrived - t)
        if let last = points.last, t <= last.t {
            points[points.count - 1].position = position
        } else {
            points.append((t, position))
        }
        if points.count > 64 { points.removeFirst(32) }
    }

    /// Where the strip was at this time on our clock. Before the first report
    /// that's where it started; after the last, where it got to.
    public func position(at time: Double) -> Double? {
        guard let first = points.first, let last = points.last else { return nil }
        let t = time - clockOffset
        if t <= first.t { return first.position }
        if t >= last.t { return last.position }
        let i = points.lastIndex { $0.t <= t }!
        let (a, b) = (points[i], points[i + 1])
        return a.position + (b.position - a.position) * (t - a.t) / (b.t - a.t)
    }
}
