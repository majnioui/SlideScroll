import ApplicationServices
import Foundation

/// What a scan read about one window.
struct WindowInfo {
    var title: String?
    var position: CGPoint?
    var size: CGSize?
    // Only read for windows not in a strip yet.
    var appName: String?
    var resizable = false
    /// It's the focused window of the active app.
    var hasFocus = false
}

/// Every window as it was at one moment.
struct Scan {
    /// When the scan started, in seconds since boot.
    let at: Double
    var listing = AX.Listing()
    var info: [CGWindowID: WindowInfo] = [:]
}

/// Reads all windows away from the engine's queue: an app that hangs, or is
/// still launching, holds up each Accessibility call for `AX.timeout`.
final class Scanner {
    private let queue = DispatchQueue(label: "scanner", qos: .userInitiated)

    /// Scan in the background. `known` are the windows in a strip.
    func scan(_ known: [CGWindowID: Window], done: @escaping (Scan) -> Void) {
        queue.async { done(Scanner.read(known)) }
    }

    /// Scan now. Apps are asked side by side, so one that's slow doesn't add
    /// to the wait for the others.
    static func read(_ known: [CGWindowID: Window]) -> Scan {
        var scan = Scan(at: ProcessInfo.processInfo.systemUptime)
        let onScreen = AX.onScreenWindows()
        let ids = Set(onScreen.map(\.0)), knownIDs = Set(known.keys)
        let pids = Set(onScreen.map(\.1)).union(known.values.map(\.pid)).sorted()
        var parts = [(AX.Listing, [CGWindowID: WindowInfo])?](repeating: nil, count: pids.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: pids.count) { i in
            let part = read(pids[i], onScreen: ids, known: knownIDs)
            lock.withLock { parts[i] = part }
        }
        for (listing, info) in parts.compactMap({ $0 }) {
            scan.listing.windows += listing.windows
            scan.listing.unanswered += listing.unanswered
            scan.listing.elsewhere += listing.elsewhere
            scan.info.merge(info) { a, _ in a }
        }
        return scan
    }

    private static func read(_ pid: pid_t, onScreen: Set<CGWindowID>, known: Set<CGWindowID>) -> (AX.Listing, [CGWindowID: WindowInfo]) {
        var listing = AX.Listing()
        var info: [CGWindowID: WindowInfo] = [:]
        guard let windows = AX.appWindows(pid, only: onScreen, known: known, elsewhere: &listing.elsewhere) else {
            // An app that quit fails the same way as a slow one, but its
            // windows are gone for good.
            if AX.isRunning(pid) { listing.unanswered.append(pid) }
            return (listing, info)
        }
        for w in windows {
            let start = ProcessInfo.processInfo.systemUptime
            var i = WindowInfo(title: w.title)
            // It stopped answering: asking for more would only wait again.
            // Its known windows are kept, and new ones join on a later scan.
            if ProcessInfo.processInfo.systemUptime - start >= Double(AX.timeout) * 0.8 {
                listing.unanswered.append(pid)
                break
            }
            i.position = w.position
            i.size = w.size
            if !known.contains(w.id) {
                i.appName = AX.appName(pid)
                i.resizable = w.isResizable
                i.hasFocus = AX.isFrontmost(pid) && AX.focusedWindow(of: pid) == w.id
            }
            listing.windows.append(w)
            info[w.id] = i
        }
        return (listing, info)
    }
}

/// Asks macOS which window has focus without waiting long for the answer.
final class FocusReader {
    private final class Reply {
        let lock = NSLock()
        let done = DispatchSemaphore(value: 0)
        var id: CGWindowID?
        var gaveUp = false
    }

    private let queue = DispatchQueue(label: "focus-reader", qos: .userInteractive)
    private let lock = NSLock()
    private var busy = false

    /// The focused window, or nil if there's none or it takes longer than
    /// `wait` to find out; an answer after that goes to `late`. While an
    /// earlier question is still unanswered this doesn't wait at all.
    func read(within wait: Double, late: ((CGWindowID) -> Void)? = nil) -> CGWindowID? {
        let free = lock.withLock { () -> Bool in
            defer { busy = true }
            return !busy
        }
        guard free else { return nil }
        let reply = Reply()
        queue.async { [self] in
            let id = AX.focusedWindowID()
            lock.withLock { busy = false }
            let gaveUp = reply.lock.withLock { () -> Bool in
                reply.id = id
                return reply.gaveUp
            }
            reply.done.signal()
            if gaveUp, let id { late?(id) }
        }
        _ = reply.done.wait(timeout: .now() + wait)
        return reply.lock.withLock {
            // Answered just now counts as in time.
            if reply.id == nil { reply.gaveUp = true }
            return reply.id
        }
    }
}
