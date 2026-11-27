import AppKit
import ImageIO

/// An (extended) sRGB color. Components are 0...1 for sRGB colors and may fall
/// outside that range for wide-gamut (Display P3) colors. Value type so strokes stay Sendable.
struct RGBAColor: Sendable, Equatable {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
    var alpha: CGFloat

    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// Converts any NSColor to extended-sRGB components, so vivid P3 colors from the
    /// color panel are not clamped. Falls back to `penRed` for colors that cannot be
    /// converted (for example pattern colors).
    init(nsColor: NSColor) {
        if let c = nsColor.usingColorSpace(.extendedSRGB) {
            self.init(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent, alpha: c.alphaComponent)
        } else {
            self = .penRed
        }
    }

    static let penRed = RGBAColor(red: 1.0, green: 0.12, blue: 0.10, alpha: 1.0)

    private var isStandardGamut: Bool {
        [red, green, blue].allSatisfy { $0 >= 0 && $0 <= 1 }
    }

    var cgColor: CGColor {
        if !isStandardGamut,
           let space = CGColorSpace(name: CGColorSpace.extendedSRGB),
           let color = CGColor(colorSpace: space, components: [red, green, blue, alpha]) {
            return color
        }
        return CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    var nsColor: NSColor {
        if !isStandardGamut {
            var comps: [CGFloat] = [red, green, blue, alpha]
            return NSColor(colorSpace: .extendedSRGB, components: &comps, count: 4)
        }
        return NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

/// One freehand ink stroke. Points are in IMAGE PIXEL coordinates, origin bottom-left, y up.
struct Stroke: Sendable, Equatable {
    var points: [CGPoint]
    var color: RGBAColor
    var lineWidth: CGFloat

    init(points: [CGPoint], color: RGBAColor, lineWidth: CGFloat) {
        self.points = points
        self.color = color
        self.lineWidth = lineWidth
    }
}

/// A captured screenshot. Main-actor use only.
struct CapturedImage {
    let cgImage: CGImage
    /// Pixels per point, always >= 1.
    let scale: CGFloat
    let capturedAt: Date

    init(cgImage: CGImage, scale: CGFloat, capturedAt: Date = Date()) {
        self.cgImage = cgImage
        self.scale = scale.isFinite ? max(1, scale) : 1
        self.capturedAt = capturedAt
    }

    var pixelSize: CGSize {
        CGSize(width: cgImage.width, height: cgImage.height)
    }

    var pointSize: CGSize {
        CGSize(width: CGFloat(cgImage.width) / scale, height: CGFloat(cgImage.height) / scale)
    }

    /// Loads and fully decodes an image file so the file can be deleted right afterwards.
    /// The scale is derived from the PNG DPI metadata (144 dpi -> 2), else `fallbackScale`.
    static func load(contentsOf url: URL, fallbackScale: CGFloat) -> CapturedImage? {
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, options) else { return nil }

        var scale = max(1, fallbackScale.isFinite ? fallbackScale : 1)
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let dpi = (props[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue,
           dpi >= 72 {
            scale = max(1, CGFloat((dpi / 72).rounded()))
        }
        return CapturedImage(cgImage: image, scale: scale)
    }
}
