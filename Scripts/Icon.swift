import AppKit

// Draw a layered pair of desktops at each native icon resolution.
func tile(_ rect: NSRect, _ radius: CGFloat, _ top: NSColor, _ bottom: NSColor) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSGradient(starting: top, ending: bottom)!.draw(in: path, angle: -90)
}

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
}

for points in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let size = points * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

        let background = NSRect(x: 100, y: 100, width: 824, height: 824)
        context.cgContext.setShadow(offset: .init(width: 0, height: -12), blur: 22,
                                    color: NSColor.black.withAlphaComponent(0.26).cgColor)
        tile(background, 188, rgb(59, 175, 255), rgb(45, 61, 205))
        context.cgContext.setShadow(offset: .init(width: 0, height: -15), blur: 32,
                                    color: rgb(15, 31, 140).withAlphaComponent(0.42).cgColor)
        tile(NSRect(x: 228, y: 403, width: 472, height: 340), 70, rgb(184, 249, 255), rgb(90, 190, 255))
        tile(NSRect(x: 328, y: 284, width: 472, height: 340), 70, .white, rgb(227, 241, 255))
        context.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
        tile(NSRect(x: 390, y: 456, width: 300, height: 55), 27, rgb(55, 135, 253), rgb(48, 106, 235))
        tile(NSRect(x: 390, y: 366, width: 192, height: 41), 20, rgb(117, 193, 255), rgb(85, 165, 255))
        NSGraphicsContext.restoreGraphicsState()

        let suffix = scale == 1 ? "" : "@2x"
        let path = ".build/AppIcon.iconset/icon_\(points)x\(points)\(suffix).png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}
