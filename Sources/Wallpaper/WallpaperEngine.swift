import AppKit
import WallpaperCore

/// Plays one wallpaper on every display. Each frame is decoded once and shared by all of them.
final class WallpaperEngine {
    private(set) var windows: [DesktopWindow] = []
    private(set) var pauseReasons: PauseReasons = []
    var isAnimated: Bool { playback?.isAnimated ?? false }
    /// Called when a wallpaper starts, stops, pauses or resumes, or displays change.
    var onStateChange: () -> Void = {}

    private var playback: Playback?
    private var misplacedChecks = 0
    private var repairs = 0

    init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.rebuildWindows() }
    }

    func play(_ url: URL) throws {
        let next = try Playback(url: url, onFrame: { [weak self] surface in
            self?.windows.forEach { $0.show(surface) }
        }, onFailure: { [weak self] error in
            NSLog("Wallpaper playback stopped: \(error)")
            self?.stop()
        })
        playback?.isRunning = false
        playback = next
        if windows.isEmpty { rebuildWindows() } else { windows.forEach { $0.show(next.surface) } }
        next.isRunning = pauseReasons.isEmpty
        onStateChange()
    }

    func stop() {
        playback?.isRunning = false
        playback = nil
        rebuildWindows()
    }

    func setPaused(_ paused: Bool, for reason: PauseReasons) {
        guard paused != pauseReasons.contains(reason) else { return }
        if paused { pauseReasons.insert(reason) } else { pauseReasons.remove(reason) }
        playback?.isRunning = pauseReasons.isEmpty
        onStateChange()
    }

    func updateScaling() { windows.forEach { $0.setGravity(Settings.scaling.gravity) } }

    /// Replaces the windows if they're the wrong size twice in a row, which rules out catching a
    /// normal animation, such as switching Spaces, partway through. Gives up after a few tries.
    func repairPlacementIfNeeded() {
        guard windows.contains(where: { !$0.isPlacedCorrectly }) else {
            (misplacedChecks, repairs) = (0, 0)
            return
        }
        guard repairs < 3 else { return }
        misplacedChecks += 1
        if misplacedChecks == 1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.repairPlacementIfNeeded() }
        } else {
            misplacedChecks = 0
            repairs += 1
            rebuildWindows()
        }
    }

    private func rebuildWindows() {
        windows.forEach { $0.close() }
        windows = playback == nil ? [] : NSScreen.screens.map(DesktopWindow.init)
        updateScaling()
        if let playback { windows.forEach { $0.show(playback.surface) } }
        windows.forEach { $0.orderFrontRegardless() }
        onStateChange()
        if !windows.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.repairPlacementIfNeeded() }
        }
    }
}
