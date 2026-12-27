import Foundation
import Testing
@testable import WallpaperCore

func temporaryURL(_ ext: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).\(ext)")
}

/// Random frames that differ in a few scattered blocks, like a real GIF.
func scatteredFrames(width: Int, height: Int, count: Int) -> [[UInt32]] {
    var frames = [(0..<width * height).map { _ in UInt32.random(in: 0 ... .max) }]
    while frames.count < count {
        var next = frames.last!
        for _ in 0..<5 {
            let (x, y) = (Int.random(in: 0..<width), Int.random(in: 0..<height))
            for row in y..<min(height, y + 40) {
                for column in x..<min(width, x + 70) { next[row * width + column] = .random(in: 0 ... .max) }
            }
        }
        frames.append(next)
    }
    return frames
}

func writeFrames(_ frames: [[UInt32]], width: Int, height: Int, micros: UInt32 = 50_000) throws -> URL {
    let url = temporaryURL("wall")
    let writer = try FrameFileWriter(url: url, width: width, height: height)
    for frame in frames { try writer.append(frame, durationMicros: micros) }
    try writer.finish()
    return url
}

/// Runs every step in order, including the one that loops back to frame 0.
func decodeAll(_ file: FrameFile) throws -> [[UInt32]] {
    let stride = file.width * 4 + 64 // padded rows, as IOSurface may give us
    var canvas = [UInt8](repeating: 0, count: stride * file.height)
    var scratch = [UInt8](repeating: 0, count: file.scratchBytes)
    return try (0..<(file.frameCount > 1 ? file.frameCount + 1 : 1)).map { step in
        try canvas.withUnsafeMutableBytes { bytes in
            try scratch.withUnsafeMutableBytes {
                try file.decode(step: step, from: bytes.baseAddress!, into: bytes.baseAddress!,
                                bytesPerRow: stride, scratch: $0.baseAddress!)
            }
        }
        return canvas.withUnsafeBytes { bytes in
            (0..<file.height).flatMap { row in
                (0..<file.width).map { bytes.loadUnaligned(fromByteOffset: row * stride + $0 * 4, as: UInt32.self) }
            }
        }
    }
}

@Suite struct FrameFileTests {
    // Sizes that aren't multiples of the tile, and tall enough to need several bands.
    @Test(arguments: [(437, 323), (16, 16), (1, 1), (17, 400)])
    func roundTripsFramesExactly(width: Int, height: Int) throws {
        let frames = scatteredFrames(width: width, height: height, count: 6)
        let url = try writeFrames(frames, width: width, height: height)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = try FrameFile(url: url)
        #expect(file.width == width && file.height == height && file.frameCount == 6)
        #expect(file.duration(of: 2) == 0.05)
        #expect(try decodeAll(file) == frames + [frames[0]])
    }

    @Test func mergesIdenticalFrames() throws {
        let frame = [UInt32](repeating: 7, count: 16)
        let url = try writeFrames([frame, frame, frame], width: 4, height: 4, micros: 100_000)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = try FrameFile(url: url)
        #expect(file.frameCount == 1)
        #expect(abs(file.duration(of: 0) - 0.3) < 1e-9)
    }

    @Test func rejectsTruncatedFiles() throws {
        let url = temporaryURL("wall")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("definitely not a wallpaper file, sorry".utf8).write(to: url)
        #expect(throws: FrameFileError.notAFrameFile) { try FrameFile(url: url) }

        let source = try writeFrames([[UInt32](repeating: 9, count: 64), [UInt32](repeating: 5, count: 64)], width: 8, height: 8)
        defer { try? FileManager.default.removeItem(at: source) }
        let whole = try Data(contentsOf: source)
        for length in 0..<whole.count {
            try whole.prefix(length).write(to: url)
            #expect(throws: FrameFileError.self) { try FrameFile(url: url) }
        }
    }

    /// Damaged files must fail or draw garbage, never write out of bounds.
    @Test func survivesRandomDamage() throws {
        let source = try writeFrames(scatteredFrames(width: 90, height: 70, count: 4), width: 90, height: 70)
        let url = temporaryURL("wall")
        defer { for u in [source, url] { try? FileManager.default.removeItem(at: u) } }
        let whole = try Data(contentsOf: source)
        for _ in 0..<150 {
            var damaged = whole
            for _ in 0..<8 { damaged[Int.random(in: 24..<damaged.count)] = .random(in: 0...255) }
            try damaged.write(to: url)
            if let file = try? FrameFile(url: url) { _ = try? decodeAll(file) }
        }
    }
}
