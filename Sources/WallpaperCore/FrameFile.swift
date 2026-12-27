import Compression
import Foundation

/// On-disk format for a prepared wallpaper.
///
/// The file is a list of steps. Step 0 draws the first frame from nothing, step `n` turns
/// frame `n - 1` into frame `n`, and one last step turns the final frame back into the first,
/// so looping is as cheap as any other frame.
///
/// A step holds only the 16x16 tiles that changed, grouped into horizontal spans. Their pixels
/// are XORed with the previous frame, split into bands and LZ4-compressed.
///
///     header (32 bytes) | step payloads | index (24 bytes per step)
///     payload: spans (y, x, count as UInt16, in tiles) | bands (UInt32 length, LZ4 data)
///
/// All integers are little-endian. Pixels are 32-bit BGRA.
enum FrameFormat {
    static let magic: UInt32 = 0x3150_4157 // "WAP1"
    static let headerSize = 32
    static let entrySize = 24
    static let spanSize = 6
    static let maxDimension = 16_384
    static let tile = 16
    static let bandBytes = 256 * 1024

    /// Large enough for any band: bands hold whole spans, and a span is at most one tile row.
    static func scratchBytes(width: Int) -> Int { max(bandBytes, width * 4 * tile) }
}

public enum FrameFileError: Error, Equatable {
    case notAFrameFile
    case corrupt
    case compressionFailed
    case empty
}

extension FrameFileError: LocalizedError {
    public var errorDescription: String? { "This wallpaper’s data couldn’t be read or written." }
}

/// A horizontal run of tiles, in pixels.
struct Span: Equatable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    var bytes: Int { width * height * 4 }
}

private struct StepEntry {
    var offset: UInt64
    var length: UInt32
    var spanCount: UInt32
    var durationMicros: UInt32
}

// MARK: - Writing

public final class FrameFileWriter {
    public let width: Int
    public let height: Int
    public var bytesWritten: Int { Int(position) }

    private let handle: FileHandle
    private var first: [UInt32] = []
    private var previous: [UInt32]
    private var entries: [StepEntry] = []
    private var position = UInt64(FrameFormat.headerSize)

    public init(url: URL, width: Int, height: Int) throws {
        precondition((1...FrameFormat.maxDimension).contains(width) && (1...FrameFormat.maxDimension).contains(height))
        self.width = width
        self.height = height
        previous = [UInt32](repeating: 0, count: width * height)
        try Data(count: FrameFormat.headerSize).write(to: url)
        handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
    }

    /// Appends a frame of `width * height` tightly packed BGRA pixels.
    /// A frame identical to the one before it just extends that frame's duration.
    public func append(_ pixels: [UInt32], durationMicros: UInt32) throws {
        precondition(pixels.count == width * height)
        let spans = entries.isEmpty ? allSpans() : changedSpans(pixels)
        if spans.isEmpty {
            let last = entries.count - 1
            let (sum, overflow) = entries[last].durationMicros.addingReportingOverflow(durationMicros)
            entries[last].durationMicros = overflow ? .max : sum
            return
        }
        try writeStep(pixels, spans: spans, durationMicros: durationMicros)
        if entries.count == 1 { first = pixels }
        previous = pixels
    }

    public func finish() throws {
        guard !entries.isEmpty else { throw FrameFileError.empty }
        let frameCount = entries.count
        if frameCount > 1 {
            try writeStep(first, spans: changedSpans(first), durationMicros: 0)
        }

        var index = Data(capacity: entries.count * FrameFormat.entrySize)
        for entry in entries {
            index.appendLE(entry.offset)
            index.appendLE(entry.length)
            index.appendLE(entry.spanCount)
            index.appendLE(entry.durationMicros)
            index.appendLE(UInt32(0))
        }
        try handle.write(contentsOf: index)

        var header = Data(capacity: FrameFormat.headerSize)
        header.appendLE(FrameFormat.magic)
        header.appendLE(UInt32(width))
        header.appendLE(UInt32(height))
        header.appendLE(UInt32(frameCount))
        header.appendLE(position)
        header.appendLE(UInt64(0))
        try handle.seek(toOffset: 0)
        try handle.write(contentsOf: header)
        try handle.close()
    }

    private func writeStep(_ pixels: [UInt32], spans: [Span], durationMicros: UInt32) throws {
        var payload = Data()
        for span in spans {
            payload.appendLE(UInt16(span.y / FrameFormat.tile))
            payload.appendLE(UInt16(span.x / FrameFormat.tile))
            payload.appendLE(UInt16((span.width + FrameFormat.tile - 1) / FrameFormat.tile))
        }

        var band: [UInt32] = []
        func flush() throws {
            guard !band.isEmpty else { return }
            let compressed = try compress(band)
            payload.appendLE(UInt32(compressed.count))
            payload.append(compressed)
            band.removeAll(keepingCapacity: true)
        }
        for span in spans {
            if band.count * 4 + span.bytes > FrameFormat.bandBytes { try flush() }
            for row in span.y..<span.y + span.height {
                for i in (row * width + span.x)..<(row * width + span.x + span.width) {
                    band.append(pixels[i] ^ previous[i])
                }
            }
        }
        try flush()

        try handle.write(contentsOf: payload)
        entries.append(StepEntry(offset: position, length: UInt32(payload.count),
                                 spanCount: UInt32(spans.count), durationMicros: durationMicros))
        position += UInt64(payload.count)
    }

    private func compress(_ pixels: [UInt32]) throws -> Data {
        let count = pixels.count * 4
        let capacity = count + count / 64 + 4096
        var output = Data(count: capacity)
        let size = output.withUnsafeMutableBytes { out in
            pixels.withUnsafeBytes { raw in
                compression_encode_buffer(
                    out.baseAddress!.assumingMemoryBound(to: UInt8.self), capacity,
                    raw.baseAddress!.assumingMemoryBound(to: UInt8.self), count, nil, COMPRESSION_LZ4)
            }
        }
        guard size > 0 else { throw FrameFileError.compressionFailed }
        return output.prefix(size)
    }

    private func allSpans() -> [Span] {
        stride(from: 0, to: height, by: FrameFormat.tile).map {
            Span(x: 0, y: $0, width: width, height: min(FrameFormat.tile, height - $0))
        }
    }

    private func changedSpans(_ pixels: [UInt32]) -> [Span] {
        let tile = FrameFormat.tile
        var spans: [Span] = []
        previous.withUnsafeBufferPointer { old in
            pixels.withUnsafeBufferPointer { new in
                for y in stride(from: 0, to: height, by: tile) {
                    let rows = min(tile, height - y)
                    var open = false
                    for x in stride(from: 0, to: width, by: tile) {
                        let columns = min(tile, width - x)
                        let changed = (y..<y + rows).contains { row in
                            memcmp(old.baseAddress! + row * width + x, new.baseAddress! + row * width + x, columns * 4) != 0
                        }
                        if changed, open {
                            spans[spans.count - 1].width += columns
                        } else if changed {
                            spans.append(Span(x: x, y: y, width: columns, height: rows))
                        }
                        open = changed
                    }
                }
            }
        }
        return spans
    }
}

// MARK: - Reading

/// Memory-maps a frame file. The pages are clean and file-backed, so the system can drop
/// them whenever it likes and they never count as the app's own memory.
public final class FrameFile {
    public let width: Int
    public let height: Int
    public let frameCount: Int
    /// How big the scratch buffer passed to `decode` must be.
    public let scratchBytes: Int
    private let data: Data
    private let entries: [StepEntry]

    public init(url: URL) throws {
        data = try Data(contentsOf: url, options: .alwaysMapped)
        guard data.count >= FrameFormat.headerSize, data.readLE(0) as UInt32 == FrameFormat.magic else {
            throw FrameFileError.notAFrameFile
        }
        width = Int(data.readLE(4) as UInt32)
        height = Int(data.readLE(8) as UInt32)
        frameCount = Int(data.readLE(12) as UInt32)
        let indexOffset = data.readLE(16) as UInt64
        guard (1...FrameFormat.maxDimension).contains(width),
              (1...FrameFormat.maxDimension).contains(height), frameCount > 0,
              indexOffset >= UInt64(FrameFormat.headerSize), indexOffset <= UInt64(data.count)
        else { throw FrameFileError.corrupt }
        let stepCount = frameCount > 1 ? frameCount + 1 : 1
        guard data.count - Int(indexOffset) == stepCount * FrameFormat.entrySize else {
            throw FrameFileError.corrupt
        }

        var entries: [StepEntry] = []
        entries.reserveCapacity(stepCount)
        for i in 0..<stepCount {
            let base = Int(indexOffset) + i * FrameFormat.entrySize
            let entry = StepEntry(offset: data.readLE(base), length: data.readLE(base + 8),
                                  spanCount: data.readLE(base + 12), durationMicros: data.readLE(base + 16))
            guard entry.offset >= UInt64(FrameFormat.headerSize), entry.offset <= indexOffset,
                  UInt64(entry.length) <= indexOffset - entry.offset,
                  Int(entry.spanCount) * FrameFormat.spanSize <= Int(entry.length)
            else { throw FrameFileError.corrupt }
            entries.append(entry)
        }
        self.entries = entries
        scratchBytes = FrameFormat.scratchBytes(width: width)
    }

    public func duration(of frame: Int) -> TimeInterval {
        TimeInterval(entries[frame].durationMicros) / 1_000_000
    }

    /// Copies only the tiles that `step` changed.
    func copyTiles(of step: Int, from source: UnsafeRawPointer, to target: UnsafeMutableRawPointer, bytesPerRow: Int) throws {
        for i in 0..<Int(entries[step].spanCount) {
            let span = try span(i, of: entries[step])
            for row in span.y..<span.y + span.height {
                let offset = row * bytesPerRow + span.x * 4
                memcpy(target + offset, source + offset, span.width * 4)
            }
        }
    }

    /// Applies `step`, reading the previous frame from `source` and writing changed tiles to
    /// `target`. Unchanged tiles are left alone. Step 0 needs no source.
    func decode(
        step: Int, from source: UnsafeRawPointer?, into target: UnsafeMutableRawPointer,
        bytesPerRow: Int, scratch: UnsafeMutableRawPointer
    ) throws {
        guard step == 0 || source != nil else { throw FrameFileError.corrupt }
        let entry = entries[step]
        let spanCount = Int(entry.spanCount)
        let end = Int(entry.offset) + Int(entry.length)
        var cursor = Int(entry.offset) + spanCount * FrameFormat.spanSize

        var next = 0
        while next < spanCount {
            // Same grouping rule as the writer: as many whole spans as fit in a band.
            let bandStart = next
            var bandBytes = 0
            while next < spanCount {
                let bytes = try span(next, of: entry).bytes
                if bandBytes > 0, bandBytes + bytes > FrameFormat.bandBytes { break }
                bandBytes += bytes
                next += 1
            }

            guard end - cursor >= 4 else { throw FrameFileError.corrupt }
            let length = Int(data.readLE(cursor) as UInt32)
            cursor += 4
            guard length <= end - cursor else { throw FrameFileError.corrupt }
            let decoded = data.withUnsafeBytes { bytes in
                compression_decode_buffer(
                    scratch.assumingMemoryBound(to: UInt8.self), bandBytes,
                    bytes.baseAddress!.assumingMemoryBound(to: UInt8.self) + cursor, length,
                    nil, COMPRESSION_LZ4)
            }
            guard decoded == bandBytes else { throw FrameFileError.corrupt }
            cursor += length

            var delta = UnsafeRawPointer(scratch)
            for i in bandStart..<next {
                let span = try span(i, of: entry)
                let rowBytes = span.width * 4
                for row in span.y..<span.y + span.height {
                    let offset = row * bytesPerRow + span.x * 4
                    if step > 0, let source {
                        xor(source + offset, delta, into: target + offset, count: rowBytes)
                    } else {
                        memcpy(target + offset, delta, rowBytes)
                    }
                    delta += rowBytes
                }
            }
        }
    }

    @inline(__always)
    private func span(_ index: Int, of entry: StepEntry) throws -> Span {
        let base = Int(entry.offset) + index * FrameFormat.spanSize
        let y = Int(data.readLE(base) as UInt16) * FrameFormat.tile
        let x = Int(data.readLE(base + 2) as UInt16) * FrameFormat.tile
        let columns = Int(data.readLE(base + 4) as UInt16) * FrameFormat.tile
        guard y < height, x < width, columns > 0, x + columns < width + FrameFormat.tile else {
            throw FrameFileError.corrupt
        }
        return Span(x: x, y: y, width: min(columns, width - x), height: min(FrameFormat.tile, height - y))
    }
}

/// `count` is always a multiple of 4: one pixel is the smallest unit.
@inline(__always)
private func xor(_ a: UnsafeRawPointer, _ b: UnsafeRawPointer, into out: UnsafeMutableRawPointer, count: Int) {
    var i = 0
    while i + 32 <= count {
        let mixed = a.loadUnaligned(fromByteOffset: i, as: SIMD8<UInt32>.self)
            ^ b.loadUnaligned(fromByteOffset: i, as: SIMD8<UInt32>.self)
        out.storeBytes(of: mixed, toByteOffset: i, as: SIMD8<UInt32>.self)
        i += 32
    }
    while i < count {
        let mixed = a.loadUnaligned(fromByteOffset: i, as: UInt32.self)
            ^ b.loadUnaligned(fromByteOffset: i, as: UInt32.self)
        out.storeBytes(of: mixed, toByteOffset: i, as: UInt32.self)
        i += 4
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }

    @inline(__always)
    func readLE<T: FixedWidthInteger>(_ offset: Int) -> T {
        withUnsafeBytes { T(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: T.self)) }
    }
}
