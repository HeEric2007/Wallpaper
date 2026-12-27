import AppKit
import ServiceManagement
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
        let items = app.library.items()

        if let status = statusText {
            menu.addItem(ActionItem(status, enabled: false))
            menu.addItem(.separator())
        }
        menu.addItem(ActionItem("Add GIF…", key: "o") { [app] in app.pickGIFs() })
        menu.addItem(.separator())

        for item in items {
            let entry = ActionItem(item.name) { [app] in app.select(item.id) }
            entry.state = item.id == Settings.currentID ? .on : .off
            entry.image = thumbnail(item.id)
            menu.addItem(entry)
        }
        if let current = items.first(where: { $0.id == Settings.currentID }) {
            menu.addItem(.separator())
            menu.addItem(ActionItem(Settings.isPaused ? "Resume" : "Pause", key: "p") { [app] in app.togglePause() })
            menu.addItem(ActionItem("Turn Off") { [app] in app.select(nil) })
            menu.addItem(ActionItem("Remove “\(current.name)”…") { [app] in app.remove(current) })
        }
        if !items.isEmpty { menu.addItem(.separator()) }

        let scaling = NSMenuItem(title: "Scaling", action: nil, keyEquivalent: "")
        scaling.submenu = NSMenu()
        for mode in Scaling.allCases {
            let entry = ActionItem(mode.title) { [app] in app.setScaling(mode) }
            entry.state = mode == Settings.scaling ? .on : .off
            scaling.submenu?.addItem(entry)
        }
        menu.addItem(scaling)
        let battery = ActionItem("Pause on Battery") { [app] in app.togglePauseOnBattery() }
        battery.state = Settings.pausesOnBattery ? .on : .off
        menu.addItem(battery)
        let login = ActionItem("Open at Login") { [weak self] in self?.toggleOpenAtLogin() }
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(ActionItem("Quit Wallpaper", key: "q") { NSApp.terminate(nil) })
    }

    func menuDidClose(_ menu: NSMenu) {
        DispatchQueue.main.async { menu.removeAllItems() } // after the chosen action has run
    }

    private var statusText: String? {
        if app.activeImports > 0 { return "Adding GIF…" }
        guard Settings.currentID != nil else { return nil }
        return app.engine.pauseReasons.statusText
    }

    private func thumbnail(_ id: String) -> NSImage? {
        guard let image = NSImage(contentsOf: app.library.thumbnail(for: id)), image.size.height > 0 else { return nil }
        let scale = 24 / max(image.size.width, image.size.height)
        image.size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        return image
    }

    private func toggleOpenAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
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
