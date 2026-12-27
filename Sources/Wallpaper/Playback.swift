import AppKit
import WallpaperCore

/// Advances a `FramePlayer` on schedule. Costs nothing while stopped.
final class Playback {
    private let player: FramePlayer
    private let onFrame: (IOSurface) -> Void
    private let onFailure: (Error) -> Void
    private var timer: DispatchSourceTimer?
    private var deadline = DispatchTime.now()
    private var retries = 0

    init(url: URL, onFrame: @escaping (IOSurface) -> Void, onFailure: @escaping (Error) -> Void = { _ in }) throws {
        player = try FramePlayer(file: FrameFile(url: url))
        self.onFrame = onFrame
        self.onFailure = onFailure
    }

    deinit { timer?.cancel() }

    var surface: IOSurface { player.surface }
    var isAnimated: Bool { player.isAnimated }

    var isRunning = false {
        didSet {
            guard isRunning != oldValue, isAnimated else { return }
            if isRunning { start() } else { stop() }
        }
    }

    private func start() {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.setEventHandler { [weak self] in self?.tick() }
        self.timer = timer
        deadline = .now()
        scheduleNextTick()
        timer.resume()
    }

    private func stop() {
        timer?.cancel()
        timer = nil
        player.releaseSpareSurface()
    }

    private func tick() {
        if player.isBusy, retries < 4 {
            retries += 1
            timer?.schedule(deadline: .now() + .milliseconds(5), leeway: .milliseconds(2))
            return
        }
        retries = 0
        do {
            try player.advance()
            onFrame(player.surface)
            scheduleNextTick()
        } catch {
            isRunning = false
            onFailure(error)
        }
    }

    private func scheduleNextTick() {
        deadline = max(deadline + player.currentDuration, .now())
        // The leeway lets macOS batch our wake-ups with others, which saves power.
        timer?.schedule(deadline: deadline, leeway: .milliseconds(8))
    }
}
