import SwiftUI

/// Plays a wallpaper inside the window, using the same player as the desktop.
struct AnimatedPreview: NSViewRepresentable {
    let url: URL
    var scaling: Scaling = .fill
    var isPlaying = true

    func makeNSView(context: Context) -> PreviewView { PreviewView() }

    func updateNSView(_ view: PreviewView, context: Context) {
        view.surfaceLayer.contentsGravity = scaling.gravity
        view.load(url)
        view.playback?.isRunning = isPlaying
    }

    static func dismantleNSView(_ view: PreviewView, coordinator: ()) { view.playback?.isRunning = false }
}

final class PreviewView: NSView {
    let surfaceLayer = CALayer()
    private(set) var playback: Playback?
    private var url: URL?

    init() {
        super.init(frame: .zero)
        surfaceLayer.masksToBounds = true
        surfaceLayer.backgroundColor = .black
        layer = surfaceLayer
        wantsLayer = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil } // clicks belong to the card behind it

    func load(_ url: URL) {
        guard url != self.url else { return }
        self.url = url
        playback?.isRunning = false
        playback = try? Playback(url: url) { [weak self] in self?.show($0) }
        if let surface = playback?.surface { show(surface) }
    }

    private func show(_ surface: IOSurface) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surfaceLayer.contents = surface
        CATransaction.commit()
    }
}
