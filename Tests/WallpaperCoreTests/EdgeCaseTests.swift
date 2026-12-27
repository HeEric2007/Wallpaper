import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import WallpaperCore

/// Odd GIFs and damaged libraries that real people will run into.
@Suite struct EdgeCaseTests {
    let screen = CGSize(width: 2560, height: 1600)

    func convert(_ gif: URL, limit: CGSize? = nil) throws -> FrameFile {
        let output = temporaryURL("wall")
        defer { try? FileManager.default.removeItem(at: output) } // stays readable while mapped
        try GIFImporter.convert(gif: gif, to: output, maxPixelSize: limit ?? screen)
        return try FrameFile(url: output)
    }

    @Test(arguments: [(1, 1), (3, 700), (1200, 5), (17, 33)])
    func acceptsUnusualShapes(width: Int, height: Int) throws {
        let gif = try makeGIF(colors: [srgb(1, 0, 0), srgb(0, 0, 1)], delay: 0.1, width: width, height: height)
        defer { try? FileManager.default.removeItem(at: gif) }
        let file = try convert(gif)
        #expect(file.width == width && file.height == height && file.frameCount == 2)
        let player = try FramePlayer(file: file)
        for _ in 0..<5 { try player.advance() }
        #expect(player.stillImage(minSide: 320) != nil)
    }

    @Test func singleFrameIsAStillWallpaper() throws {
        let gif = try makeGIF(colors: [srgb(0, 1, 0)], delay: 0)
        defer { try? FileManager.default.removeItem(at: gif) }
        #expect(try convert(gif).frameCount == 1)
    }

    @Test func zeroDelayPlaysAtBrowserSpeed() throws {
        let gif = try makeGIF(colors: [srgb(1, 0, 0), srgb(0, 1, 0)], delay: 0)
        defer { try? FileManager.default.removeItem(at: gif) }
        #expect(abs(try convert(gif).duration(of: 0) - 0.1) < 0.001)
    }

    @Test func shrinksHugeGIFsToTheScreen() throws {
        let gif = try makeGIF(colors: [srgb(1, 0, 0), srgb(0, 1, 0)], delay: 0.1, width: 4000, height: 2500, busy: true)
        defer { try? FileManager.default.removeItem(at: gif) }
        let file = try convert(gif, limit: CGSize(width: 1000, height: 600))
        #expect(file.width == 1000 && file.height == 625)
    }

    @Test func transparentAreasBecomeBlack() throws {
        let gif = try makeGIF(colors: [CGColor(gray: 0, alpha: 0), srgb(1, 1, 1)], delay: 0.1)
        defer { try? FileManager.default.removeItem(at: gif) }
        #expect(try decodeAll(convert(gif))[0].allSatisfy { $0 == 0xFF00_0000 })
    }

    /// Downloads get cut off. Whatever happens must be an error or a playable file, never a crash.
    @Test func survivesTruncatedAndDamagedGIFs() throws {
        let gif = try makeGIF(colors: (0..<6).map { srgb(CGFloat($0) / 6, 0.5, 0) }, delay: 0.1)
        let damaged = temporaryURL("gif")
        defer { for url in [gif, damaged] { try? FileManager.default.removeItem(at: url) } }
        let whole = try Data(contentsOf: gif)
        for length in stride(from: 0, to: whole.count, by: max(1, whole.count / 40)) {
            try whole.prefix(length).write(to: damaged)
            if let file = try? convert(damaged) { #expect(file.frameCount >= 1) }
        }
        for _ in 0..<40 {
            var bytes = whole
            for _ in 0..<6 { bytes[Int.random(in: 6..<bytes.count)] = .random(in: 0...255) }
            try bytes.write(to: damaged)
            _ = try? convert(damaged)
        }
    }

    @Test func rejectsRenamedImagesFoldersAndMissingFiles() throws {
        let png = temporaryURL("gif"), folder = temporaryURL("gif")
        defer { for url in [png, folder] { try? FileManager.default.removeItem(at: url) } }
        let destination = CGImageDestinationCreateWithURL(png as CFURL, "public.png" as CFString, 1, nil)!
        let context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for url in [png, folder, temporaryURL("gif")] {
            #expect(throws: GIFImportError.self) { try convert(url) }
        }
    }

    @Test func handlesUnusualNamesAndDuplicates() throws {
        let library = try WallpaperLibrary(directory: temporaryURL("library"))
        let gif = try makeGIF(colors: [srgb(1, 0, 0)], delay: 0.1)
        let named = FileManager.default.temporaryDirectory.appendingPathComponent("夜の海 🌊 \"v1.2\" & 100%.gif")
        try? FileManager.default.removeItem(at: named)
        try FileManager.default.moveItem(at: gif, to: named)
        defer { for url in [library.directory, named] { try? FileManager.default.removeItem(at: url) } }
        _ = try library.add(gif: named, maxPixelSize: screen)
        _ = try library.add(gif: named, maxPixelSize: screen)
        #expect(library.items().map(\.name) == Array(repeating: "夜の海 🌊 \"v1.2\" & 100%", count: 2))
        #expect(Set(library.items().map(\.id)).count == 2)
    }

    @Test func skipsDamagedLibraryEntries() throws {
        let library = try WallpaperLibrary(directory: temporaryURL("library"))
        let gif = try makeGIF(colors: [srgb(1, 0, 0)], delay: 0.1)
        defer { for url in [library.directory, gif] { try? FileManager.default.removeItem(at: url) } }
        let good = try library.add(gif: gif, maxPixelSize: screen)
        let missingFrames = try library.add(gif: gif, maxPixelSize: screen)
        try FileManager.default.removeItem(at: library.frames(for: missingFrames.id))
        try Data("{".utf8).write(to: library.directory.appendingPathComponent("broken.json"))
        #expect(library.items() == [good])

        try FileManager.default.removeItem(at: library.directory)
        #expect(library.items().isEmpty)
        try library.rename(id: good.id, to: "gone") // does nothing, and doesn't fail
        let again = try library.add(gif: gif, maxPixelSize: screen) // recreates the folder
        #expect(library.items().map(\.id) == [again.id])
    }

    @Test func failsCleanlyWhenTheLibraryCannotBeWritten() throws {
        let library = try WallpaperLibrary(directory: temporaryURL("library"))
        let gif = try makeGIF(colors: [srgb(1, 0, 0)], delay: 0.1)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: library.directory.path)
            for url in [library.directory, gif] { try? FileManager.default.removeItem(at: url) }
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: library.directory.path)
        #expect(throws: (any Error).self) { try library.add(gif: gif, maxPixelSize: screen) }
        #expect(library.items().isEmpty)
    }
}
