// Draws the Breeze icon: fan blades inside a blue-to-red temperature arc.
// Usage: swift tools/make_icon.swift <folder.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255, blue: CGFloat(h & 0xFF) / 255, alpha: a)
}

let heat: [UInt32] = [0x4FB3FF, 0x3DD6A0, 0xF2C94C, 0xFF8A4C, 0xFF4D5E]

func heatColor(_ f: CGFloat) -> CGColor {
    let x = min(max(f, 0), 1) * CGFloat(heat.count - 1)
    let i = min(Int(x), heat.count - 2), t = x - CGFloat(i)
    let a = rgb(heat[i]).components!, b = rgb(heat[i + 1]).components!
    return CGColor(srgbRed: a[0] + (b[0] - a[0]) * t, green: a[1] + (b[1] - a[1]) * t, blue: a[2] + (b[2] - a[2]) * t, alpha: 1)
}

func draw(size px: Int) -> Data {
    let s = CGFloat(px)
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: s / 1024, y: s / 1024)

    // Icon body follows the macOS grid: 824×824 centred, corner radius 185.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0x000000, 0.45))
    ctx.addPath(shape); ctx.setFillColor(rgb(0x0D1015)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    let bg = CGGradient(colorsSpace: nil, colors: [rgb(0x1C2533), rgb(0x0B0F14)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    let glow = CGGradient(colorsSpace: nil, colors: [rgb(0x3DD6C6, 0.28), rgb(0x3DD6C6, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 512), startRadius: 0, endCenter: CGPoint(x: 512, y: 512), endRadius: 380, options: [])
    ctx.restoreGState()

    let c = CGPoint(x: 512, y: 512)

    // 270° temperature arc, clockwise from the lower left.
    let r: CGFloat = 300, lw: CGFloat = 46
    ctx.setLineWidth(lw); ctx.setLineCap(.round)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.07))
    ctx.addArc(center: c, radius: r, startAngle: .pi * 1.25, endAngle: -.pi * 0.25, clockwise: true)
    ctx.strokePath()
    let segments = 120
    for i in 0..<segments {
        let f0 = CGFloat(i) / CGFloat(segments), f1 = CGFloat(i + 1) / CGFloat(segments)
        if f1 > 0.82 { break }
        let a0 = .pi * 1.25 - f0 * .pi * 1.5, a1 = .pi * 1.25 - f1 * .pi * 1.5 - 0.004
        ctx.setStrokeColor(heatColor(f0 / 0.82))
        ctx.setLineCap(i == 0 ? .round : .butt)
        ctx.addArc(center: c, radius: r, startAngle: a0, endAngle: a1, clockwise: true)
        ctx.strokePath()
    }
    // Round end cap.
    let endA = .pi * 1.25 - 0.82 * .pi * 1.5
    ctx.setFillColor(heatColor(1))
    ctx.fillEllipse(in: CGRect(x: c.x + cos(endA) * r - lw / 2, y: c.y + sin(endA) * r - lw / 2, width: lw, height: lw))

    // Fan blades, same shape as in the app.
    let br: CGFloat = 200
    let blades = CGMutablePath()
    for i in 0..<5 {
        let a = CGFloat(i) / 5 * 2 * .pi + 0.3
        func pt(_ ang: CGFloat, _ rad: CGFloat) -> CGPoint { CGPoint(x: c.x + cos(ang) * rad, y: c.y + sin(ang) * rad) }
        blades.move(to: pt(a - 0.15, br * 0.18))
        blades.addQuadCurve(to: pt(a + 0.55, br * 0.98), control: pt(a - 0.35, br * 0.75))
        blades.addQuadCurve(to: pt(a + 0.45, br * 0.18), control: pt(a + 0.75, br * 0.45))
        blades.closeSubpath()
    }
    ctx.saveGState()
    ctx.addPath(blades); ctx.clip()
    let bladeGrad = CGGradient(colorsSpace: nil, colors: [rgb(0x7FF0E4), rgb(0x2AA7C9)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bladeGrad, start: CGPoint(x: 512, y: 712), end: CGPoint(x: 512, y: 312), options: [])
    ctx.restoreGState()
    ctx.setFillColor(rgb(0x0D1015)); ctx.fillEllipse(in: CGRect(x: c.x - 46, y: c.y - 46, width: 92, height: 92))
    ctx.setFillColor(rgb(0x7FF0E4)); ctx.fillEllipse(in: CGRect(x: c.x - 22, y: c.y - 22, width: 44, height: 44))

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! draw(size: base).write(to: out.appendingPathComponent("icon_\(base)x\(base).png"))
    try! draw(size: base * 2).write(to: out.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
