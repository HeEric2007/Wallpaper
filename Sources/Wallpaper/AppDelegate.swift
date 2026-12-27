import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = WallpaperEngine()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let path = CommandLine.arguments.dropFirst().first {
            try? engine.play(URL(fileURLWithPath: path))
        }
    }
}
