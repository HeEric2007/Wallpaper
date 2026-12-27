import AppKit

/// A click-through window that sits above the system wallpaper and below the desktop icons.
final class DesktopWindow: NSWindow {
    private let surfaceLayer = CALayer()

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        hasShadow = false
        animationBehavior = .none
        backgroundColor = .black

        surfaceLayer.isOpaque = true
        surfaceLayer.backgroundColor = .black
        surfaceLayer.contentsGravity = .resizeAspectFill
        surfaceLayer.masksToBounds = true
        let view = NSView()
        view.layer = surfaceLayer // layer-hosting: AppKit allocates no backing store
        view.wantsLayer = true
        contentView = view
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func setGravity(_ gravity: CALayerContentsGravity) { surfaceLayer.contentsGravity = gravity }

    func show(_ surface: IOSurface) {
        CATransaction.begin()
        CATransaction.setDisableActions(true) // no implicit cross-fade
        surfaceLayer.contents = surface
        CATransaction.commit()
    }
}
