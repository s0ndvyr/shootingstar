import CryptoKit
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Full-size covers on disk, small ones in memory. Songs sharing a cover share one file.
final class ArtworkStore: @unchecked Sendable {
    enum Size: Int, CaseIterable, Sendable { case row = 132, card = 520, full = 1400 }
    private let paths: Paths
    private let memory = NSCache<NSString, UIImage>()

    init(paths: Paths) { self.paths = paths; memory.totalCostLimit = 90 << 20 }

    /// Stores a cover and returns its name. Oversized pictures are reduced; the song's own tags are never changed.
    func save(_ data: Data) throws -> String {
        guard let s = CGImageSourceCreateWithData(data as CFData, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else { throw Problem("That picture can’t be read.") }
        var out = data
        let jpegOrPNG = [UTType.jpeg.identifier, UTType.png.identifier].contains(CGImageSourceGetType(s) as String? ?? "")
        if max(w, h) > 2000 || data.count > 6 << 20 || !jpegOrPNG {
            guard let small = Self.decode(s, 2000), let j = UIImage(cgImage: small).jpegData(compressionQuality: 0.92) else { throw Problem("That picture can’t be read.") }
            out = j
        }
        let name = SHA256.hash(data: out).prefix(16).map { String(format: "%02x", $0) }.joined()
        let url = paths.artwork.appending(path: name)
        if !FileManager.default.fileExists(atPath: url.path) { try out.write(to: url, options: .atomic) }
        return name
    }

    func data(_ name: String) -> Data? { try? Data(contentsOf: paths.artwork.appending(path: name)) }

    func cached(_ name: String, _ size: Size) -> UIImage? { memory.object(forKey: "\(name)@\(size.rawValue)" as NSString) }

    func image(_ name: String, _ size: Size) async -> UIImage? {
        if let i = cached(name, size) { return i }
        return await Task.detached(priority: .userInitiated) { self.load(name, size) }.value
    }

    private func load(_ name: String, _ size: Size) -> UIImage? {
        let thumb = paths.thumbnails.appending(path: "\(name)-\(size.rawValue).jpg")
        var image: UIImage?
        if size != .full, let d = try? Data(contentsOf: thumb), let i = UIImage(data: d) { image = i.preparingForDisplay() }
        if image == nil, let s = CGImageSourceCreateWithURL(paths.artwork.appending(path: name) as CFURL, nil), let c = Self.decode(s, size.rawValue) {
            let i = UIImage(cgImage: c); image = i
            if size != .full { try? i.jpegData(compressionQuality: 0.85)?.write(to: thumb, options: .atomic) }
        }
        if let image { memory.setObject(image, forKey: "\(name)@\(size.rawValue)" as NSString, cost: Int(image.size.width * image.size.height * 4)) }
        return image
    }

    private static func decode(_ s: CGImageSource, _ edge: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                   kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: edge] as CFDictionary)
    }

    func clearCache() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: paths.thumbnails)
        try? FileManager.default.createDirectory(at: paths.thumbnails, withIntermediateDirectories: true)
    }

    /// Removes covers nothing refers to.
    func prune(keeping used: Set<String>) {
        for u in (try? FileManager.default.contentsOfDirectory(at: paths.artwork, includingPropertiesForKeys: nil)) ?? [] where !used.contains(u.lastPathComponent) {
            try? FileManager.default.removeItem(at: u)
        }
    }
}
