import AppKit
import WallpaperCore

/// Plays one wallpaper on every display. Each frame is decoded once and shared by all of them.
final class WallpaperEngine {
    private(set) var windows: [DesktopWindow] = []
    private var player: FramePlayer?
    private var timer: DispatchSourceTimer?
    private var deadline = DispatchTime.now()
    private var retries = 0

    init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.rebuildWindows() }
    }

    func play(_ url: URL) throws {
        let next = try FramePlayer(file: FrameFile(url: url))
        stopTimer()
        player = next
        if windows.isEmpty { rebuildWindows() } else { showCurrentFrame() }
        updateTimer()
    }

    func stop() {
        stopTimer()
        player = nil
        rebuildWindows()
    }

    private func rebuildWindows() {
        windows.forEach { $0.close() }
        windows = player == nil ? [] : NSScreen.screens.map(DesktopWindow.init)
        showCurrentFrame()
        windows.forEach { $0.orderFrontRegardless() }
    }

    private func showCurrentFrame() {
        guard let player else { return }
        windows.forEach { $0.show(player.surface) }
    }

    // MARK: Timing

    private func updateTimer() {
        guard let player, player.isAnimated else { return stopTimer() }
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.setEventHandler { [weak self] in self?.tick() }
        self.timer = timer
        deadline = .now()
        scheduleNextTick()
        timer.resume()
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    private func tick() {
        guard let player else { return stopTimer() }
        if player.isBusy, retries < 4 {
            retries += 1
            timer?.schedule(deadline: .now() + .milliseconds(5), leeway: .milliseconds(2))
            return
        }
        retries = 0
        do {
            try player.advance()
            showCurrentFrame()
            scheduleNextTick()
        } catch {
            NSLog("Wallpaper playback stopped: \(error)")
            stop()
        }
    }

    private func scheduleNextTick() {
        guard let player else { return }
        deadline = max(deadline + player.currentDuration, .now())
        // The leeway lets macOS batch our wake-ups with others, which saves power.
        timer?.schedule(deadline: deadline, leeway: .milliseconds(8))
    }
}
