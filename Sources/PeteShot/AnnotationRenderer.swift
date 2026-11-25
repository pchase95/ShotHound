import AppKit

/// The single stroke-drawing routine, shared by the live canvas and the export path,
/// so what the user sees on screen is exactly what gets saved.
enum AnnotationRenderer {
    /// Draws strokes into `context` whose user space is already image-pixel space
    /// (origin bottom-left). Caller sets CTM and clip. Used by BOTH canvas and flatten.
    static func draw(_ strokes: [Stroke], in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }

        for stroke in strokes {
            let pts = stroke.points
            guard !pts.isEmpty else { continue }

            let color = stroke.color.cgColor
            context.setStrokeColor(color)
            context.setFillColor(color)
            context.setLineWidth(stroke.lineWidth)
            context.setLineCap(.round)
            context.setLineJoin(.round)

            switch pts.count {
            case 1:
                let d = stroke.lineWidth
                let p = pts[0]
                context.fillEllipse(in: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d))
            case 2:
                context.beginPath()
                context.move(to: pts[0])
                context.addLine(to: pts[1])
                context.strokePath()
            default:
                context.beginPath()
                context.move(to: pts[0])
                context.addLine(to: mid(pts[0], pts[1]))
                for i in 1..<(pts.count - 1) {
                    context.addQuadCurve(to: mid(pts[i], pts[i + 1]), control: pts[i])
                }
                context.addLine(to: pts[pts.count - 1])
                context.strokePath()
            }
        }
    }

    /// Image + strokes at exactly cgImage.width x cgImage.height pixels.
    static func flatten(image: CapturedImage, strokes: [Stroke]) -> CGImage? {
        let source = image.cgImage
        let w = source.width
        let h = source.height
        guard w > 0, h > 0 else { return nil }

        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        var space = srgb
        if let cs = source.colorSpace, cs.model == .rgb {
            space = cs
        }

        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space, bitmapInfo: bitmapInfo)
                ?? CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                             bytesPerRow: 0, space: srgb, bitmapInfo: bitmapInfo)
        else { return nil }

        ctx.interpolationQuality = .none
        ctx.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))
        draw(strokes, in: ctx)
        return ctx.makeImage()
    }

    private static func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
}
