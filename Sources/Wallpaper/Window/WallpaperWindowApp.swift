import SwiftUI

/// The app's window. It runs in its own process, so closing it gives back all the memory it used
/// and the wallpaper keeps playing from the menu bar app.
struct WallpaperWindowApp: App {
    @NSApplicationDelegateAdaptor private var delegate: WindowAppDelegate
    @StateObject private var model = LibraryModel()

    var body: some Scene {
        Window("Wallpapers", id: "wallpapers") {
            GalleryView(model: model).onAppear { delegate.model = model }
        }
        .defaultSize(width: 760, height: 620)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add GIFs…") { model.isChoosingFiles = true }
                    .keyboardShortcut("o")
            }
            CommandGroup(replacing: .help) {
                Link("Wallpaper Help", destination: URL(string: "https://github.com/HeEric2007/Wallpaper#use")!)
            }
            CommandMenu("Wallpaper") {
                Button(model.isPaused ? "Resume" : "Pause") { model.togglePause() }
                    .keyboardShortcut("p")
                    .disabled(model.current == nil)
                Button("Turn Off") { model.select(nil) }
                    .disabled(model.current == nil)
                Divider()
                Picker("Scaling", selection: $model.scaling) {
                    ForEach(Scaling.allCases, id: \.self) { Text($0.title) }
                }
                Divider()
                Button("Rename…") { model.renaming = model.current }
                    .disabled(model.current == nil)
                Button("Remove…") { model.removing = model.current }
                    .disabled(model.current == nil)
            }
        }

        SwiftUI.Settings { SettingsView(model: model) }
    }
}

@MainActor
final class WindowAppDelegate: NSObject, NSApplicationDelegate {
    weak var model: LibraryModel?
    private var isQuittingEverything = true

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular) // the menu bar app has no Dock icon, but a window should
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        // Otherwise macOS refuses to quit while a sheet, such as the setup screen, is open.
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Self.letSheetsClose() }
        }
        AppMessage.quit.observe { [weak self] in
            self?.isQuittingEverything = false
            Self.letSheetsClose()
            NSApp.terminate(nil)
        }
    }

    private static func letSheetsClose() {
        for window in NSApp.windows { window.attachedSheet?.preventsApplicationTerminationWhenModal = false }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        isQuittingEverything = false // closing the window leaves the wallpaper playing
        return true
    }

    /// Lets imports finish in the background before the process goes away.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, !model.importing.isEmpty else { return .terminateNow }
        model.onImportsFinished = { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        if isQuittingEverything { AppMessage.quit.post() }
    }
}
