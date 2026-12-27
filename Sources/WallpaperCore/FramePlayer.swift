import CoreGraphics
import Foundation
import IOSurface

/// Steps through a `FrameFile`, alternating between two GPU-shared surfaces.
/// Core Animation shows those surfaces directly, so frames are never copied again.
public final class FramePlayer {
    private final class Slot {
        let surface: IOSurface
        var position: Int? // which step this surface was last brought up to
        init(_ surface: IOSurface) { self.surface = surface }
    }

    public let file: FrameFile
    private var current: Slot
    private var spare: Slot?
    private var position = 0 // steps taken since the start; keeps counting across loops
    private let scratch: UnsafeMutableRawPointer

    public init(file: FrameFile) throws {
        self.file = file
        current = Slot(try Self.makeSurface(width: file.width, height: file.height))
        scratch = .allocate(byteCount: file.scratchBytes, alignment: 64)
        let surface = current.surface
        surface.lock(options: [], seed: nil)
        defer { surface.unlock(options: [], seed: nil) }
        try file.decode(step: 0, from: nil, into: surface.baseAddress, bytesPerRow: surface.bytesPerRow, scratch: scratch)
        current.position = 0
    }

    deinit { scratch.deallocate() }

    /// The surface holding the current frame.
    public var surface: IOSurface { current.surface }
    public var frame: Int { position % file.frameCount }
    public var isAnimated: Bool { file.frameCount > 1 }
    public var currentDuration: TimeInterval { file.duration(of: frame) }

    /// A copy of the current frame, shrunk so its shorter side is at most `minSide` pixels.
    public func stillImage(minSide: Int) -> CGImage? {
        let surface = surface
        surface.lock(options: .readOnly, seed: nil)
        defer { surface.unlock(options: .readOnly, seed: nil) }
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let full = CGContext(data: surface.baseAddress, width: file.width, height: file.height, bitsPerComponent: 8,
                                   bytesPerRow: surface.bytesPerRow, space: space, bitmapInfo: info)?.makeImage()
        else { return nil }
        let (width, height) = GIFImporter.fittedSize(width: file.width, height: file.height,
                                                     limit: CGSize(width: minSide, height: minSide))
        guard let small = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: 0, space: space, bitmapInfo: info) else { return nil }
        small.interpolationQuality = .high
        small.draw(full, in: CGRect(x: 0, y: 0, width: width, height: height))
        return small.makeImage()
    }

    /// True while the window server is still showing the surface the next frame needs.
    /// Waiting a few milliseconds is cheaper than keeping a third surface around.
    public var isBusy: Bool { spare?.surface.isInUse ?? false }

    /// Moves to the next frame, looping at the end.
    public func advance() throws {
        guard isAnimated else { return }
        let slot = try spare ?? Slot(Self.makeSurface(width: file.width, height: file.height))
        let (source, target) = (current.surface, slot.surface)
        source.lock(options: .readOnly, seed: nil)
        target.lock(options: [], seed: nil)
        defer {
            target.unlock(options: [], seed: nil)
            source.unlock(options: .readOnly, seed: nil)
        }

        // The spare surface is usually one frame behind, so only that frame's tiles need catching up.
        let behind = slot.position
        slot.position = nil
        if let behind, position - behind <= 2 {
            for missed in (behind + 1)..<(position + 1) {
                try file.copyTiles(of: step(at: missed), from: source.baseAddress, to: target.baseAddress, bytesPerRow: target.bytesPerRow)
            }
        } else {
            memcpy(target.baseAddress, source.baseAddress, target.bytesPerRow * file.height)
        }
        try file.decode(step: step(at: position + 1), from: source.baseAddress, into: target.baseAddress,
                        bytesPerRow: target.bytesPerRow, scratch: scratch)
        position += 1
        slot.position = position
        spare = current
        current = slot
    }

    /// Frees everything but the visible frame. Playback can continue at any time.
    public func releaseSpareSurface() { spare = nil }

    /// Steps 1...frameCount repeat forever; the last one leads back to frame 0.
    private func step(at position: Int) -> Int {
        position == 0 ? 0 : (position - 1) % file.frameCount + 1
    }

    private static func makeSurface(width: Int, height: Int) throws -> IOSurface {
        guard let surface = IOSurface(properties: [
            .width: width, .height: height, .bytesPerElement: 4,
            .pixelFormat: 0x4247_5241 as UInt32, // 'BGRA'
        ]) else { throw FrameFileError.corrupt }
        if let space = CGColorSpace(name: CGColorSpace.sRGB)?.copyPropertyList() {
            IOSurfaceSetValue(unsafeBitCast(surface, to: IOSurfaceRef.self), kIOSurfaceColorSpace, space)
        }
        return surface
    }
}
