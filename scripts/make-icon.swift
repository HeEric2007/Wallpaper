// Draws the app icon. Run: swift scripts/make-icon.swift && iconutil -c icns build/AppIcon.iconset -o scripts/AppIcon.icns
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func gradient(_ c: CGContext, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: nil)!
    c.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

/// Everything is laid out on a 1024-point canvas.
func draw(_ c: CGContext) {
    let body = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.35))
    c.addPath(body); c.setFillColor(color(0x1B1464)); c.fillPath()
    c.restoreGState()

    c.addPath(body); c.clip()
    gradient(c, [color(0x2A1B7A), color(0x7B3FE4), color(0xFF7A8A), color(0xFFC46B)], from: CGPoint(x: 512, y: 924), to: CGPoint(x: 512, y: 330))

    // Sun, with rings that suggest motion.
    let sun = CGPoint(x: 512, y: 500)
    for (radius, alpha) in [(330.0, 0.10), (260.0, 0.14), (195.0, 0.22)] {
        c.setFillColor(color(0xFFF3D6, alpha))
        c.fillEllipse(in: CGRect(x: sun.x - radius, y: sun.y - radius, width: radius * 2, height: radius * 2))
    }
    c.setFillColor(color(0xFFF6E0))
    c.fillEllipse(in: CGRect(x: sun.x - 135, y: sun.y - 135, width: 270, height: 270))

    func hill(_ points: [CGPoint], _ top: Int, _ bottom: Int) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0)); path.addLine(to: points[0])
        for i in stride(from: 1, to: points.count - 2, by: 3) { path.addCurve(to: points[i + 2], control1: points[i], control2: points[i + 1]) }
        path.addLine(to: CGPoint(x: 1024, y: 0)); path.closeSubpath()
        c.saveGState(); c.addPath(path); c.clip()
        gradient(c, [color(top), color(bottom)], from: CGPoint(x: 0, y: 520), to: CGPoint(x: 0, y: 100))
        c.restoreGState()
    }
    hill([.init(x: 0, y: 400), .init(x: 180, y: 560), .init(x: 330, y: 520), .init(x: 500, y: 400), .init(x: 680, y: 280), .init(x: 840, y: 470), .init(x: 1024, y: 500)], 0x8A3FD1, 0x4A1FA8)
    hill([.init(x: 0, y: 260), .init(x: 220, y: 330), .init(x: 380, y: 420), .init(x: 600, y: 330), .init(x: 780, y: 250), .init(x: 900, y: 330), .init(x: 1024, y: 380)], 0x4B2AA8, 0x1B1464)

    // A light top edge gives the shape some depth.
    c.addPath(body); c.setStrokeColor(color(0xFFFFFF, 0.25)); c.setLineWidth(6); c.strokePath()
}

let folder = URL(fileURLWithPath: "build/AppIcon.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw(c)
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
