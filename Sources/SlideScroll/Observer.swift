import ApplicationServices
import Foundation

/// Window lifecycle events via AXObserver, so closing, opening or dragging a
/// window is handled at once instead of on the next poll.
///
/// Observers deliver through a run loop, so they live on a thread of their
/// own, which also attaches observers to newly launched apps.
final class Observer: Thread {
    /// Notifications registered on the app element.
    private static let appNotifications = [
        kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXApplicationActivatedNotification,
        kAXApplicationHiddenNotification, kAXApplicationShownNotification,
    ]
    /// Notifications registered on each window element.
    private static let windowNotifications = [
        kAXUIElementDestroyedNotification, kAXWindowMovedNotification, kAXWindowResizedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
    ]

    private final class AppObserver {
        let pid: pid_t
        let observer: AXObserver
        let app: AXUIElement
        var watched = Set<CGWindowID>()
        /// Its app has answered, so it's told what to report.
        private(set) var registered = false
        /// Its app has been asked for its windows and hasn't answered yet.
        var asking = false

        init?(pid: pid_t) {
            var observer: AXObserver?
            guard AXObserverCreate(pid, Observer.callback, &observer) == .success, let observer else { return nil }
            self.pid = pid
            self.observer = observer
            app = AXUIElementCreateApplication(pid)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }

        /// Register for the app's notifications the first time, and for those
        /// of windows we haven't seen yet.
        func register(_ windows: [Window]) {
            if !registered {
                registered = true
                for n in Observer.appNotifications {
                    AXObserverAddNotification(observer, app, n as CFString, nil)
                }
            }
            for w in windows where watched.insert(w.id).inserted {
                for n in Observer.windowNotifications {
                    AXObserverAddNotification(observer, w.element, n as CFString, nil)
                }
            }
            watched.formIntersection(windows.map(\.id))
        }

        func remove() {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
    }

    private static let callback: AXObserverCallback = { _, element, notification, _ in
        let command: Command
        switch notification as String {
        case kAXWindowMovedNotification, kAXWindowResizedNotification:
            guard let id = element.windowID else { return }
            // Mouse-driven moves are the user dragging; anything else is our
            // own animation or something like macOS tiling, which the engine sorts out.
            command = AX.mouseDown ? .windowDragged(id) : .windowMoved(id)
        case kAXFocusedWindowChangedNotification:
            // Here the element is the newly focused window.
            command = .focusChanged(element.windowID)
        case kAXApplicationActivatedNotification:
            // Dock click, Cmd-Tab, clicking a window: the app's own focused window
            // doesn't change, so ask the app which one it is.
            command = .focusChanged(element.pid.flatMap(AX.focusedWindow(of:)))
        default:
            command = .windowsChanged
        }
        Engine.shared?.send(command)
    }

    override func main() {
        var apps: [pid_t: AppObserver] = [:]
        var tick = 0
        let runLoop = CFRunLoopGetCurrent()!
        // An app that hangs or is still launching takes a while to answer.
        // Waiting for it here would hold back every other app's events.
        let asker = DispatchQueue(label: "observer-asker", qos: .userInitiated, attributes: .concurrent)
        func ask(_ obs: AppObserver) {
            if obs.asking { return }
            obs.asking = true
            let pid = obs.pid
            asker.async {
                var elsewhere: [CGWindowID] = []
                let windows = AX.appWindows(pid, only: nil, known: [], elsewhere: &elsewhere)
                CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) {
                    obs.asking = false
                    guard let windows, apps[pid] === obs else { return }
                    let new = !obs.registered
                    obs.register(windows)
                    // Windows may have come and gone before it was listened to.
                    if new { Engine.shared?.send(.windowsChanged) }
                }
                CFRunLoopWakeUp(runLoop)
            }
        }
        while true {
            tick &+= 1
            // Apps stay watched until they quit, so showing a hidden app
            // or a minimised window is still heard about at once.
            for pid in apps.keys where !AX.isRunning(pid) {
                apps.removeValue(forKey: pid)?.remove()
            }
            // New windows of known apps are announced by AXWindowCreated;
            // this once-a-second pass only catches what was missed.
            for obs in apps.values where tick % 4 == 0 || !obs.registered { ask(obs) }
            for pid in AX.onScreenPIDs() where apps[pid] == nil {
                if let obs = AppObserver(pid: pid) {
                    apps[pid] = obs
                    ask(obs)
                }
            }
            // Deliver notifications for a quarter second, then look for newly launched apps.
            if CFRunLoopRunInMode(.defaultMode, 0.25, false) == .finished {
                Thread.sleep(forTimeInterval: 0.25)
            }
        }
    }

    static func start() {
        let thread = Observer()
        thread.name = "observer"
        thread.qualityOfService = .userInteractive
        thread.start()
    }
}
