import AppKit
import WallpaperCore

/// Converting a GIF needs far more memory than playing it, so when the menu bar app is asked to
/// add one, it does so in a short-lived copy of itself. When that exits, macOS gets the memory back.
enum ImportHelper {
    static let flag = "--import-gifs"

    /// The most pixels any connected display can show.
    static var screenPixelSize: CGSize {
        let sizes = NSScreen.screens.map { $0.convertRectToBacking($0.frame).size }
        return CGSize(width: sizes.map(\.width).max() ?? 2560, height: sizes.map(\.height).max() ?? 1600)
    }

    /// Runs the helper and calls back on the main thread with the ids it imported.
    static func launch(_ gifs: [URL], completion: @escaping ([String]) -> Void) {
        let process = Process()
        let output = Pipe()
        process.executableURL = Bundle.main.executableURL
        process.arguments = [flag] + gifs.map(\.path)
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

    /// The helper's own entry point.
    static func run(_ paths: [String]) {
        NSApplication.shared.setActivationPolicy(.accessory)
        var failures: [String] = []
        for gif in paths.map({ URL(fileURLWithPath: $0) }) {
            do {
                print(try WallpaperLibrary.standard().add(gif: gif, maxPixelSize: screenPixelSize).id)
            } catch {
                failures.append("\(gif.lastPathComponent): \(error.localizedDescription)")
            }
        }
        fflush(stdout)
        guard !failures.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = failures.count == 1 ? "A GIF couldn’t be added" : "Some GIFs couldn’t be added"
        alert.informativeText = failures.joined(separator: "\n")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
