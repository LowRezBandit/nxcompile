import AppKit
import CryptoKit
import Foundation
import ImageIO
import OSLog

/// Asynchronously downscales and caches game icon thumbnails in `~/Library/Caches/nxCompile/icons/`
/// keyed by source `iconURL` path, modification timestamp, and target pixel size.
actor IconThumbnailCache {
    static let shared = IconThumbnailCache()
    private static let logger = Logger(subsystem: "com.nxcompile.app", category: "IconThumbnailCache")

    private let memoryCache = NSCache<NSString, NSImage>()
    private let cacheDirectory: URL?

    init(cacheDirectory: URL? = nil) {
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            self.cacheDirectory = caches.appendingPathComponent("nxCompile/icons", isDirectory: true)
        } else {
            self.cacheDirectory = nil
        }
        memoryCache.countLimit = 400
    }

    static func cacheKey(for url: URL, modTime: TimeInterval, maxPixelSize: Int) -> String {
        let digest = SHA256.hash(data: Data(url.standardizedFileURL.path.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let mtimeMillis = Int64((modTime * 1000.0).rounded())
        return "\(hex)_\(mtimeMillis)_\(maxPixelSize)"
    }

    func thumbnail(for url: URL, maxPixelSize: Int) async -> NSImage? {
        let modTime = sourceModTime(for: url)
        let key = Self.cacheKey(for: url, modTime: modTime, maxPixelSize: maxPixelSize)
        if let inMemory = memoryCache.object(forKey: key as NSString) {
            return inMemory
        }

        if let diskURL = cacheFileURL(forKey: key),
           let diskImage = NSImage(contentsOf: diskURL)
        {
            memoryCache.setObject(diskImage, forKey: key as NSString)
            return diskImage
        }

        guard let rendered = Self.renderThumbnail(from: url, maxPixelSize: maxPixelSize) else {
            return nil
        }

        memoryCache.setObject(rendered.image, forKey: key as NSString)
        if let diskURL = cacheFileURL(forKey: key), let pngData = rendered.pngData {
            writeCacheFile(pngData, to: diskURL)
        }
        return rendered.image
    }

    private func sourceModTime(for url: URL) -> TimeInterval {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
    }

    private func cacheFileURL(forKey key: String) -> URL? {
        guard let dir = cacheDirectory else { return nil }
        return dir.appendingPathComponent("\(key).png")
    }

    private func writeCacheFile(_ data: Data, to fileURL: URL) {
        let fm = FileManager.default
        let dir = fileURL.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            Self.logger.error("Failed to write icon thumbnail cache: \(error.localizedDescription)")
        }
    }

    private static func renderThumbnail(from url: URL, maxPixelSize: Int) -> (image: NSImage, pngData: Data?)? {
        let cgImage: CGImage? = {
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                ]
                if let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                    return thumb
                }
            }
            guard let fallback = NSImage(contentsOf: url) else { return nil }
            var rect = NSRect(origin: .zero, size: fallback.size)
            return fallback.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        }()

        guard let cgImage else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        let pngData = rep.representation(using: .png, properties: [:])
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        return (image, pngData)
    }
}
