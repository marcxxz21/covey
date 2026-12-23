// Draws the Covey icon: a sound wave whose bars add up to a quail.
// Run from the project folder: swift scripts/make-icon.swift
// Writes Resources/Covey.icns (used by the app) and Resources/Covey.png (1024 px).
import AppKit

func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
}

// The bird, tail to head. Each bar runs from `bottom` to `top`.
let barWidth: CGFloat = 66, pitch: CGFloat = 86, firstBar: CGFloat = 218
let bars: [(bottom: CGFloat, top: CGFloat)] = [
    (446, 530), (366, 530), (304, 550), (270, 580), (274, 632), (336, 716),
]

var offset = CGPoint.zero
var beakShape: CGPath = CGMutablePath()

func wave() -> CGPath {
    let path = CGMutablePath()
    for (index, bar) in bars.enumerated() {
        path.addRoundedRect(in: CGRect(x: firstBar + CGFloat(index) * pitch, y: bar.bottom, width: barWidth, height: bar.top - bar.bottom),
                            cornerWidth: barWidth / 2, cornerHeight: barWidth / 2)
    }
    let head = firstBar + 5 * pitch
    // Beak: the wave's last, quietest beat. Stroked as well as filled, to soften its corners.
    let beak = CGMutablePath()
    beak.move(to: CGPoint(x: head + pitch - 2, y: 688))
    beak.addQuadCurve(to: CGPoint(x: head + pitch + 48, y: 652), control: CGPoint(x: head + pitch + 34, y: 682))
    beak.addQuadCurve(to: CGPoint(x: head + pitch - 2, y: 640), control: CGPoint(x: head + pitch + 24, y: 641))
    beak.closeSubpath()
    let softBeak = beak.union(beak.copy(strokingWithWidth: 16, lineCap: .round, lineJoin: .round, miterLimit: 1))
    path.addPath(softBeak)
    // Topknot: a teardrop leaning forward.
    let crest = CGMutablePath()
    crest.move(to: CGPoint(x: head + 30, y: 738))
    crest.addCurve(to: CGPoint(x: head + 74, y: 806), control1: CGPoint(x: head + 20, y: 778), control2: CGPoint(x: head + 42, y: 806))
    crest.addCurve(to: CGPoint(x: head + 78, y: 764), control1: CGPoint(x: head + 102, y: 806), control2: CGPoint(x: head + 102, y: 767))
    crest.addCurve(to: CGPoint(x: head + 30, y: 738), control1: CGPoint(x: head + 56, y: 762), control2: CGPoint(x: head + 44, y: 756))
    crest.closeSubpath()
    path.addPath(crest)
    // Centre the whole bird on the tile.
    let box = path.boundingBoxOfPath
    var move = CGAffineTransform(translationX: 512 - box.midX, y: 512 - box.midY)
    offset = CGPoint(x: move.tx, y: move.ty)
    beakShape = softBeak.copy(using: &move)!
    return path.copy(using: &move)!
}

func draw(in c: CGContext) {
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    let options: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]

    c.saveGState()
    c.addPath(tile)
    c.clip()
    c.drawLinearGradient(gradient([(0, rgb(0x0E3B83)), (0.55, rgb(0x06153F)), (1, rgb(0x010412))]),
                         start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: options)
    // Light falling from the notch above.
    c.drawRadialGradient(gradient([(0, rgb(0x3799F9, 0.7)), (1, rgb(0x3799F9, 0))]),
                         startCenter: CGPoint(x: 512, y: 960), startRadius: 0,
                         endCenter: CGPoint(x: 512, y: 960), endRadius: 560, options: [])
    c.restoreGState()

    let mark = wave()
    // Soft shadow under the whole mark.
    c.saveGState()
    c.addPath(tile)
    c.clip()
    c.setShadow(offset: CGSize(width: 0, height: -14 * c.ctm.a), blur: 36 * c.ctm.a, color: rgb(0x010412, 0.6))
    c.addPath(mark)
    c.setFillColor(rgb(0x3799F9))
    c.fillPath()
    c.restoreGState()

    // One light across the whole bird, so the bars read as a single body.
    c.saveGState()
    c.addPath(mark)
    c.clip()
    c.drawLinearGradient(gradient([(0, rgb(0xFFFFFF)), (0.3, rgb(0xD6F2FF)), (0.55, rgb(0x86C6FA)), (0.8, rgb(0x4A97F5)), (1, rgb(0x2A6FE8))]),
                         start: CGPoint(x: 730, y: 760), end: CGPoint(x: 300, y: 330), options: options)
    // The one warm spot.
    let beak = beakShape.boundingBoxOfPath
    c.saveGState()
    c.addPath(beakShape)
    c.clip()
    c.drawLinearGradient(gradient([(0, rgb(0xFFD7A6)), (1, rgb(0xF98B45))]),
                         start: CGPoint(x: beak.minX, y: beak.maxY), end: CGPoint(x: beak.maxX - 10, y: beak.minY), options: options)
    c.restoreGState()
    // Thin lit edge along the top of each bar.
    c.addPath(mark)
    c.setLineWidth(5)
    c.replacePathWithStrokedPath()
    c.clip()
    c.drawLinearGradient(gradient([(0, rgb(0xFFFFFF, 0.55)), (1, rgb(0xFFFFFF, 0))]),
                         start: CGPoint(x: 512, y: 850), end: CGPoint(x: 512, y: 380), options: options)
    c.restoreGState()

    // Eye
    c.setFillColor(rgb(0x06153F))
    c.fillEllipse(in: CGRect(x: firstBar + 5 * pitch + 20 + offset.x, y: 655 + offset.y, width: 28, height: 28))

    // Rim light on the tile.
    c.saveGState()
    c.addPath(tile)
    c.clip()
    c.addPath(tile)
    c.setLineWidth(6)
    c.replacePathWithStrokedPath()
    c.clip()
    c.drawLinearGradient(gradient([(0, rgb(0xFFFFFF, 0.38)), (0.5, rgb(0xFFFFFF, 0.05)), (1, rgb(0xFFFFFF, 0.1))]),
                         start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: options)
    c.restoreGState()
}

func png(_ pixels: Int) -> Data {
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    draw(in: c)
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

let files = FileManager.default
let set = files.temporaryDirectory.appendingPathComponent("Covey.iconset")
try? files.removeItem(at: set)
try files.createDirectory(at: set, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try png(points * scale).write(to: set.appendingPathComponent(name))
    }
}
try png(1024).write(to: URL(fileURLWithPath: "Resources/Covey.png"))
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", "Resources/Covey.icns"]
try tool.run()
tool.waitUntilExit()
exit(tool.terminationStatus)
