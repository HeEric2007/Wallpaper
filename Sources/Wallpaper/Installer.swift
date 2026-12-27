import AppKit

/// The disk image Wallpaper is installed from. Once the app is in Applications it's only clutter.
enum Installer {
    /// Must match the volume name in scripts/make-dmg.sh.
    private static let volumeName = "Install Wallpaper"

    private static let applications = URL(fileURLWithPath: "/Applications", isDirectory: true)

    /// Opened from the installer window, or from wherever it was downloaded to.
    /// macOS runs downloaded apps from a hidden "AppTranslocation" folder until they're moved.
    static var isRunningUninstalled: Bool {
        let path = Bundle.main.bundlePath
        return path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/")
    }

    /// Copies this app to Applications and returns the copy. An older version goes to the Trash.
    static func install() throws -> URL {
        let files = FileManager.default
        let destination = applications.appendingPathComponent("Wallpaper.app")
        let replacesOlder = files.fileExists(atPath: destination.path)
        if replacesOlder {
            guard Bundle(url: destination)?.bundleIdentifier == Bundle.main.bundleIdentifier else {
                throw CocoaError(.fileWriteFileExists) // someone else's app with the same name
            }
            quitOtherCopies()
        }
        // Copy completely before touching what's installed.
        let staging = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: applications, create: true)
        defer { try? files.removeItem(at: staging) }
        let copy = staging.appendingPathComponent("Wallpaper.app")
        try files.copyItem(at: Bundle.main.bundleURL, to: copy)
        clearDownloadFlag(copy)
        if replacesOlder { try files.trashItem(at: destination, resultingItemURL: nil) }
        try files.moveItem(at: copy, to: destination)
        return destination
    }

    private static func quitOtherCopies() {
        AppMessage.quit.post()
        let me = ProcessInfo.processInfo.processIdentifier
        for _ in 0..<30 {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            if others.allSatisfy({ $0.processIdentifier == me }) { return }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }
    }

    /// The person already allowed this app to open, or it wouldn't be running.
    /// Without this, macOS would block the identical copy and ask them again.
    private static func clearDownloadFlag(_ app: URL) {
        let contents = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)
        for case let file as URL in contents ?? .init() { removexattr(file.path, "com.apple.quarantine", XATTR_NOFOLLOW) }
        removexattr(app.path, "com.apple.quarantine", XATTR_NOFOLLOW)
    }

    /// More than one can be open: macOS adds a number to the name of the second.
    private static var volumes: [URL] {
        (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil) ?? []).filter {
            $0.path.range(of: "^/Volumes/\(volumeName)( \\d+)?$", options: .regularExpression) != nil
        }
    }

    static var isOpen: Bool { !volumes.isEmpty }

    /// Call in the background: it waits if the copy that was running from the installer is still quitting.
    static func eject() throws {
        for volume in volumes {
            for attempt in 1...5 {
                do {
                    try NSWorkspace.shared.unmountAndEjectDevice(at: volume)
                    break
                } catch {
                    if attempt == 5 { throw error }
                    Thread.sleep(forTimeInterval: 1)
                }
            }
        }
    }

    /// Ejects the installer, then moves the file it was opened from to the Trash.
    static func ejectAndTrash() throws {
        let files = try diskImages(for: volumes) // unknown once it's ejected
        try eject()
        for file in files where FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.trashItem(at: file, resultingItemURL: nil)
        }
    }

    private static func diskImages(for volumes: [URL]) throws -> [URL] {
        let hdiutil = Process(), output = Pipe()
        hdiutil.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        hdiutil.arguments = ["info", "-plist"]
        hdiutil.standardOutput = output
        try hdiutil.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        let paths = Set(volumes.map(\.path))
        return (info?["images"] as? [[String: Any]] ?? []).compactMap { image in
            let entities = image["system-entities"] as? [[String: Any]] ?? []
            guard entities.contains(where: { paths.contains($0["mount-point"] as? String ?? "") }),
                  let path = image["image-path"] as? String, path.hasSuffix(".dmg") else { return nil }
            return URL(fileURLWithPath: path)
        }
    }
}
