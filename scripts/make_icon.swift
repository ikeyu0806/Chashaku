// Draws the Chashaku app icon (a 茶杓, the bamboo tea scoop, resting on a mound
// of matcha) and writes every size into the macOS AppIcon set.
//
//   swift scripts/make_icon.swift [output-dir]
//
// The artwork is defined on a 120×120 tile and scaled onto the standard
// macOS 1024 canvas (824 px body, 100 px margin), like Temae's and Sumidemae's.
import AppKit
import CoreGraphics

let outDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "macos/Runner/Assets.xcassets/AppIcon.appiconset"

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha)
}

let paper = color(0xF3EEE4)
let paperEdge = color(0xD9CFBF)
let bamboo = color(0xC49A5E)
let bambooDark = color(0x86633A)
let matcha = color(0x7D9A43)
let matchaDark = color(0x64803A)
let matchaLight = color(0x93AF58)

func render(size: Int) -> Data {
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(size) / 1024
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: 1, y: -1)
    ctx.translateBy(x: 100 * s, y: 100 * s)
    let k = 824 * s / 120
    ctx.scaleBy(x: k, y: k)

    let tile = CGPath(
        roundedRect: CGRect(x: 0, y: 0, width: 120, height: 120),
        cornerWidth: 28, cornerHeight: 28, transform: nil)
    ctx.addPath(tile)
    ctx.setFillColor(paper)
    ctx.fillPath()
    ctx.addPath(tile)
    ctx.setStrokeColor(paperEdge)
    ctx.setLineWidth(max(0.5, 1 / k))
    ctx.strokePath()

    // 抹茶: a soft mound with a lit side.
    func mound(_ left: CGFloat, _ right: CGFloat, _ peak: CGFloat, _ fill: CGColor) {
        let p = CGMutablePath()
        let mid = (left + right) / 2
        p.move(to: CGPoint(x: left, y: 93))
        p.addCurve(
            to: CGPoint(x: mid, y: peak),
            control1: CGPoint(x: left + 14, y: 88), control2: CGPoint(x: mid - 14, y: peak))
        p.addCurve(
            to: CGPoint(x: right, y: 93),
            control1: CGPoint(x: mid + 14, y: peak), control2: CGPoint(x: right - 14, y: 88))
        p.addCurve(
            to: CGPoint(x: left, y: 93),
            control1: CGPoint(x: right - 18, y: 101), control2: CGPoint(x: left + 18, y: 101))
        ctx.addPath(p)
        ctx.setFillColor(fill)
        ctx.fillPath()
    }
    mound(18, 88, 62, matchaDark)
    mound(19, 78, 64, matcha)

    // 茶杓: a bamboo scoop laid across the mound, its bent tip in the powder.
    let scoop = CGMutablePath()
    scoop.move(to: CGPoint(x: 101, y: 21))
    scoop.addLine(to: CGPoint(x: 55, y: 64))
    scoop.addCurve(
        to: CGPoint(x: 40, y: 66),
        control1: CGPoint(x: 49, y: 70), control2: CGPoint(x: 43, y: 71))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.addPath(scoop)
    ctx.setStrokeColor(bambooDark)
    ctx.setLineWidth(8)
    ctx.strokePath()
    ctx.addPath(scoop)
    ctx.setStrokeColor(bamboo)
    ctx.setLineWidth(6.2)
    ctx.strokePath()

    // 節: the knot halfway down the handle.
    ctx.move(to: CGPoint(x: 77.2, y: 39))
    ctx.addLine(to: CGPoint(x: 81.8, y: 43.8))
    ctx.setStrokeColor(bambooDark)
    ctx.setLineWidth(2)
    ctx.strokePath()

    // A pinch of matcha on the tip.
    ctx.setFillColor(matchaLight)
    ctx.fillEllipse(in: CGRect(x: 36, y: 58.5, width: 15, height: 8))

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 64, 128, 256, 512, 1024] {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent("app_icon_\(size).png")
    try! render(size: size).write(to: url)
    print("wrote \(url.path)")
}
