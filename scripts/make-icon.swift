// Draws the MouseFlow app icon and writes an .iconset. Usage: swift make-icon.swift <out.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func color(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}

func gradient(_ c: CGContext, _ colors: [CGColor], from a: CGPoint, to b: CGPoint) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
    c.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

/// Drawn on a 1024 grid; the tile is Apple's 824 pt square with 100 pt margins.
func draw(_ c: CGContext) {
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.3))
    c.addPath(tile); c.setFillColor(color(0x1B4DD8)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(tile); c.clip()
    gradient(c, [color(0x35C3F3), color(0x2463EB), color(0x1E2F9E)], from: CGPoint(x: 260, y: 924), to: CGPoint(x: 760, y: 100))
    // Streams flowing past the mouse.
    c.setLineCap(.round)
    for (i, y) in stride(from: 250.0, through: 790, by: 108).enumerated() {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 40, y: y))
        p.addCurve(to: CGPoint(x: 512, y: y), control1: CGPoint(x: 200, y: y + 90), control2: CGPoint(x: 350, y: y - 90))
        p.addCurve(to: CGPoint(x: 984, y: y), control1: CGPoint(x: 674, y: y + 90), control2: CGPoint(x: 824, y: y - 90))
        c.addPath(p)
        c.setStrokeColor(color(0xFFFFFF, i % 2 == 0 ? 0.20 : 0.11))
        c.setLineWidth(22)
        c.strokePath()
    }
    c.restoreGState()

    let body = CGPath(roundedRect: CGRect(x: 342, y: 232, width: 340, height: 560), cornerWidth: 170, cornerHeight: 170, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -18), blur: 44, color: color(0x0A1550, 0.5))
    c.addPath(body); c.setFillColor(color(0xFFFFFF)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(body); c.clip()
    gradient(c, [color(0xFFFFFF), color(0xDCE8FB)], from: CGPoint(x: 512, y: 792), to: CGPoint(x: 512, y: 232))
    c.restoreGState()

    // The wheel is a wave.
    let wave = CGMutablePath()
    wave.move(to: CGPoint(x: 512, y: 706))
    wave.addCurve(to: CGPoint(x: 512, y: 586), control1: CGPoint(x: 572, y: 666), control2: CGPoint(x: 572, y: 626))
    wave.addCurve(to: CGPoint(x: 512, y: 466), control1: CGPoint(x: 452, y: 546), control2: CGPoint(x: 452, y: 506))
    c.addPath(wave)
    c.setLineCap(.round)
    c.setLineWidth(46)
    c.replacePathWithStrokedPath()
    c.clip()
    gradient(c, [color(0x35C3F3), color(0x1F49D6)], from: CGPoint(x: 512, y: 720), to: CGPoint(x: 512, y: 450))
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = size * scale
        let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
        draw(c)
        let png = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: out.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
    }
}
