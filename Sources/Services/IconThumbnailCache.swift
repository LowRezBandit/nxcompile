import AppKit
import CryptoKit
import Foundation
import ImageIO
import OSLog

/// Asynchronously downscales and caches game icon thumbnails in `~/Library/Caches/nxCompile/icons/`
/// keyed by source `iconURL` path, modification timestamp, and target pixel size.
@MainActor
final class IconThumbnailCache {
    static let shared = IconThumbnailCache()
    private nonisolated static let logger = Logger(subsystem: "com.nxcompile.app", category: "IconThumbnailCache")

    private let memoryCache = NSCache<NSString, NSImage>()
    private let fastMemoryCache = NSCache<NSString, NSImage>()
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
        fastMemoryCache.countLimit = 400
    }

    private nonisolated static func fastKey(for url: URL, maxPixelSize: Int) -> String {
        "\(url.standardizedFileURL.path)_\(maxPixelSize)"
    }

    func cachedThumbnail(for url: URL, maxPixelSize: Int) -> NSImage? {
        fastMemoryCache.object(forKey: Self.fastKey(for: url, maxPixelSize: maxPixelSize) as NSString)
    }

    nonisolated static func cacheKey(for url: URL, modTime: TimeInterval, maxPixelSize: Int) -> String {
        let digest = SHA256.hash(data: Data(url.standardizedFileURL.path.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let mtimeMillis = Int64((modTime * 1000.0).rounded())
        return "\(hex)_\(mtimeMillis)_\(maxPixelSize)"
    }

    func thumbnail(for url: URL, maxPixelSize: Int) async -> NSImage? {
        let cacheDirectory = cacheDirectory
        let key: String = await Task.detached(priority: .utility) {
            let modTime = Self.sourceModTime(for: url)
            return Self.cacheKey(for: url, modTime: modTime, maxPixelSize: maxPixelSize)
        }.value

        if let inMemory = memoryCache.object(forKey: key as NSString) {
            fastMemoryCache.setObject(inMemory, forKey: Self.fastKey(for: url, maxPixelSize: maxPixelSize) as NSString)
            return inMemory
        }

        let loadedCGImage: CGImage? = await Task.detached(priority: .utility) {
            if let diskURL = Self.cacheFileURL(forKey: key, in: cacheDirectory),
               let source = CGImageSourceCreateWithURL(diskURL as CFURL, nil),
               let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
            {
                return cgImage
            }

            guard let rendered = Self.renderThumbnail(from: url, maxPixelSize: maxPixelSize) else {
                return nil
            }

            if let diskURL = Self.cacheFileURL(forKey: key, in: cacheDirectory),
               let pngData = rendered.pngData
            {
                Self.writeCacheFile(pngData, to: diskURL)
            }
            return rendered.cgImage
        }.value

        guard let loadedCGImage else { return nil }
        let image = NSImage(
            cgImage: loadedCGImage,
            size: NSSize(width: loadedCGImage.width, height: loadedCGImage.height)
        )
        memoryCache.setObject(image, forKey: key as NSString)
        fastMemoryCache.setObject(image, forKey: Self.fastKey(for: url, maxPixelSize: maxPixelSize) as NSString)
        return image
    }

    private nonisolated static func sourceModTime(for url: URL) -> TimeInterval {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
    }

    private nonisolated static func cacheFileURL(forKey key: String, in cacheDirectory: URL?) -> URL? {
        guard let dir = cacheDirectory else { return nil }
        return dir.appendingPathComponent("\(key).png")
    }

    private nonisolated static func writeCacheFile(_ data: Data, to fileURL: URL) {
        let fm = FileManager.default
        let dir = fileURL.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            logger.error("Failed to write icon thumbnail cache: \(error.localizedDescription)")
        }
    }

    private nonisolated static func renderThumbnail(from url: URL, maxPixelSize: Int) -> (cgImage: CGImage, pngData: Data?)? {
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
        return (cgImage, pngData)
    }
}
