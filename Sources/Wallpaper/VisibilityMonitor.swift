import AppKit
import WallpaperCore

/// Pauses playback while no part of the desktop worth animating is visible.
///
/// macOS tells us when the desktop is completely hidden, such as behind a full-screen app.
/// It says nothing when a maximized window leaves only the menu bar strip showing, so while
/// the desktop might be visible we also check window positions every couple of seconds.
final class VisibilityMonitor {
    private unowned let engine: WallpaperEngine
    private var timer: DispatchSourceTimer?

    init(engine: WallpaperEngine) {
        self.engine = engine
        engine.onStateChange = { [weak self] in self?.check() }
        NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main
        ) { [weak self] note in if note.object is DesktopWindow { self?.check() } }
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.check() }
        }
    }

    private func check() {
        engine.repairPlacementIfNeeded()
        // Nothing to save if there's no animation or something else has already paused it.
        guard engine.isAnimated, engine.pauseReasons.subtracting(.hidden).isEmpty else { return stopPolling() }
        let screens = engine.windows.filter { $0.occlusionState.contains(.visible) }.compactMap(\.screen)
        guard !screens.isEmpty else {
            stopPolling()
            return engine.setPaused(true, for: .hidden)
        }
        startPolling()
        let windows = Self.windowFrames()
        engine.setPaused(screens.allSatisfy { Coverage.isCovered(Self.flipped($0.visibleFrame), by: windows) }, for: .hidden)
    }

    private func startPolling() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 2, repeating: 2, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in self?.check() }
        timer.resume()
        self.timer = timer
    }

    private func stopPolling() {
        timer?.cancel()
        timer = nil
    }

    /// Frames of ordinary, opaque windows. This needs no screen recording permission.
    private static func windowFrames() -> [CGRect] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[CFString: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowLayer] as? Int == 0, (info[kCGWindowAlpha] as? Double ?? 0) > 0.95,
                  let bounds = info[kCGWindowBounds] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }
    }

    /// AppKit measures from the bottom of the main screen, the window list from the top.
    private static func flipped(_ rect: CGRect) -> CGRect {
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
