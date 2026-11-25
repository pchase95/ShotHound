// make_icon.swift
// Generates the PeteShot app icon as an .iconset directory of PNGs.
// Usage: make_icon <output.iconset dir>
// Then: iconutil -c icns <output.iconset> -o AppIcon.icns
//
// Design (1024-unit master canvas, origin bottom-left):
//   - dark navy rounded-square plate with a soft drop shadow
//   - translucent selection marquee with a dashed outline and white crop-corner brackets
//   - a red hand-drawn three-stroke arrow on top

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Helpers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("make_icon: \(message)\n".utf8))
    exit(1)
}

func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func hex(_ value: UInt32, alpha: CGFloat = 1) -> CGColor {
    let r = CGFloat((value >> 16) & 0xFF) / 255
    let g = CGFloat((value >> 8) & 0xFF) / 255
    let b = CGFloat(value & 0xFF) / 255
    return srgb(r, g, b, alpha)
}

func sRGBSpace() -> CGColorSpace {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { fail("cannot create sRGB color space") }
    return space
}

// MARK: - Drawing

/// Draws the icon on a 1024 x 1024 unit canvas (origin bottom-left).
/// The caller scales the CTM so that 1024 units map to the output pixel size.
func drawIcon(in ctx: CGContext) {
    let plateRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let plateRadius: CGFloat = 185
    let platePath = CGPath(roundedRect: plateRect, cornerWidth: plateRadius, cornerHeight: plateRadius, transform: nil)

    // 1. Plate: shadow pass.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: srgb(0, 0, 0, 0.30))
    ctx.addPath(platePath)
    ctx.setFillColor(hex(0x131A36))
    ctx.fillPath()
    ctx.restoreGState()

    // 1b. Plate: vertical gradient fill (top #34478A -> bottom #131A36).
    ctx.saveGState()
    ctx.addPath(platePath)
    ctx.clip()
    let gradientColors = [hex(0x34478A), hex(0x131A36)] as CFArray
    if let gradient = CGGradient(colorsSpace: sRGBSpace(), colors: gradientColors, locations: [0, 1]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: 512, y: plateRect.maxY),
            end: CGPoint(x: 512, y: plateRect.minY),
            options: []
        )
    } else {
        ctx.setFillColor(hex(0x1E2A58))
        ctx.fill(plateRect)
    }
    ctx.restoreGState()

    // 1c. Inner highlight.
    let insetRect = plateRect.insetBy(dx: 3, dy: 3)
    let insetPath = CGPath(roundedRect: insetRect, cornerWidth: plateRadius - 3, cornerHeight: plateRadius - 3, transform: nil)
    ctx.saveGState()
    ctx.addPath(insetPath)
    ctx.setStrokeColor(srgb(1, 1, 1, 0.10))
    ctx.setLineWidth(6)
    ctx.strokePath()
    ctx.restoreGState()

    // 2. Selection marquee.
    let marquee = CGRect(x: 262, y: 292, width: 500, height: 400)
    ctx.saveGState()
    ctx.setFillColor(srgb(1, 1, 1, 0.07))
    ctx.fill(marquee)
    ctx.setStrokeColor(srgb(1, 1, 1, 0.45))
    ctx.setLineWidth(10)
    ctx.setLineCap(.butt)
    ctx.setLineDash(phase: 0, lengths: [28, 22])
    ctx.stroke(marquee)
    ctx.restoreGState()

    // 2b. Corner brackets.
    let arm: CGFloat = 96
    let (minX, maxX, minY, maxY) = (marquee.minX, marquee.maxX, marquee.minY, marquee.maxY)
    let brackets: [[CGPoint]] = [
        // top-left
        [CGPoint(x: minX, y: maxY - arm), CGPoint(x: minX, y: maxY), CGPoint(x: minX + arm, y: maxY)],
        // top-right
        [CGPoint(x: maxX - arm, y: maxY), CGPoint(x: maxX, y: maxY), CGPoint(x: maxX, y: maxY - arm)],
        // bottom-right
        [CGPoint(x: maxX, y: minY + arm), CGPoint(x: maxX, y: minY), CGPoint(x: maxX - arm, y: minY)],
        // bottom-left
        [CGPoint(x: minX + arm, y: minY), CGPoint(x: minX, y: minY), CGPoint(x: minX, y: minY + arm)],
    ]
    ctx.saveGState()
    ctx.setStrokeColor(srgb(1, 1, 1, 1))
    ctx.setLineWidth(34)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for bracket in brackets {
        ctx.beginPath()
        ctx.addLines(between: bracket)
        ctx.strokePath()
    }
    ctx.restoreGState()

    // 3. Red pen arrow: three separate strokes drawn in one transparency layer so the
    // shadow is cast once by the combined shape (no shadow from one stroke on another).
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: srgb(0, 0, 0, 0.35))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setStrokeColor(hex(0xFF3B30))
    ctx.setLineWidth(46)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    let tip = CGPoint(x: 706, y: 640)
    // Shaft: a slightly wobbly diagonal.
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 318, y: 366))
    ctx.addCurve(to: tip, control1: CGPoint(x: 430, y: 372), control2: CGPoint(x: 540, y: 548))
    ctx.strokePath()
    // Head stroke A.
    ctx.beginPath()
    ctx.move(to: tip)
    ctx.addLine(to: CGPoint(x: 578, y: 652))
    ctx.strokePath()
    // Head stroke B.
    ctx.beginPath()
    ctx.move(to: tip)
    ctx.addLine(to: CGPoint(x: 690, y: 512))
    ctx.strokePath()

    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

// MARK: - Rendering and output

func renderIcon(pixelSize s: Int) -> CGImage {
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: s,
        height: s,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: sRGBSpace(),
        bitmapInfo: bitmapInfo
    ) else {
        fail("cannot create \(s)x\(s) bitmap context")
    }
    ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    let factor = CGFloat(s) / 1024
    ctx.scaleBy(x: factor, y: factor)
    drawIcon(in: ctx)
    guard let image = ctx.makeImage() else { fail("cannot make image at \(s)px") }
    return image
}

func writePNG(_ image: CGImage, to url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fail("cannot create PNG destination at \(url.path)")
    }
    let props: [CFString: Any] = [
        kCGImagePropertyDPIWidth: 72,
        kCGImagePropertyDPIHeight: 72,
    ]
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { fail("cannot write PNG \(url.path)") }
}

// MARK: - Main

let args = CommandLine.arguments
guard args.count == 2 else {
    fail("usage: make_icon <output.iconset dir>")
}
let outputDir = URL(fileURLWithPath: args[1], isDirectory: true)
do {
    try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
} catch {
    fail("cannot create \(outputDir.path): \(error.localizedDescription)")
}

let outputs: [(name: String, size: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

let rendered: [Int: CGImage] = Dictionary(
    uniqueKeysWithValues: [16, 32, 64, 128, 256, 512, 1024].map { ($0, renderIcon(pixelSize: $0)) }
)
for output in outputs {
    guard let image = rendered[output.size] else { fail("missing render for \(output.size)px") }
    writePNG(image, to: outputDir.appendingPathComponent(output.name))
}
print("make_icon: wrote \(outputs.count) PNGs to \(outputDir.path)")
