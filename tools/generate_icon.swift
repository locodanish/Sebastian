import AppKit
import CoreGraphics
import Foundation

let size = 1024
guard CommandLine.arguments.count == 2,
      let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ) else {
    fatalError("Usage: generate_icon.swift <output.png>")
}

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    NSColor(calibratedRed: red, green: green, blue: blue, alpha: alpha).cgColor
}

func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func fillGradient(_ path: CGPath, _ top: CGColor, _ bottom: CGColor) {
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [top, bottom] as CFArray,
        locations: [0, 1]
    )!
    context.saveGState()
    context.addPath(path)
    context.clip()
    context.drawLinearGradient(
        gradient,
        start: CGPoint(x: size, y: size),
        end: CGPoint(x: 0, y: 0),
        options: []
    )
    context.restoreGState()
}

let canvas = CGRect(x: 48, y: 48, width: 928, height: 928)
let background = roundedRect(canvas, radius: 210)
fillGradient(background, color(0.12, 0.30, 0.27), color(0.055, 0.105, 0.14))

let terminal = roundedRect(CGRect(x: 154, y: 194, width: 716, height: 636), radius: 86)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -18), blur: 40, color: color(0, 0, 0, 0.32))
fillGradient(terminal, color(0.15, 0.25, 0.27), color(0.075, 0.13, 0.16))
context.restoreGState()
context.addPath(terminal)
context.setStrokeColor(color(0.48, 0.73, 0.55, 0.48))
context.setLineWidth(4)
context.strokePath()

context.move(to: CGPoint(x: 154, y: 686))
context.addLine(to: CGPoint(x: 870, y: 686))
context.setStrokeColor(color(0.82, 0.94, 0.88, 0.12))
context.setLineWidth(3)
context.strokePath()

for (index, dotColor) in [
    color(0.97, 0.66, 0.47, 0.88),
    color(0.96, 0.84, 0.48, 0.88),
    color(0.57, 0.86, 0.59, 0.88)
].enumerated() {
    context.setFillColor(dotColor)
    context.fillEllipse(in: CGRect(x: 218 + index * 42, y: 730, width: 22, height: 22))
}

let accent = color(0.68, 0.96, 0.61)
context.setStrokeColor(accent)
context.setLineWidth(38)
context.setLineCap(.round)
context.setLineJoin(.round)
context.move(to: CGPoint(x: 388, y: 510))
context.addLine(to: CGPoint(x: 474, y: 445))
context.addLine(to: CGPoint(x: 388, y: 380))
context.strokePath()

context.move(to: CGPoint(x: 526, y: 380))
context.addLine(to: CGPoint(x: 640, y: 380))
context.strokePath()

let sparkle = CGMutablePath()
sparkle.move(to: CGPoint(x: 703, y: 574))
sparkle.addLine(to: CGPoint(x: 703, y: 658))
sparkle.move(to: CGPoint(x: 661, y: 616))
sparkle.addLine(to: CGPoint(x: 745, y: 616))
context.addPath(sparkle)
context.setStrokeColor(color(0.80, 0.91, 1))
context.setLineWidth(13)
context.setLineCap(.round)
context.strokePath()

guard let image = context.makeImage() else {
    fatalError("Could not render app icon.")
}
let bitmap = NSBitmapImageRep(cgImage: image)
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Could not encode app icon.")
}
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
