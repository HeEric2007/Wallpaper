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

    /// Whether macOS is drawing this window at the size and place we asked for. macOS opens windows
    /// with a short zoom, and has been seen leaving the wallpaper stuck at its 98% starting size.
    var isPlacedCorrectly: Bool {
        guard isVisible, let actual = actualFrame, let main = NSScreen.screens.first else { return true }
        let expected = CGRect(x: frame.minX, y: main.frame.height - frame.maxY, width: frame.width, height: frame.height)
        return abs(actual.minX - expected.minX) <= 1 && abs(actual.minY - expected.minY) <= 1
            && abs(actual.width - expected.width) <= 1 && abs(actual.height - expected.height) <= 1
    }

    private var actualFrame: CGRect? {
        let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(windowNumber)) as? [[CFString: Any]]
        guard let bounds = list?.first?[kCGWindowBounds] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: bounds)
    }

    func setGravity(_ gravity: CALayerContentsGravity) { surfaceLayer.contentsGravity = gravity }

    func show(_ surface: IOSurface) {
        CATransaction.begin()
        CATransaction.setDisableActions(true) // no implicit cross-fade
        surfaceLayer.contents = surface
        CATransaction.commit()
    }
}
