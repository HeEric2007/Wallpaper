import AppKit

/// Reports when nobody can see the desktop: display asleep, screen locked, or another user active.
final class SessionMonitor {
    private var reasons: Set<String> = [] {
        didSet { if reasons.isEmpty != oldValue.isEmpty { onChange(!reasons.isEmpty) } }
    }
    private let onChange: (Bool) -> Void

    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        let workspace = NSWorkspace.shared.notificationCenter
        watch(workspace, NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "asleep")
        watch(workspace, NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, "switched")
        watch(DistributedNotificationCenter.default(), .init("com.apple.screenIsLocked"), .init("com.apple.screenIsUnlocked"), "locked")
    }

    private func watch(_ center: NotificationCenter, _ start: Notification.Name, _ end: Notification.Name, _ reason: String) {
        center.addObserver(forName: start, object: nil, queue: .main) { [weak self] _ in self?.reasons.insert(reason) }
        center.addObserver(forName: end, object: nil, queue: .main) { [weak self] _ in self?.reasons.remove(reason) }
    }
}
