import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct WallpaperItem: Codable, Equatable, Identifiable {
    public let id: String
    public internal(set) var name: String
    let added: Date
}

/// The user's imported GIFs. Each one is three files sharing an id: `.wall` (frames),
/// `.png` (menu thumbnail) and `.json` (details, written last so half-finished imports
/// never show up).
public struct WallpaperLibrary {
    public let directory: URL

    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public static func standard() throws -> WallpaperLibrary {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return try WallpaperLibrary(directory: support.appendingPathComponent("Wallpaper", isDirectory: true))
    }

    /// Everything in the library, oldest first.
    public func items() -> [WallpaperItem] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(WallpaperItem.self, from: Data(contentsOf: $0)) }
            .filter { FileManager.default.fileExists(atPath: frames(for: $0.id).path) }
            .sorted { $0.added < $1.added }
    }

    public func frames(for id: String) -> URL { file(id, "wall") }
    public func thumbnail(for id: String) -> URL { file(id, "png") }

    public func add(gif: URL, maxPixelSize: CGSize) throws -> WallpaperItem {
        let item = WallpaperItem(id: UUID().uuidString, name: gif.deletingPathExtension().lastPathComponent, added: Date())
        do {
            // Recreates the folder if someone deleted it while the app was running.
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try GIFImporter.convert(gif: gif, to: frames(for: item.id), maxPixelSize: maxPixelSize)
            writeThumbnail(of: gif, to: thumbnail(for: item.id))
            try JSONEncoder().encode(item).write(to: file(item.id, "json"), options: .atomic)
        } catch {
            remove(id: item.id)
            throw error
        }
        return item
    }

    public func rename(id: String, to name: String) throws {
        guard var item = items().first(where: { $0.id == id }) else { return }
        item.name = name
        try JSONEncoder().encode(item).write(to: file(id, "json"), options: .atomic)
    }

    public func remove(id: String) {
        for ext in ["json", "png", "wall"] { try? FileManager.default.removeItem(at: file(id, ext)) }
    }

    /// Deletes files from imports that were cut off, such as by a power loss. Recent files are
    /// kept in case an import is still running.
    public func removeLeftovers(olderThan age: TimeInterval = 3600) {
        let known = Set(items().map(\.id))
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files {
            let id = String(file.lastPathComponent.prefix { $0 != "." })
            guard UUID(uuidString: id) != nil, !known.contains(id),
                  let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  modified.timeIntervalSinceNow < -age else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func file(_ id: String, _ ext: String) -> URL {
        directory.appendingPathComponent(id).appendingPathExtension(ext)
    }

    private func writeThumbnail(of gif: URL, to url: URL) {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 64] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(gif as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }
}
