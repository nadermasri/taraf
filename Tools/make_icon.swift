// Draws Taraf's app icon and writes Resources/AppIcon.icns.
// Run: swift Tools/make_icon.swift
import AppKit

let S: CGFloat = 1024
func draw(_ ctx: CGContext) {
    ctx.translateBy(x: 0, y: S); ctx.scaleBy(x: 1, y: -1)   // top-left origin
    let cs = CGColorSpaceCreateDeviceRGB()
    func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [r, g, b, a])! }

    // Squircle body on Apple's icon grid (824pt with 100pt margins).
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 12), blur: 28, color: rgb(0, 0, 0, 0.45))
    ctx.addPath(squircle); ctx.setFillColor(rgb(0.05, 0.05, 0.08)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squircle); ctx.clip()
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(0.13, 0.11, 0.22), rgb(0.03, 0.03, 0.06)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])

    // Soft glow pooling under the notch.
    let glow = CGGradient(colorsSpace: cs, colors: [rgb(0.62, 0.45, 1.0, 0.55), rgb(0.62, 0.45, 1.0, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 330), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 330), endRadius: 360, options: [])

    // The "edge": a line along the top that dips around the notch.
    let y: CGFloat = 250, notchW: CGFloat = 330, depth: CGFloat = 120, r: CGFloat = 44, flare: CGFloat = 26
    let l = 512 - notchW / 2, rr = 512 + notchW / 2
    let edge = CGMutablePath()
    edge.move(to: CGPoint(x: 205, y: y))
    edge.addLine(to: CGPoint(x: l - flare, y: y))
    edge.addQuadCurve(to: CGPoint(x: l, y: y + flare), control: CGPoint(x: l, y: y))
    edge.addLine(to: CGPoint(x: l, y: y + depth - r))
    edge.addQuadCurve(to: CGPoint(x: l + r, y: y + depth), control: CGPoint(x: l, y: y + depth))
    edge.addLine(to: CGPoint(x: rr - r, y: y + depth))
    edge.addQuadCurve(to: CGPoint(x: rr, y: y + depth - r), control: CGPoint(x: rr, y: y + depth))
    edge.addLine(to: CGPoint(x: rr, y: y + flare))
    edge.addQuadCurve(to: CGPoint(x: rr + flare, y: y), control: CGPoint(x: rr, y: y))
    edge.addLine(to: CGPoint(x: 819, y: y))

    // Black notch filling.
    ctx.saveGState()
    let inner = CGMutablePath()
    inner.move(to: CGPoint(x: l - flare, y: y)); inner.addQuadCurve(to: CGPoint(x: l, y: y + flare), control: CGPoint(x: l, y: y))
    inner.addLine(to: CGPoint(x: l, y: y + depth - r)); inner.addQuadCurve(to: CGPoint(x: l + r, y: y + depth), control: CGPoint(x: l, y: y + depth))
    inner.addLine(to: CGPoint(x: rr - r, y: y + depth)); inner.addQuadCurve(to: CGPoint(x: rr, y: y + depth - r), control: CGPoint(x: rr, y: y + depth))
    inner.addLine(to: CGPoint(x: rr, y: y + flare)); inner.addQuadCurve(to: CGPoint(x: rr + flare, y: y), control: CGPoint(x: rr, y: y))
    inner.closeSubpath()
    ctx.addPath(inner); ctx.setFillColor(rgb(0, 0, 0)); ctx.fillPath()
    ctx.restoreGState()

    // Glowing gradient stroke (violet → pink → orange).
    let stroke = edge.copy(strokingWithWidth: 30, lineCap: .round, lineJoin: .round, miterLimit: 10)
    let lineGrad = CGGradient(colorsSpace: cs, colors: [rgb(0.45, 0.50, 1.0), rgb(0.70, 0.42, 1.0), rgb(1.0, 0.42, 0.72), rgb(1.0, 0.65, 0.35)] as CFArray,
                              locations: [0, 0.35, 0.7, 1])!
    for (blur, alpha) in [(60.0, 0.9), (24.0, 1.0)] {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: blur, color: rgb(0.75, 0.45, 1.0, alpha))
        ctx.addPath(stroke); ctx.setFillColor(rgb(0.7, 0.5, 1.0)); ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.addPath(stroke); ctx.clip()
    ctx.drawLinearGradient(lineGrad, start: CGPoint(x: 205, y: 0), end: CGPoint(x: 819, y: 0),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    // Three small dots under the notch: the panel's "content".
    for (i, c) in [rgb(0.45, 0.50, 1.0), rgb(1.0, 0.42, 0.72), rgb(1.0, 0.65, 0.35)].enumerated() {
        let x = 512 + CGFloat(i - 1) * 70
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 22, color: c)
        ctx.addEllipse(in: CGRect(x: x - 17, y: 560, width: 34, height: 34)); ctx.setFillColor(c); ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.restoreGState()
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func png(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    ctx.scaleBy(x: CGFloat(px) / S, y: CGFloat(px) / S)
    draw(ctx)
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! png(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try! png(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try! png(1024).write(to: root.appendingPathComponent("build/AppIcon-preview.png"))
print("iconset written")
