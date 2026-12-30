import CoreGraphics
import Foundation

/// Applies window positions and sizes on one serial queue per app.
///
/// Each Accessibility call blocks until the target app answers, and some apps
/// (Electron, Chrome, Xcode) take several milliseconds. Doing every move from
/// the engine would let the slowest app set the frame rate for every window.
/// Instead the engine posts the latest position, and each app's queue applies
/// it when it can: a slow app skips frames, everything else stays smooth.
/// Resizes go the same way, and each one reports back the size the app
/// actually took as `Command.resized`.
final class Mover {
    /// Longest `flush` waits for an app that's slow to take its last move.
    private static let flushTimeout: DispatchTimeInterval = .seconds(1)
    typealias Move = (Window, Double, Double)
    /// Keep a burst of frame writes from repeatedly toggling app animations.
    private static let idleDelay: DispatchTimeInterval = .milliseconds(250)
    /// How long an app gets to settle on a size other than the one asked for.
    private static let settleDelay: DispatchTimeInterval = .milliseconds(150)
    /// In verbose mode, batches slower than this are logged.
    private static let slowBatch: TimeInterval = 0.012

    private final class App {
        let pid: pid_t
        let queue: DispatchQueue
        let lock = NSLock()
        /// Latest requested position and size per window; older ones are replaced.
        var moves: [CGWindowID: (Window, Double, Double)] = [:]
        var sizes: [CGWindowID: (Window, Double, Double)] = [:]
        /// A drain is queued or running: new requests just join it.
        var scheduled = false
        // Access only on this app's serial queue.
        private var restoreUI = false
        private var idleTimer: DispatchSourceTimer?

        init(pid: pid_t) {
            self.pid = pid
            queue = DispatchQueue(label: "mover-\(pid)", qos: .userInteractive)
        }

        func post(_ update: (App) -> Void) {
            let start = lock.withLock { () -> Bool in
                update(self)
                defer { scheduled = true }
                return !scheduled
            }
            if start { queue.async(execute: drain) }
        }

        /// Apply everything waiting, resizes first, until nothing is left.
        func drain() {
            while true {
                let (sizes, moves) = lock.withLock { () -> ([(Window, Double, Double)], [(Window, Double, Double)]) in
                    defer { self.sizes = [:]; self.moves = [:] }
                    if self.sizes.isEmpty && self.moves.isEmpty { scheduled = false }
                    return (Array(self.sizes.values), Array(self.moves.values))
                }
                if sizes.isEmpty && moves.isEmpty { return }
                apply(sizes: sizes, moves: moves)
            }
        }

        func endMotion() {
            idleTimer?.cancel()
            idleTimer = nil
            if restoreUI { AX.setEnhancedUI(pid, true) }
            restoreUI = false
        }

        private func apply(sizes: [(Window, Double, Double)], moves: [Move]) {
            if idleTimer == nil {
                restoreUI = AX.enhancedUI(pid)
                if restoreUI { AX.setEnhancedUI(pid, false) }
                let timer = DispatchSource.makeTimerSource(queue: queue)
                timer.setEventHandler { [weak self] in self?.endMotion() }
                timer.resume()
                idleTimer = timer
            }
            let start = Date()
            for (win, w, h) in sizes {
                win.setSize(w, h)
                let want = CGSize(width: w, height: h)
                let got = win.size ?? want
                if abs(got.width - w) <= 1 && abs(got.height - h) <= 1 {
                    Engine.shared?.send(.resized(win.id, want: want, got: got))
                } else {
                    // Chrome and Electron apps resize a moment later, and until
                    // then report the size they had: look again before taking
                    // the answer as the size the app settled on.
                    queue.asyncAfter(deadline: .now() + Mover.settleDelay) {
                        Engine.shared?.send(.resized(win.id, want: want, got: win.size ?? want))
                    }
                }
            }
            for (win, x, y) in moves {
                win.setPosition(x, y)
            }
            idleTimer?.schedule(deadline: .now() + Mover.idleDelay)
            let took = Date().timeIntervalSince(start)
            if took > Mover.slowBatch {
                Log.debug("app \(pid) took \(Int(took * 1000)) ms to move or resize \(sizes.count + moves.count) window(s)")
            }
        }
    }

    private var apps: [pid_t: App] = [:]

    private func app(_ pid: pid_t) -> App {
        if let app = apps[pid] { return app }
        let app = App(pid: pid)
        apps[pid] = app
        return app
    }

    func setPositions(_ moves: [Move], for pid: pid_t) {
        app(pid).post { lane in
            for move in moves { lane.moves[move.0.id] = move }
        }
    }

    /// Resize a window; the size it really took comes back as `Command.resized`.
    func setSize(_ win: Window, _ w: Double, _ h: Double) {
        app(win.pid).post { $0.sizes[win.id] = (win, w, h) }
    }

    /// Drop every move and resize not yet applied and wait for those being
    /// applied to land, so moves made right after this aren't undone by older ones.
    func flush() {
        for app in apps.values {
            app.lock.withLock {
                app.moves = [:]
                app.sizes = [:]
            }
            let done = DispatchSemaphore(value: 0)
            app.queue.async { app.endMotion(); done.signal() }
            _ = done.wait(timeout: .now() + Mover.flushTimeout)
        }
    }

    /// Drop the moves and resizes not yet applied to one window and wait for
    /// any being applied to land. Other windows, and other apps, carry on.
    func cancel(_ win: Window) {
        guard let app = apps[win.pid] else { return }
        app.lock.withLock {
            app.moves[win.id] = nil
            app.sizes[win.id] = nil
        }
        let done = DispatchSemaphore(value: 0)
        app.queue.async { done.signal() }
        _ = done.wait(timeout: .now() + Mover.flushTimeout)
    }

    /// Forget the queues of apps that no longer have managed windows.
    func retain(pids: Set<pid_t>) {
        for (pid, lane) in apps where !pids.contains(pid) {
            lane.queue.async { lane.endMotion() }
            apps[pid] = nil
        }
    }
}

/// Focuses windows on a queue of its own. Bringing an app to the front waits
/// for it to answer, and a slow one (Electron, Chrome) can take a tenth of a
/// second: done on the engine's queue, that would hold up the animation the
/// focus change just started. Each focus reports back as `Command.focused`.
///
/// It also keeps pinned windows on top. Columns scroll underneath them, but
/// macOS stacks windows by when they were last focused, so a column that
/// passed under a pin would otherwise cover it.
final class Focuser {
    private let queue = DispatchQueue(label: "focuser", qos: .userInteractive)
    private let lock = NSLock()
    /// The window to focus next; a newer request replaces one not yet started.
    private var focus: Window?
    /// Pinned windows to raise afterwards.
    private var raise: [Window]?
    private var scheduled = false

    /// Focus a window, then raise the pinned ones above it.
    func focus(_ win: Window, pins: [Window]) {
        post { $0.focus = win; $0.raise = pins }
    }

    /// Raise the pinned windows, e.g. after the user clicked another window.
    func raise(_ pins: [Window]) {
        guard !pins.isEmpty else { return }
        post { $0.raise = pins }
    }

    private func post(_ update: (Focuser) -> Void) {
        let start = lock.withLock { () -> Bool in
            update(self)
            defer { scheduled = true }
            return !scheduled
        }
        guard start else { return }
        queue.async { [self] in
            while true {
                let job = lock.withLock { () -> (Window?, [Window]?) in
                    defer { focus = nil; raise = nil }
                    if focus == nil && raise == nil { scheduled = false }
                    return (focus, raise)
                }
                guard job.0 != nil || job.1 != nil else { return }
                job.0?.focus()
                // Raising doesn't activate the app, so focus stays where it is.
                job.1?.forEach { $0.raise() }
                if let win = job.0 { Engine.shared?.send(.focused(win.id)) }
            }
        }
    }
}
