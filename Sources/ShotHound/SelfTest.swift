import AppKit
import ImageIO

/// Headless check of the flatten + save path used by the editor. No window server,
/// pasteboard, or permissions required. Run with `ShotHound --selftest`.
enum SelfTest {
    private struct Failure: Error { let reason: String }

    @MainActor static func run() -> Int32 {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShotHoundSelfTest-\(UUID().uuidString)")
        let result: Result<URL, Failure>
        do {
            result = .success(try check(in: dir))
        } catch let f as Failure {
            result = .failure(f)
        } catch {
            result = .failure(Failure(reason: error.localizedDescription))
        }
        let removed = (try? FileManager.default.removeItem(at: dir)) != nil

        switch result {
        case .success(let url):
            if removed {
                print("PASS: flatten/save produced 400x300 PNG at 144 dpi with red strokes and white background")
            } else {
                print("PASS: \(url.path)")
            }
            return 0
        case .failure(let f):
            print("FAIL: \(f.reason)")
            return 1
        }
    }

    private static func check(in dir: URL) throws -> URL {
        let w = 400, h = 300
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB) else {
            throw Failure(reason: "no sRGB color space")
        }
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        // 1. Synthetic white source image.
        guard let srcCtx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                     bytesPerRow: 0, space: srgb, bitmapInfo: bitmapInfo) else {
            throw Failure(reason: "could not create source context")
        }
        srcCtx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        srcCtx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        guard let srcImage = srcCtx.makeImage() else {
            throw Failure(reason: "could not create source image")
        }
        let captured = CapturedImage(cgImage: srcImage, scale: 2)

        // 2. Strokes: straight multi-point line, curve, single-point dot.
        let strokes = [
            Stroke(points: [CGPoint(x: 50, y: 150), CGPoint(x: 200, y: 150), CGPoint(x: 350, y: 150)],
                   color: .penRed, lineWidth: 12),
            Stroke(points: [CGPoint(x: 60, y: 40), CGPoint(x: 120, y: 80), CGPoint(x: 180, y: 60)],
                   color: .penRed, lineWidth: 8),
            Stroke(points: [CGPoint(x: 300, y: 250)], color: .penRed, lineWidth: 14),
        ]

        // 3. Flatten (same code path as the editor).
        guard let flat = AnnotationRenderer.flatten(image: captured, strokes: strokes) else {
            throw Failure(reason: "flatten returned nil")
        }
        guard flat.width == w, flat.height == h else {
            throw Failure(reason: "flattened size \(flat.width)x\(flat.height), expected \(w)x\(h)")
        }

        // 4. Save (same code path as the editor), into a folder that does not exist yet.
        let url = try ImageExporter.save(flat, scale: captured.scale,
                                         capturedAt: captured.capturedAt, toFolder: dir)

        // 5. Filename pattern.
        let name = url.lastPathComponent
        let pattern = #"^ShotHound \d{4}-\d{2}-\d{2} at \d{2}\.\d{2}\.\d{2}\.png$"#
        guard name.range(of: pattern, options: .regularExpression) != nil else {
            throw Failure(reason: "unexpected filename \"\(name)\"")
        }

        // 6. Reload, check size and DPI.
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let loaded = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw Failure(reason: "could not reload saved PNG")
        }
        guard loaded.width == w, loaded.height == h else {
            throw Failure(reason: "saved size \(loaded.width)x\(loaded.height), expected \(w)x\(h)")
        }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let dpi = (props?[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue ?? 0
        guard abs(dpi - 144) < 1 else {
            throw Failure(reason: "DPI is \(dpi), expected 144")
        }
        // Also verify the app's loader derives scale 2 from it.
        guard let reloaded = CapturedImage.load(contentsOf: url, fallbackScale: 1), reloaded.scale == 2 else {
            throw Failure(reason: "CapturedImage.load did not derive scale 2 from 144 dpi")
        }

        // 7. Sample pixels from a context whose memory we own.
        let bytesPerRow = w * 4
        var buffer = [UInt8](repeating: 0, count: bytesPerRow * h)
        let drew: Bool = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: bytesPerRow, space: srgb, bitmapInfo: bitmapInfo) else {
                return false
            }
            ctx.interpolationQuality = .none
            ctx.draw(loaded, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drew else { throw Failure(reason: "could not create sampling context") }

        func pixel(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
            let o = (h - 1 - y) * bytesPerRow + x * 4
            return (Int(buffer[o]), Int(buffer[o + 1]), Int(buffer[o + 2]), Int(buffer[o + 3]))
        }
        func requireRed(_ x: Int, _ y: Int, _ label: String) throws {
            let p = pixel(x, y)
            guard p.r > 200, p.g < 90, p.b < 90 else {
                throw Failure(reason: "\(label) pixel (\(x),\(y)) is rgba(\(p.r),\(p.g),\(p.b),\(p.a)), expected red")
            }
        }
        try requireRed(200, 150, "line")
        try requireRed(300, 250, "dot")
        let bg = pixel(20, 280)
        guard bg.r > 240, bg.g > 240, bg.b > 240 else {
            throw Failure(reason: "background pixel (20,280) is rgba(\(bg.r),\(bg.g),\(bg.b),\(bg.a)), expected white")
        }
        return url
    }
}
