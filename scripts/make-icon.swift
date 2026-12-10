// Renders Tubed's app icon into an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // macOS icon grid: ~10% margin, continuous rounded square.
    let inset = s * 0.1
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let body = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Soft drop shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.03, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    ctx.addPath(body)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Red → coral gradient.
    ctx.saveGState()
    ctx.addPath(body)
    ctx.clip()
    let colors = [
        NSColor(calibratedRed: 1.00, green: 0.36, blue: 0.30, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.86, green: 0.08, blue: 0.20, alpha: 1).cgColor,
    ] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.maxX, y: rect.minY), options: [])
    // Subtle top highlight.
    let hl = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor.white.withAlphaComponent(0.22).cgColor, NSColor.white.withAlphaComponent(0).cgColor,
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(hl, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.midY), options: [])
    ctx.restoreGState()

    // White down arrow with a tray line beneath it.
    let w = rect.width
    let cx = rect.midX
    ctx.setFillColor(NSColor.white.cgColor)
    let shaftW = w * 0.15
    let shaftTop = rect.minY + w * 0.80
    let headTop = rect.minY + w * 0.50
    let tip = rect.minY + w * 0.28
    let headHalf = w * 0.24
    let arrow = CGMutablePath()
    arrow.move(to: CGPoint(x: cx - shaftW / 2, y: shaftTop))
    arrow.addLine(to: CGPoint(x: cx + shaftW / 2, y: shaftTop))
    arrow.addLine(to: CGPoint(x: cx + shaftW / 2, y: headTop))
    arrow.addLine(to: CGPoint(x: cx + headHalf, y: headTop))
    arrow.addLine(to: CGPoint(x: cx, y: tip))
    arrow.addLine(to: CGPoint(x: cx - headHalf, y: headTop))
    arrow.addLine(to: CGPoint(x: cx - shaftW / 2, y: headTop))
    arrow.closeSubpath()
    ctx.addPath(arrow)
    ctx.fillPath()

    let tray = CGRect(x: cx - w * 0.28, y: rect.minY + w * 0.16, width: w * 0.56, height: w * 0.07)
    ctx.addPath(CGPath(roundedRect: tray, cornerWidth: tray.height / 2, cornerHeight: tray.height / 2, transform: nil))
    ctx.fillPath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try render(size).write(to: out.appending(path: "icon_\(size)x\(size).png"))
    try render(size * 2).write(to: out.appending(path: "icon_\(size)x\(size)@2x.png"))
}
print("Wrote \(out.path)")
