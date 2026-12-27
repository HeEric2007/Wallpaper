// Draws the installer window's background.
// Run: swift scripts/make-dmg-background.swift && tiffutil -cathidpicheck build/dmg.png build/dmg@2x.png -out scripts/dmg-background.tiff
import AppKit

let size = NSSize(width: 640, height: 420)

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func text(_ string: String, _ font: NSFont, _ color: NSColor, top: CGFloat, height: CGFloat) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineSpacing = 2
    let box = NSRect(x: 50, y: size.height - top - height, width: size.width - 100, height: height)
    (string as NSString).draw(in: box, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
}

func draw() {
    // Mid-tones in the middle: Finder labels icons in black or white depending on the
    // person's appearance setting, and both must stay readable.
    NSGradient(colors: [color(0x3A2A8C), color(0x7D70BE), color(0x7D70BE), color(0x3A2A8C)],
               atLocations: [0, 0.3, 0.72, 1], colorSpace: .sRGB)!.draw(in: NSRect(origin: .zero, size: size), angle: -90)

    text("Double-click Wallpaper to install it", .systemFont(ofSize: 24, weight: .semibold), .white, top: 30, height: 34)
    text("It opens by itself when it’s done. You can also drag it to Applications.", .systemFont(ofSize: 13), color(0xFFFFFF, 0.92), top: 66, height: 20)
    text("If macOS blocks it the first time, open System Settings > Privacy & Security,\nscroll down, and click Open Anyway.",
         .systemFont(ofSize: 13), color(0xFFFFFF, 0.92), top: 352, height: 44)
}

try FileManager.default.createDirectory(atPath: "build", withIntermediateDirectories: true)
for scale in [1, 2] {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    image.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    draw()
    try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/dmg\(scale == 2 ? "@2x" : "").png"))
}
