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

    @Test func stillImagesNeverAdvance() throws {
        let url = try writeFrames([[1, 2, 3, 4]], width: 2, height: 2)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try FramePlayer(file: FrameFile(url: url))
        #expect(!player.isAnimated)
        try player.advance()
        #expect(pixels(player) == [1, 2, 3, 4])
    }
}
