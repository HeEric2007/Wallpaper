import Foundation

/// A Finder alias on the desktop that opens the app.
enum DesktopShortcut {
    private static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")

    /// Never replaces anything: if the name is taken by something else, it uses the next one.
    static func add() throws {
        let app = Bundle.main.bundleURL
        for name in ["Wallpaper", "Wallpaper App", "Wallpaper App 2", "Wallpaper App 3"] {
            let file = folder.appendingPathComponent(name)
            if (try? file.checkResourceIsReachable()) != true {
                let alias = try app.bookmarkData(options: .suitableForBookmarkFile)
                return try URL.writeBookmarkData(alias, to: file)
            }
            let target = try? URL(resolvingAliasFileAt: file, options: [.withoutUI, .withoutMounting])
            if target?.standardizedFileURL.path == app.standardizedFileURL.path { return }
        }
        throw CocoaError(.fileWriteFileExists)
    }
}
