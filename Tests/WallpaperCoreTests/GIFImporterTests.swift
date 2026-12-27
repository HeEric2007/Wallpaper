import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import WallpaperCore

/// Writes a GIF whose frames are solid colours, optionally with a busy pattern on top.
func makeGIF(colors: [CGColor], delay: Double, width: Int = 60, height: Int = 40, busy: Bool = false) throws -> URL {
    let url = temporaryURL("gif")
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, colors.count, nil)!
    for color in colors {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for i in 0..<(busy ? 400 : 0) {
            context.setFillColor(srgb(CGFloat(i % 7) / 7, CGFloat(i % 5) / 5, 0.5))
            context.fill(CGRect(x: i * 97 % width, y: i * 61 % height, width: 90, height: 60))
        }
        let properties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary
        CGImageDestinationAddImage(destination, context.makeImage()!, properties)
    }
    #expect(CGImageDestinationFinalize(destination))
    return url
}

func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: 1)
}

@Suite struct GIFImporterTests {
    let big = CGSize(width: 4000, height: 4000)

    @Test func convertsColoursAndTiming() throws {
        let gif = try makeGIF(colors: [srgb(1, 0, 0), srgb(0, 1, 0), srgb(0, 0, 1)], delay: 0.08)
        let output = temporaryURL("wall")
        defer { for url in [gif, output] { try? FileManager.default.removeItem(at: url) } }
        try GIFImporter.convert(gif: gif, to: output, maxPixelSize: big)

        let file = try FrameFile(url: output)
        #expect(file.width == 60 && file.height == 40 && file.frameCount == 3)
        #expect(abs(file.duration(of: 1) - 0.08) < 0.001)
        #expect(try decodeAll(file).map { $0[0] } == [0xFFFF_0000, 0xFF00_FF00, 0xFF00_00FF, 0xFFFF_0000])
        #expect(!FileManager.default.fileExists(atPath: output.path + ".partial"))
    }

    @Test func rejectsOtherFiles() throws {
        let url = temporaryURL("gif")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not a gif".utf8).write(to: url)
        #expect(throws: GIFImportError.self) {
            try GIFImporter.convert(gif: url, to: temporaryURL("wall"), maxPixelSize: big)
        }
    }

    @Test func capsFrameRateWithoutChangingLength() {
        let schedule = GIFImporter.frameSchedule(delays: Array(repeating: 0.02, count: 50))
        #expect(schedule.count == 25)
        #expect(abs(schedule.map(\.duration).reduce(0, +) - 1) < 1e-9)
        #expect(GIFImporter.frameSchedule(delays: Array(repeating: 0.04, count: 10)).count == 10)
    }

    @Test func shrinksToCoverTheScreenButNeverEnlarges() {
        #expect(GIFImporter.fittedSize(width: 4000, height: 2000, limit: CGSize(width: 1000, height: 1000)) == (2000, 1000))
        #expect(GIFImporter.fittedSize(width: 320, height: 200, limit: big) == (320, 200))
    }
}
