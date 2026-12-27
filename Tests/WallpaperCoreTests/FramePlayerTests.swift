import Foundation
import Testing
@testable import WallpaperCore

@Suite struct FramePlayerTests {
    func pixels(_ player: FramePlayer) -> [UInt32] {
        let surface = player.surface
        surface.lock(options: .readOnly, seed: nil)
        defer { surface.unlock(options: .readOnly, seed: nil) }
        return (0..<player.file.height).flatMap { row in
            (0..<player.file.width).map {
                surface.baseAddress.load(fromByteOffset: row * surface.bytesPerRow + $0 * 4, as: UInt32.self)
            }
        }
    }

    @Test func showsEveryFrameExactlyAcrossLoopsAndPauses() throws {
        let frames = scatteredFrames(width: 101, height: 67, count: 5)
        let url = try writeFrames(frames, width: 101, height: 67)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try FramePlayer(file: FrameFile(url: url))
        #expect(player.isAnimated)
        for i in 0..<23 {
            #expect(player.frame == i % 5)
            #expect(pixels(player) == frames[i % 5])
            if i % 7 == 3 { player.releaseSpareSurface() }
            try player.advance()
        }
    }

    @Test func makesUprightStillImages() throws {
        // Top half red, bottom half blue.
        let pixels = (0..<200 * 100).map { $0 < 200 * 50 ? 0xFFFF_0000 as UInt32 : 0xFF00_00FF }
        let url = try writeFrames([pixels], width: 200, height: 100)
        defer { try? FileManager.default.removeItem(at: url) }
        let image = try #require(FramePlayer(file: FrameFile(url: url)).stillImage(minSide: 50))
        #expect(image.width == 100 && image.height == 50)
        let bytes = try #require(image.dataProvider?.data) as Data
        #expect([bytes[0], bytes[2]] == [0, 255]) // BGRA: red on the first row
        let last = 49 * image.bytesPerRow
        #expect([bytes[last], bytes[last + 2]] == [255, 0])
    }

    @Test func stillImagesNeverAdvance() throws {
        let url = try writeFrames([[1, 2, 3, 4]], width: 2, height: 2)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try FramePlayer(file: FrameFile(url: url))
        #expect(!player.isAnimated)
        try player.advance()
        #expect(pixels(player) == [1, 2, 3, 4])
    }
}
