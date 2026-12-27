import Foundation

/// The menu bar app and the window are separate processes that share settings and the library.
/// These messages tell the other one when something changed.
enum AppMessage: String {
    case changed, quit, openWindow

    private static let sender = String(ProcessInfo.processInfo.processIdentifier)
    private var name: Notification.Name { .init("io.github.heeric2007.wallpaper.\(rawValue)") }

    func post() {
        Settings.synchronize()
        DistributedNotificationCenter.default().postNotificationName(
            name, object: Self.sender, userInfo: nil, deliverImmediately: true)
    }

    /// Calls `handler` on the main thread when another process posts this message.
    func observe(_ handler: @escaping () -> Void) {
        DistributedNotificationCenter.default().addObserver(forName: name, object: nil, queue: .main) { note in
            guard note.object as? String != Self.sender else { return }
            Settings.synchronize()
            handler()
        }
    }
}
