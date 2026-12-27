import AppKit

/// Opens the app's window, or brings it forward if it's already open.
final class WindowLauncher {
    static let flag = "--window"
    private var window: NSRunningApplication?
    private var isOpening = false

    func open() {
        if let window, !window.isTerminated {
            window.activate(options: .activateAllWindows)
            return
        }
        guard !isOpening else { return }
        isOpening = true
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.addsToRecentItems = false
        configuration.arguments = [Self.flag]
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { app, error in
            if let error { NSLog("Couldn't open the window: \(error)") }
            DispatchQueue.main.async {
                self.window = app
                self.isOpening = false
            }
        }
    }
}
