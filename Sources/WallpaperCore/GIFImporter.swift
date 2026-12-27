import CoreGraphics
import Foundation
import ImageIO

public enum GIFImportError: LocalizedError {
    case notAGIF
    case unreadableFrame(Int)
    case tooLarge

    public var errorDescription: String? {
        switch self {
        case .notAGIF: return "This file isn’t a GIF, or it’s damaged."
        case .unreadableFrame(let index): return "Frame \(index + 1) of this GIF couldn’t be read."
        case .tooLarge: return "This GIF is too large to use as a wallpaper."
        }
    }
}

/// Converts a GIF into a `FrameFile`. This is the expensive part, and it happens once per GIF.
public enum GIFImporter {
    /// Frames closer together than this are dropped. Nobody notices more than 30 fps behind
    /// their windows, and every skipped frame is work the player never has to do.
    static let minimumFrameTime = 1.0 / 30.0
    static let maximumOutputBytes = 1_500_000_000

    public static func convert(gif: URL, to output: URL, maxPixelSize: CGSize) throws {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(gif as CFURL, options),
              CGImageSourceGetType(source) as String? == "com.compuserve.gif",
              CGImageSourceGetCount(source) > 0
        else { throw GIFImportError.notAGIF }
        guard let first = CGImageSourceCreateImageAtIndex(source, 0, options) else {
            throw GIFImportError.unreadableFrame(0)
        }

        let (width, height) = fittedSize(width: first.width, height: first.height, limit: maxPixelSize)
        guard max(width, height) <= FrameFormat.maxDimension else { throw GIFImportError.tooLarge }

        var pixels = [UInt32](repeating: 0, count: width * height)
        let partial = output.appendingPathExtension("partial")
        defer { try? FileManager.default.removeItem(at: partial) }
        let writer = try FrameFileWriter(url: partial, width: width, height: height)

        let schedule = frameSchedule(delays: (0..<CGImageSourceGetCount(source)).map { delay(source, $0) })
        for step in schedule {
            try autoreleasepool {
                guard let image = CGImageSourceCreateImageAtIndex(source, step.index, options) else {
                    throw GIFImportError.unreadableFrame(step.index)
                }
                try pixels.withUnsafeMutableBytes { bytes in
                    let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                    guard let context = CGContext(
                        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)
                    else { throw GIFImportError.unreadableFrame(step.index) }
                    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
                    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
                    context.fill(bounds)
                    context.interpolationQuality = .high
                    context.draw(image, in: bounds)
                }
                try writer.append(pixels, durationMicros: UInt32(min(step.duration, 3600) * 1_000_000))
            }
            guard writer.bytesWritten <= maximumOutputBytes else { throw GIFImportError.tooLarge }
        }
        try writer.finish()
        _ = try FrameFile(url: partial)
        _ = try? FileManager.default.removeItem(at: output)
        try FileManager.default.moveItem(at: partial, to: output)
    }

    /// Picks which frames to keep so playback never exceeds 30 fps, preserving total length.
    static func frameSchedule(delays: [Double]) -> [(index: Int, duration: Double)] {
        var kept: [(index: Int, duration: Double)] = []
        for (index, delay) in delays.enumerated() {
            if let last = kept.last, last.duration < minimumFrameTime - 0.0005 {
                kept[kept.count - 1].duration += delay
            } else {
                kept.append((index, delay))
            }
        }
        return kept
    }

    /// Shrinks to what's needed to cover `limit`; never enlarges.
    static func fittedSize(width: Int, height: Int, limit: CGSize) -> (Int, Int) {
        let scale = min(1, max(limit.width / Double(width), limit.height / Double(height)))
        return (max(1, Int((Double(width) * scale).rounded())), max(1, Int((Double(height) * scale).rounded())))
    }

    private static func delay(_ source: CGImageSource, _ index: Int) -> Double {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let value = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0
        return value < 0.011 ? 0.1 : value // browsers treat 0-10 ms as 100 ms
    }
}
