import AppKit
import WallpaperCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = WallpaperEngine()
    private(set) var library: WallpaperLibrary!
    private(set) var activeImports = 0
    private var menu: MenuController!
    private var openedAtLaunch: [URL] = []
    private var visibility: VisibilityMonitor!
    private var session: SessionMonitor!
    private var power: PowerMonitor!

    func applicationDidFinishLaunching(_ notification: Notification) {
        do { library = try WallpaperLibrary.standard() } catch {
            NSAlert(error: error).runModal()
            return NSApp.terminate(nil)
        }
        library.removeLeftovers()
        menu = MenuController(app: self)
        engine.setPaused(Settings.isPaused, for: .user)
        visibility = VisibilityMonitor(engine: engine)
        session = SessionMonitor { [engine] in engine.setPaused($0, for: .away) }
        power = PowerMonitor { [weak self] in self?.updatePowerPauses() }
        updatePowerPauses()

        if let id = Settings.currentID { select(id) }
        if !openedAtLaunch.isEmpty { addGIFs(openedAtLaunch) }
        if library.items().isEmpty && activeImports == 0 { pickGIFs() }
    }

    // MARK: Wallpapers

    func select(_ id: String?) {
        do {
            if let id { try engine.play(library.frames(for: id)) } else { engine.stop() }
            Settings.currentID = id
        } catch {
            NSLog("Couldn't play wallpaper: \(error)")
            engine.stop()
            Settings.currentID = nil
        }
    }

    func pickGIFs() { runHelper([ImportHelper.pickFlag]) }
    func addGIFs(_ urls: [URL]) { runHelper([ImportHelper.importFlag] + urls.map(\.path)) }

    private func runHelper(_ arguments: [String]) {
        activeImports += 1
        menu.showActivity(true)
        ImportHelper.launch(arguments) { [weak self] ids in
            guard let self else { return }
            activeImports -= 1
            menu.showActivity(activeImports > 0)
            if let id = ids.last { select(id) }
        }
    }

    func remove(_ item: WallpaperItem) {
        let alert = NSAlert()
        alert.messageText = "Remove “\(item.name)”?"
        alert.informativeText = "This removes it from Wallpaper. Your original GIF isn't touched."
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if Settings.currentID == item.id { select(nil) }
        library.remove(id: item.id)
    }

    // MARK: Settings

    func togglePause() {
        Settings.isPaused.toggle()
        engine.setPaused(Settings.isPaused, for: .user)
    }

    func togglePauseOnBattery() {
        Settings.pausesOnBattery.toggle()
        updatePowerPauses()
    }

    private func updatePowerPauses() {
        engine.setPaused(PowerMonitor.isLowPowerMode, for: .lowPowerMode)
        engine.setPaused(Settings.pausesOnBattery && PowerMonitor.isOnBattery, for: .battery)
    }

    func setScaling(_ scaling: Scaling) {
        Settings.scaling = scaling
        engine.updateScaling()
    }

    /// GIFs dropped on the app icon or opened with "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        if menu == nil { openedAtLaunch += urls } else { addGIFs(urls) } // may arrive before launch finishes
    }
}
