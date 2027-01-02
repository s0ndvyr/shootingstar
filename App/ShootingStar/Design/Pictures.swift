import StarThemes
import SwiftUI

/// Drawings that never change, painted once and then moved around as pictures.
///
/// Each live `Canvas` has to be drawn through one queue that the whole system shares with the moving scenery. A page full of small ones
/// therefore keeps the main thread waiting whenever something moves. The pictures come from the very same drawing code.
@MainActor
enum Pictures {
    private final class Key: NSObject {
        let v: AnyHashable
        init(_ v: AnyHashable) { self.v = v }
        override var hash: Int { v.hashValue }
        override func isEqual(_ o: Any?) -> Bool { (o as? Key)?.v == v }
    }
    private static let made: NSCache<Key, UIImage> = { let c = NSCache<Key, UIImage>(); c.totalCostLimit = 32 << 20; return c }()

    static func picture<V: View>(_ key: AnyHashable, _ scale: Double, opaque: Bool, @ViewBuilder _ content: () -> V) -> UIImage? {
        let k = Key(key)
        if let i = made.object(forKey: k) { return i }
        let r = ImageRenderer(content: content()); r.scale = scale; r.isOpaque = opaque
        guard let c = r.cgImage else { return nil }
        let i = UIImage(cgImage: c, scale: scale, orientation: .up)
        made.setObject(i, forKey: k, cost: c.bytesPerRow * c.height); return i
    }
    static func clear() { made.removeAllObjects() }
}

// TEMPORARY: switches off one kind of drawing at a time to see what it costs.
enum Lab { static let off = Set((UserDefaults.standard.string(forKey: "lab") ?? "").split(separator: ",").map(String.init)) }
