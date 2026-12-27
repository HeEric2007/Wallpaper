import AppKit
import UniformTypeIdentifiers
import WallpaperCore

/// Picking and converting GIFs needs far more memory than playing them, so both happen in a
/// short-lived copy of the app. When it exits, macOS gets all of that memory back.
enum ImportHelper {
    static let pickFlag = "--pick-gifs"
    static let importFlag = "--import-gifs"

    // MARK: In the main app

    /// Runs the helper and calls back on the main thread with the ids it imported.
    static func launch(_ arguments: [String], completion: @escaping ([String]) -> Void) {
        let process = Process()
        let output = Pipe()
        process.executableURL = Bundle.main.executableURL
        process.arguments = arguments
        process.standardOutput = output
        process.terminationHandler = { _ in
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let ids = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
            DispatchQueue.main.async { completion(ids) }
        }
        do { try process.run() } catch {
            NSLog("Couldn't start the import helper: \(error)")
            completion([])
        }
    }

    // MARK: In the helper

    /// Handles helper launches. Returns false for a normal launch.
    static func runIfRequested() -> Bool {
        let arguments = CommandLine.arguments
        guard arguments.count > 1, [pickFlag, importFlag].contains(arguments[1]) else { return false }
        NSApplication.shared.setActivationPolicy(.accessory)
        let gifs = arguments[1] == pickFlag ? pick() : arguments.dropFirst(2).map { URL(fileURLWithPath: $0) }
        importAll(gifs)
        return true
    }

    private static func pick() -> [URL] {
        let panel = NSOpenPanel()
        panel.message = "Choose GIFs to use as wallpaper"
        panel.prompt = "Add"
        panel.allowedContentTypes = [.gif]
        panel.allowsMultipleSelection = true
        panel.level = .modalPanel
        NSApp.activate(ignoringOtherApps: true)
        return panel.runModal() == .OK ? panel.urls : []
    }

    private static func importAll(_ gifs: [URL]) {
        let pixels = NSScreen.screens.map { $0.convertRectToBacking($0.frame).size }
        let limit = CGSize(width: pixels.map(\.width).max() ?? 2560, height: pixels.map(\.height).max() ?? 1600)
        var failures: [String] = []
        for gif in gifs {
            do {
                print(try WallpaperLibrary.standard().add(gif: gif, maxPixelSize: limit).id)
            } catch {
                failures.append("\(gif.lastPathComponent): \(error.localizedDescription)")
            }
        }
        fflush(stdout)
        guard !failures.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = failures.count == 1 ? "A GIF couldn't be added" : "Some GIFs couldn't be added"
        alert.informativeText = failures.joined(separator: "\n")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
