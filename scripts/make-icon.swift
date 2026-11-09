// Draws the app icon — a shipping label stuck on kraft cardboard — at 1024 px.
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
    guard let context = NSGraphicsContext.current?.cgContext else { return false }

    func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
    func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        return NSFont(descriptor: font.fontDescriptor.withDesign(.rounded)!, size: size)!
    }

    // The tile: macOS icon grid, 824 pt square with continuous corners.
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.28).cgColor)
    color(0xD2B68C).setFill()
    tilePath.fill()
    context.restoreGState()

    context.saveGState()
    tilePath.addClip()
    NSGradient(colors: [color(0xE2CDA8), color(0xC9A97B)])!.draw(in: tile, angle: -90)

    // A strip of packing tape across the top.
    color(0xFFFFFF, 0.16).setFill()
    NSRect(x: tile.minX, y: tile.maxY - 210, width: tile.width, height: 120).fill()
    color(0xFFFFFF, 0.10).setFill()
    NSRect(x: tile.minX, y: tile.maxY - 210, width: tile.width, height: 4).fill()
    NSRect(x: tile.minX, y: tile.maxY - 94, width: tile.width, height: 4).fill()

    // The label, stuck on a touch crooked.
    context.translateBy(x: size / 2, y: size / 2 - 24)
    context.rotate(by: -5 * .pi / 180)
    let label = NSRect(x: -215, y: -290, width: 430, height: 580)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: NSColor.black.withAlphaComponent(0.30).cgColor)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: label, xRadius: 34, yRadius: 34).fill()
    context.restoreGState()

    // Room band.
    NSColor.black.setFill()
    let band = NSRect(x: label.minX + 30, y: label.maxY - 30 - 120, width: label.width - 60, height: 120)
    NSBezierPath(roundedRect: band, xRadius: 22, yRadius: 22).fill()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSRect(x: band.minX + 70, y: band.midY - 16, width: band.width - 140, height: 32), xRadius: 16, yRadius: 16).fill()

    // Box number, centred between the band and the rule.
    let numberFont = rounded(210, .heavy)
    let number = NSAttributedString(string: "12", attributes: [.font: numberFont, .foregroundColor: NSColor.black])
    let middle = (band.minY + label.minY + 158) / 2
    let baseline = middle - numberFont.capHeight / 2
    number.draw(at: NSPoint(x: -number.size().width / 2, y: baseline + numberFont.descender))

    // Rule and contents lines.
    NSColor.black.setFill()
    NSRect(x: label.minX + 30, y: label.minY + 150, width: label.width - 60, height: 8).fill()
    for (index, width) in [230.0, 170.0].enumerated() {
        NSBezierPath(roundedRect: NSRect(x: label.minX + 30, y: label.minY + 98 - CGFloat(index) * 44, width: width, height: 20), xRadius: 10, yRadius: 10).fill()
    }
    context.restoreGState()
    return true
}

let output = CommandLine.arguments[1]
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: size, height: size)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(filePath: output))
