// make_icon.swift
// Generates the ShotHound app icon as an .iconset directory of PNGs.
// Usage: make_icon <output.iconset dir> <source.png>
// Then: iconutil -c icns <output.iconset> -o AppIcon.icns
//
// Design (1024-unit master canvas, origin bottom-left):
//   - rounded-square plate showing a crop of the Stupid Dog Games banner (Resources/IconSource.png)
//   - everything outside a selection box is dimmed, like a screenshot drag in progress
//   - the selection box sits around the dog mascot's head with a dashed outline and
//     white crop-corner brackets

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

/// Region of the source banner (pixels, top-left origin) shown on the plate. It may extend past
/// the banner's edges; the missing area is filled with the banner's background color.
let plateCrop = CGRect(x: -35, y: 75, width: 540, height: 540)
/// Region of the source banner (pixels, top-left origin) inside the selection box: the dog's head.
let headCrop = CGRect(x: 50, y: 212, width: 378, height: 266)

func loadSource(_ path: String) -> CGImage {
    let url = URL(fileURLWithPath: path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fail("cannot read source image \(path)")
    }
    return image
}

/// Color of the source's pixel at (2, 2) near the top-left corner, used to fill area outside the banner.
func backgroundColor(of image: CGImage) -> CGColor {
    var px = [UInt8](repeating: 0, count: 4)
    let info = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                              space: sRGBSpace(), bitmapInfo: info) else { return srgb(0.98, 0.97, 0.94) }
    ctx.draw(image, in: CGRect(x: -2, y: -CGFloat(image.height) + 1 + 2, width: CGFloat(image.width), height: CGFloat(image.height)))
    return srgb(CGFloat(px[0]) / 255, CGFloat(px[1]) / 255, CGFloat(px[2]) / 255)
}

// MARK: - Drawing

/// Draws the icon on a 1024 x 1024 unit canvas (origin bottom-left).
/// The caller scales the CTM so that 1024 units map to the output pixel size.
func drawIcon(in ctx: CGContext, source: CGImage, background: CGColor) {
    let plateRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let plateRadius: CGFloat = 185
    let platePath = CGPath(roundedRect: plateRect, cornerWidth: plateRadius, cornerHeight: plateRadius, transform: nil)

    // Maps a source-pixel rect (top-left origin) onto the canvas.
    let k = plateRect.width / plateCrop.width
    func toCanvas(_ r: CGRect) -> CGRect {
        CGRect(x: plateRect.minX + (r.minX - plateCrop.minX) * k,
               y: plateRect.maxY - (r.maxY - plateCrop.minY) * k,
               width: r.width * k, height: r.height * k)
    }

    // 1. Plate shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: srgb(0, 0, 0, 0.30))
    ctx.addPath(platePath)
    ctx.setFillColor(background)
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Banner crop on the plate.
    let marquee = toCanvas(headCrop)
    ctx.saveGState()
    ctx.addPath(platePath)
    ctx.clip()
    ctx.setFillColor(background)
    ctx.fill(plateRect)
    ctx.interpolationQuality = .high
    ctx.draw(source, in: toCanvas(CGRect(x: 0, y: 0, width: source.width, height: source.height)))

    // 3. Dim everything outside the selection.
    ctx.addPath(platePath)
    ctx.addRect(marquee)
    ctx.setFillColor(srgb(0.05, 0.07, 0.15, 0.55))
    ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()

    // 4. Selection outline.
    ctx.saveGState()
    ctx.setStrokeColor(srgb(1, 1, 1, 0.9))
    ctx.setLineWidth(8)
    ctx.setLineDash(phase: 0, lengths: [26, 18])
    ctx.stroke(marquee)
    ctx.restoreGState()

    // 5. Corner brackets with a soft shadow so they read on light areas too.
    let arm: CGFloat = 92
    let (minX, maxX, minY, maxY) = (marquee.minX, marquee.maxX, marquee.minY, marquee.maxY)
    let brackets: [[CGPoint]] = [
        [CGPoint(x: minX, y: maxY - arm), CGPoint(x: minX, y: maxY), CGPoint(x: minX + arm, y: maxY)],
        [CGPoint(x: maxX - arm, y: maxY), CGPoint(x: maxX, y: maxY), CGPoint(x: maxX, y: maxY - arm)],
        [CGPoint(x: maxX, y: minY + arm), CGPoint(x: maxX, y: minY), CGPoint(x: maxX - arm, y: minY)],
        [CGPoint(x: minX + arm, y: minY), CGPoint(x: minX, y: minY), CGPoint(x: minX, y: minY + arm)],
    ]
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: srgb(0, 0, 0, 0.45))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setStrokeColor(srgb(1, 1, 1, 1))
    ctx.setLineWidth(30)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for bracket in brackets {
        ctx.beginPath()
        ctx.addLines(between: bracket)
        ctx.strokePath()
    }
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // 6. Inner highlight on the plate edge.
    let insetRect = plateRect.insetBy(dx: 3, dy: 3)
    ctx.addPath(CGPath(roundedRect: insetRect, cornerWidth: plateRadius - 3, cornerHeight: plateRadius - 3, transform: nil))
    ctx.setStrokeColor(srgb(1, 1, 1, 0.12))
    ctx.setLineWidth(6)
    ctx.strokePath()
}

// MARK: - Rendering and output

func renderIcon(pixelSize s: Int, source: CGImage, background: CGColor) -> CGImage {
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
    drawIcon(in: ctx, source: source, background: background)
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
    fail("usage: make_icon <output.iconset dir> <source.png>")
}
let source = loadSource(args[2])
let background = backgroundColor(of: source)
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
    uniqueKeysWithValues: [16, 32, 64, 128, 256, 512, 1024].map { ($0, renderIcon(pixelSize: $0, source: source, background: background)) }
)
for output in outputs {
    guard let image = rendered[output.size] else { fail("missing render for \(output.size)px") }
    writePNG(image, to: outputDir.appendingPathComponent(output.name))
}
print("make_icon: wrote \(outputs.count) PNGs to \(outputDir.path)")
