import CoreGraphics
import Foundation
import Testing
@testable import WallpaperCore

@Suite struct WallpaperLibraryTests {
    @Test func addsListsAndRemoves() throws {
        let library = try WallpaperLibrary(directory: temporaryURL("library"))
        let gif = try makeGIF(colors: [srgb(1, 0, 0), srgb(0, 0, 1)], delay: 0.1)
        defer { for url in [library.directory, gif] { try? FileManager.default.removeItem(at: url) } }
        let size = CGSize(width: 500, height: 500)

        let first = try library.add(gif: gif, maxPixelSize: size)
        let second = try library.add(gif: gif, maxPixelSize: size)
        #expect(library.items().map(\.id) == [first.id, second.id])
        #expect(first.name == gif.deletingPathExtension().lastPathComponent)
        #expect(FileManager.default.fileExists(atPath: library.thumbnail(for: first.id).path))
        #expect(try FrameFile(url: library.frames(for: first.id)).frameCount == 2)

        try library.rename(id: first.id, to: "Ocean")
        #expect(library.items().map(\.name) == ["Ocean", second.name])

        library.remove(id: first.id)
        #expect(library.items().map(\.id) == [second.id])
        #expect(FileManager.default.fileExists(atPath: gif.path)) // the original is never touched
    }

    @Test func cleansUpOnlyItsOwnInterruptedImports() throws {
        let library = try WallpaperLibrary(directory: temporaryURL("library"))
        let gif = try makeGIF(colors: [srgb(1, 0, 0)], delay: 0.1)
        defer { for url in [library.directory, gif] { try? FileManager.default.removeItem(at: url) } }
        let kept = try library.add(gif: gif, maxPixelSize: CGSize(width: 500, height: 500))
        let orphan = library.directory.appendingPathComponent("\(UUID().uuidString).wall.partial")
        let unrelated = library.directory.appendingPathComponent("notes.txt")
        for url in [orphan, unrelated] { try Data([1]).write(to: url) }

        library.removeLeftovers()
        #expect(FileManager.default.fileExists(atPath: orphan.path)) // may still be importing
        library.removeLeftovers(olderThan: -1)
        #expect(!FileManager.default.fileExists(atPath: orphan.path))
        #expect(FileManager.default.fileExists(atPath: unrelated.path))
        #expect(library.items() == [kept])
    }

    @Test func failedImportsLeaveNothingBehind() throws {
        let library = try WallpaperLibrary(directory: temporaryURL("library"))
        let bad = temporaryURL("gif")
        defer { for url in [library.directory, bad] { try? FileManager.default.removeItem(at: url) } }
        try Data("nope".utf8).write(to: bad)
        #expect(throws: GIFImportError.self) { try library.add(gif: bad, maxPixelSize: CGSize(width: 9, height: 9)) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: library.directory.path).isEmpty)
    }
}
