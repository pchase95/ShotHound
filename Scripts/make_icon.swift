// make_icon.swift
// Generates the ShotHound app icon as an .iconset directory of PNGs.
// Usage: make_icon <output.iconset dir> <mascot.png>
// Then: iconutil -c icns <output.iconset> -o AppIcon.icns
//
// Design (1024-unit master canvas, origin bottom-left):
//   - rounded-square plate with the brand yellow-to-orange gradient
//   - near-black screenshot crop-corner brackets
//   - the Stupid Dog Games mascot (head and bandana only, Resources/Mascot.png, a
//     transparent cutout made by Scripts/mascot/) with a white sticker outline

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

// MARK: - Source image

func loadSource(_ path: String) -> CGImage {
    let url = URL(fileURLWithPath: path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fail("cannot read source image \(path)")
    }
    return image
}

struct Palette {
    let plateTop: CGColor, plateBottom: CGColor, bracket: CGColor
}

/// Brand yellow plate (from the Stupid Dog Games banner) with near-black brackets.
func palette() -> Palette {
    Palette(plateTop: hex(0xFFC72C), plateBottom: hex(0xF08A00), bracket: hex(0x1A1A1A))
}

// MARK: - Drawing

/// Draws the icon on a 1024 x 1024 unit canvas (origin bottom-left).
/// The caller scales the CTM so that 1024 units map to the output pixel size.
func drawIcon(in ctx: CGContext, mascot: CGImage) {
    let colors = palette()
    let plateRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let plateRadius: CGFloat = 185
    let platePath = CGPath(roundedRect: plateRect, cornerWidth: plateRadius, cornerHeight: plateRadius, transform: nil)

    // 1. Plate with shadow, then gradient.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: srgb(0, 0, 0, 0.30))
    ctx.addPath(platePath)
    ctx.setFillColor(colors.plateBottom)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(platePath)
    ctx.clip()
    if let gradient = CGGradient(colorsSpace: sRGBSpace(), colors: [colors.plateTop, colors.plateBottom] as CFArray, locations: [0, 1]) {
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: plateRect.maxY), end: CGPoint(x: 512, y: plateRect.minY), options: [])
    }
    ctx.restoreGState()

    // 2. Crop-corner brackets framing the mascot.
    let frame = plateRect.insetBy(dx: 92, dy: 92)
    let arm: CGFloat = 120
    let (minX, maxX, minY, maxY) = (frame.minX, frame.maxX, frame.minY, frame.maxY)
    let brackets: [[CGPoint]] = [
        [CGPoint(x: minX, y: maxY - arm), CGPoint(x: minX, y: maxY), CGPoint(x: minX + arm, y: maxY)],
        [CGPoint(x: maxX - arm, y: maxY), CGPoint(x: maxX, y: maxY), CGPoint(x: maxX, y: maxY - arm)],
        [CGPoint(x: maxX, y: minY + arm), CGPoint(x: maxX, y: minY), CGPoint(x: maxX - arm, y: minY)],
        [CGPoint(x: minX + arm, y: minY), CGPoint(x: minX, y: minY), CGPoint(x: minX, y: minY + arm)],
    ]
    ctx.saveGState()
    ctx.setStrokeColor(colors.bracket)
    ctx.setLineWidth(36)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for bracket in brackets {
        ctx.beginPath()
        ctx.addLines(between: bracket)
        ctx.strokePath()
    }
    ctx.restoreGState()

    // 3. Mascot, fitted inside the brackets.
    let box = frame.insetBy(dx: 46, dy: 46)
    let aspect = CGFloat(mascot.width) / CGFloat(mascot.height)
    var size = CGSize(width: box.width, height: box.width / aspect)
    if size.height > box.height { size = CGSize(width: box.height * aspect, height: box.height) }
    let dogRect = CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height)

    // Sticker outline: the mascot's silhouette stamped in white around a ring of offsets,
    // drawn in one transparency layer so a single soft shadow falls under the whole sticker.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 22, color: srgb(0, 0, 0, 0.40))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    let outline: CGFloat = 16
    for i in 0..<32 {
        let t = CGFloat(i) / 32 * 2 * .pi
        let r = dogRect.offsetBy(dx: cos(t) * outline, dy: sin(t) * outline)
        ctx.saveGState()
        ctx.clip(to: r, mask: mascot)
        ctx.setFillColor(srgb(1, 1, 1))
        ctx.fill(r)
        ctx.restoreGState()
    }
    ctx.interpolationQuality = .high
    ctx.draw(mascot, in: dogRect)
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // 4. Inner highlight on the plate edge.
    let insetRect = plateRect.insetBy(dx: 3, dy: 3)
    ctx.addPath(CGPath(roundedRect: insetRect, cornerWidth: plateRadius - 3, cornerHeight: plateRadius - 3, transform: nil))
    ctx.setStrokeColor(srgb(1, 1, 1, 0.12))
    ctx.setLineWidth(6)
    ctx.strokePath()
}

// MARK: - Rendering and output

func renderIcon(pixelSize s: Int, mascot: CGImage) -> CGImage {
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
    drawIcon(in: ctx, mascot: mascot)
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
guard args.count == 3 else {
    fail("usage: make_icon <output.iconset dir> <mascot.png>")
}
let mascot = loadSource(args[2])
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
    uniqueKeysWithValues: [16, 32, 64, 128, 256, 512, 1024].map { ($0, renderIcon(pixelSize: $0, mascot: mascot)) }
)
for output in outputs {
    guard let image = rendered[output.size] else { fail("missing render for \(output.size)px") }
    writePNG(image, to: outputDir.appendingPathComponent(output.name))
}
print("make_icon: wrote \(outputs.count) PNGs to \(outputDir.path)")
