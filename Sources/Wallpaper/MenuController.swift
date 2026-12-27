import AppKit
import WallpaperCore

/// The menu bar icon. The menu is built when it opens and thrown away when it closes.
final class MenuController: NSObject, NSMenuDelegate {
    private unowned let app: AppDelegate
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    init(app: AppDelegate) {
        self.app = app
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "photo.on.rectangle.angled", accessibilityDescription: "Wallpaper")
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        // Lets people drop GIFs straight onto the menu bar icon.
        statusItem.button?.window?.registerForDraggedTypes([.fileURL])
        statusItem.button?.window?.delegate = self
    }

    func showActivity(_ busy: Bool) { statusItem.button?.appearsDisabled = busy }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let current = Settings.currentID
        if let status = statusText {
            menu.addItem(ActionItem(status, enabled: false))
            menu.addItem(.separator())
        }
        menu.addItem(ActionItem("Open Wallpaper…") { [app] in app.openWindow() })
        menu.addItem(.separator())

        let choose = NSMenuItem(title: "Choose Wallpaper", action: nil, keyEquivalent: "")
        choose.submenu = NSMenu()
        choose.submenu?.autoenablesItems = false
        let none = ActionItem("None") { [app] in app.select(nil) }
        none.state = current == nil ? .on : .off
        choose.submenu?.addItem(none)
        for item in app.library.items().reversed() {
            let entry = ActionItem(item.name) { [app] in app.select(item.id) }
            entry.state = item.id == current ? .on : .off
            entry.image = thumbnail(item.id)
            choose.submenu?.addItem(entry)
        }
        menu.addItem(choose)
        menu.addItem(ActionItem(Settings.isPaused ? "Resume" : "Pause", enabled: current != nil) { [app] in app.togglePause() })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Quit Wallpaper", key: "q") { [app] in app.quit() })
    }

    func menuDidClose(_ menu: NSMenu) {
        DispatchQueue.main.async { menu.removeAllItems() } // after the chosen action has run
    }

    private var statusText: String? {
        if app.activeImports > 0 { return "Adding GIF…" }
        return Settings.currentID == nil ? nil : app.engine.pauseReasons.statusText
    }

    private func thumbnail(_ id: String) -> NSImage? {
        guard let image = NSImage(contentsOf: app.library.thumbnail(for: id)), image.size.height > 0 else { return nil }
        let scale = 24 / max(image.size.width, image.size.height)
        image.size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        return image
    }
}

extension MenuController: NSWindowDelegate, NSDraggingDestination {
    private func gifs(in info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingContentsConformToTypes: ["com.compuserve.gif"]]
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    }

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { gifs(in: sender).isEmpty ? [] : .copy }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = gifs(in: sender)
        guard !urls.isEmpty else { return false }
        app.addGIFs(urls)
        return true
    }
}

/// A menu item that runs a closure.
private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", enabled: Bool = true, handler: @escaping () -> Void = {}) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
        isEnabled = enabled
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func run() { handler() }
}
