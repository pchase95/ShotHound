import AppKit
import ImageIO
import UniformTypeIdentifiers

enum ExportError: LocalizedError {
    case encodingFailed
    case cannotCreateFolder(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "The image could not be encoded as PNG."
        case .cannotCreateFolder(let path):
            return "Could not create the folder \(path)."
        case .writeFailed(let path):
            return "Could not write the file \(path)."
        }
    }
}

enum ImageExporter {
    /// PNG bytes with DPI metadata = 72 * scale, so Retina captures open at the right point size.
    static func pngData(from image: CGImage, scale: CGFloat) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData,
                                                          UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        let dpi = 72 * max(1, scale)
        let props: [CFString: Any] = [
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi,
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    /// "ShotHound 2026-11-25 at 16.42.07.png"
    static func fileName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "ShotHound \(formatter.string(from: date)).png"
    }

    /// Writes the PNG into `folder` (created if missing). Saving the same capture again
    /// overwrites the same file with the latest markup.
    @discardableResult
    static func save(_ image: CGImage, scale: CGFloat, capturedAt: Date, toFolder folder: URL) throws -> URL {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw ExportError.cannotCreateFolder(folder.path)
        }
        guard let data = pngData(from: image, scale: scale) else {
            throw ExportError.encodingFailed
        }
        let url = folder.appendingPathComponent(fileName(for: capturedAt))
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw ExportError.writeFailed(url.path)
        }
        return url
    }

    /// A URL in `folder` for a capture taken at `date` that does not exist yet:
    /// "ShotHound ... .png", then "ShotHound ... (2).png", and so on.
    static func uniqueURL(in folder: URL, for date: Date) -> URL {
        let base = (fileName(for: date) as NSString).deletingPathExtension
        var url = folder.appendingPathComponent(base + ".png")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base) (\(n)).png")
            n += 1
        }
        return url
    }

    /// Writes the PNG to exactly `url`, creating its folder if missing.
    @discardableResult
    static func save(_ image: CGImage, scale: CGFloat, to url: URL) throws -> URL {
        let folder = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw ExportError.cannotCreateFolder(folder.path)
        }
        guard let data = pngData(from: image, scale: scale) else {
            throw ExportError.encodingFailed
        }
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw ExportError.writeFailed(url.path)
        }
        return url
    }

    /// Puts PNG and TIFF representations of the image on the general pasteboard.
    @MainActor @discardableResult
    static func copyToPasteboard(_ image: CGImage, scale: CGFloat) -> Bool {
        let pb = NSPasteboard.general
        pb.clearContents()

        let png = pngData(from: image, scale: scale)
        let rep = NSBitmapImageRep(cgImage: image)
        let s = max(1, scale)
        rep.size = NSSize(width: CGFloat(image.width) / s, height: CGFloat(image.height) / s)
        let tiff = rep.tiffRepresentation

        var types: [NSPasteboard.PasteboardType] = []
        if png != nil { types.append(.png) }
        if tiff != nil { types.append(.tiff) }
        guard !types.isEmpty else { return false }
        pb.declareTypes(types, owner: nil)

        var ok = false
        if let png, pb.setData(png, forType: .png) { ok = true }
        if let tiff, pb.setData(tiff, forType: .tiff) { ok = true }
        return ok
    }
}
