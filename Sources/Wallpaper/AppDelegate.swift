import AppKit
import WallpaperCore

/// The menu bar app. It plays the wallpaper and stays running; everything else is on demand.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = WallpaperEngine()
    private(set) var library: WallpaperLibrary!
    private(set) var activeImports = 0
    private let window = WindowLauncher()
    private var playingID: String?
    private var openedAtLaunch: [URL] = []
    private var menu: MenuController!
    private var visibility: VisibilityMonitor!
    private var session: SessionMonitor!
    private var power: PowerMonitor!

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !Installer.isRunningUninstalled else { return offerToInstall() }
        do { library = try WallpaperLibrary.standard() } catch {
            NSAlert(error: error).runModal()
            return NSApp.terminate(nil)
        }
        guard becomeOnlyInstance() else {
            AppMessage.openWindow.post()
            return NSApp.terminate(nil)
        }
        library.removeLeftovers()
        menu = MenuController(app: self)
        visibility = VisibilityMonitor(engine: engine)
        session = SessionMonitor { [engine] in engine.setPaused($0, for: .away) }
        power = PowerMonitor { [weak self] in self?.applySettings() }
        AppMessage.changed.observe { [weak self] in self?.applySettings() }
        AppMessage.quit.observe { NSApp.terminate(nil) }
        AppMessage.openWindow.observe { [weak self] in self?.openWindow() }
        applySettings()
        if Settings.hasFinishedSetup { // the first time, setup handles the installer
            DispatchQueue.global(qos: .utility).async { try? Installer.eject() }
        }

        if !openedAtLaunch.isEmpty {
            addGIFs(openedAtLaunch)
        } else if !launchedAtLogin {
            openWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openWindow()
        return false
    }

    /// GIFs dropped on the app icon or opened with "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        if menu == nil { openedAtLaunch += urls } else { addGIFs(urls) } // may arrive before launch finishes
    }

    /// Opened from the installer window: install, then open the installed copy, so nobody has to go find it.
    private func offerToInstall() {
        let alert = NSAlert()
        alert.messageText = "Install Wallpaper?"
        alert.informativeText = "It goes in your Applications folder, then opens by itself."
        alert.addButton(withTitle: "Install")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return NSApp.terminate(nil) }
        do {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true // or macOS would just bring this copy forward
            NSWorkspace.shared.openApplication(at: try Installer.install(), configuration: configuration) { _, error in
                DispatchQueue.main.async {
                    if let error { self.explainInstallProblem(error, "Wallpaper Was Installed but Didn’t Open", "Open it from your Applications folder.") }
                    NSApp.terminate(nil)
                }
            }
        } catch {
            explainInstallProblem(error, "Wallpaper Couldn’t Be Installed", "Drag it onto the Applications folder instead, then open it from there.")
            NSApp.terminate(nil)
        }
    }

    private func explainInstallProblem(_ error: Error, _ title: String, _ advice: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = "\(error.localizedDescription)\n\n\(advice)"
        alert.runModal()
    }

    /// Holds a lock for as long as the app runs, so two copies never play at once.
    private func becomeOnlyInstance() -> Bool {
        let file = open(library.directory.appendingPathComponent(".lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        return file < 0 || flock(file, LOCK_EX | LOCK_NB) == 0
    }

    private var launchedAtLogin: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    // MARK: Actions

    func openWindow() { window.open() }

    func select(_ id: String?) {
        Settings.currentID = id
        Settings.isPaused = false
        settingsChanged()
    }

    func togglePause() {
        Settings.isPaused.toggle()
        settingsChanged()
    }

    func addGIFs(_ urls: [URL]) {
        activeImports += 1
        menu.showActivity(true)
        ImportHelper.launch(urls) { [weak self] ids in
            guard let self else { return }
            activeImports -= 1
            menu.showActivity(activeImports > 0)
            if let id = ids.last { select(id) }
        }
    }

    func quit() {
        AppMessage.quit.post()
        NSApp.terminate(nil)
    }

    // MARK: Settings

    private func settingsChanged() {
        applySettings()
        AppMessage.changed.post()
    }

    /// Makes the desktop match the saved settings, whichever process changed them.
    private func applySettings() {
        engine.setPaused(Settings.isPaused, for: .user)
        engine.setPaused(PowerMonitor.isLowPowerMode, for: .lowPowerMode)
        engine.setPaused(Settings.pausesOnBattery && PowerMonitor.isOnBattery, for: .battery)
        engine.updateScaling()

        guard Settings.currentID != playingID else { return }
        playingID = Settings.currentID
        do {
            if let id = playingID { try engine.play(library.frames(for: id)) } else { engine.stop() }
        } catch {
            NSLog("Couldn't play wallpaper: \(error)")
            engine.stop()
            playingID = nil
            Settings.currentID = nil
            AppMessage.changed.post()
        }
    }
}
