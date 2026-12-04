// Draws the app icon (a gamma spectrum on an instrument screen) and writes Resources/AppIcon.icns.
// Usage: swift Scripts/make-icon.swift
import AppKit

func draw(size: CGFloat) -> NSBitmapImageRep {
    let pixels = Int(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let context = NSGraphicsContext.current!.cgContext
    let s = size / 1024

    // The macOS icon shape: a rounded square inset in the canvas.
    let body = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let shape = CGPath(roundedRect: body, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 24 * s, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    context.addPath(shape)
    context.setFillColor(NSColor.black.cgColor)
    context.fillPath()
    context.restoreGState()

    context.addPath(shape)
    context.clip()
    let space = CGColorSpaceCreateDeviceRGB()
    let ground = CGGradient(colorsSpace: space, colors: [NSColor(red: 0.10, green: 0.12, blue: 0.13, alpha: 1).cgColor,
                                                         NSColor(red: 0.02, green: 0.025, blue: 0.03, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(ground, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])

    // Grid.
    context.setStrokeColor(NSColor.white.withAlphaComponent(0.07).cgColor)
    context.setLineWidth(3 * s)
    for i in 1..<6 {
        let offset = body.minX + body.width * CGFloat(i) / 6
        context.move(to: CGPoint(x: offset, y: body.minY)); context.addLine(to: CGPoint(x: offset, y: body.maxY))
        context.move(to: CGPoint(x: body.minX, y: offset)); context.addLine(to: CGPoint(x: body.maxX, y: offset))
    }
    context.strokePath()

    // A spectrum: falling continuum with three peaks, the tallest in the middle.
    func level(_ t: Double) -> Double {
        func peak(_ centre: Double, _ width: Double, _ height: Double) -> Double { height * exp(-(t - centre) * (t - centre) / (2 * width * width)) }
        return 0.46 * exp(-t * 2.6) + 0.05 + peak(0.20, 0.028, 0.20) + peak(0.50, 0.040, 0.62) + peak(0.80, 0.050, 0.22)
    }
    let left = body.minX + 70 * s, right = body.maxX - 70 * s, base = body.minY + 150 * s, height = 560 * s
    let curve = CGMutablePath()
    for step in 0...240 {
        let t = Double(step) / 240
        let point = CGPoint(x: left + (right - left) * CGFloat(t), y: base + height * CGFloat(level(t)))
        if step == 0 { curve.move(to: point) } else { curve.addLine(to: point) }
    }
    let area = curve.mutableCopy()!
    area.addLine(to: CGPoint(x: right, y: base)); area.addLine(to: CGPoint(x: left, y: base)); area.closeSubpath()
    let amber = NSColor(red: 1.0, green: 0.70, blue: 0.14, alpha: 1)
    context.saveGState()
    context.addPath(area)
    context.clip()
    let fill = CGGradient(colorsSpace: space, colors: [amber.withAlphaComponent(0.55).cgColor, amber.withAlphaComponent(0.02).cgColor] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(fill, start: CGPoint(x: 0, y: base + height * 0.75), end: CGPoint(x: 0, y: base), options: [])
    context.restoreGState()

    context.setShadow(offset: .zero, blur: 28 * s, color: amber.withAlphaComponent(0.9).cgColor)
    context.addPath(curve)
    context.setStrokeColor(amber.cgColor)
    context.setLineWidth(22 * s)
    context.setLineJoin(.round)
    context.setLineCap(.round)
    context.strokePath()

    // Baseline.
    context.setShadow(offset: .zero, blur: 0, color: nil)
    context.setStrokeColor(NSColor.white.withAlphaComponent(0.35).cgColor)
    context.setLineWidth(6 * s)
    context.move(to: CGPoint(x: left, y: base)); context.addLine(to: CGPoint(x: right, y: base))
    context.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try draw(size: CGFloat(points * scale)).representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
}
let output = root.appendingPathComponent("Resources/AppIcon.icns")
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
print(iconutil.terminationStatus == 0 ? "Wrote \(output.path)" : "iconutil failed")
