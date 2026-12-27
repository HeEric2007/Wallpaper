import AppKit

/// The disk image Wallpaper is installed from. Once the app is in Applications it's only clutter.
enum Installer {
    /// Must match the volume name in scripts/make-dmg.sh.
    private static let volumeName = "Install Wallpaper"

    /// More than one can be open: macOS adds a number to the name of the second.
    private static var volumes: [URL] {
        (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil) ?? []).filter {
            $0.path.range(of: "^/Volumes/\(volumeName)( \\d+)?$", options: .regularExpression) != nil
        }
    }

    static var isOpen: Bool { !volumes.isEmpty }

    static func eject() throws {
        for volume in volumes { try NSWorkspace.shared.unmountAndEjectDevice(at: volume) }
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
