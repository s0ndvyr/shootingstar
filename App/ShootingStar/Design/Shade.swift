import StarThemes
import SwiftUI

/// A soft shadow, painted once and then moved around as a picture.
///
/// A live blur is worked out again for every frame in which anything near it moves, and a page can hold dozens of them. The picture
/// here has the same shape, softness and colour. Where the outline allows, only its corners are painted and its edges are stretched.
struct Shade: View {
    let figure: Figure, color: RGBA
    var sigma: Double, x = 0.0, y = 0.0
    /// Leaves out the part beneath the shape itself, so translucent surfaces stay clear.
    var hollow = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { g in
            let s = g.size
            if s.width > 0.5, s.height > 0.5 {
                let (i, caps) = ShadePainter.shared.picture(self, s, scale), e = reach
                Image(uiImage: i).resizable(capInsets: caps ?? EdgeInsets(), resizingMode: .stretch).frame(width: s.width + 2 * e, height: s.height + 2 * e).offset(x: -e, y: -e)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    /// How far the shadow reaches beyond the shape, in whole points.
    var reach: Double { (3 * sigma + max(abs(x), abs(y))).rounded(.up) + 1 }
}

@MainActor
final class ShadePainter {
    static let shared = ShadePainter()
    private struct Key: Hashable { var figure: Figure, color: RGBA, sigma, x, y: Double, hollow: Bool, w, h: Double, scale: Double }
    private final class Box { let key: Key, image: UIImage; init(_ k: Key, _ i: UIImage) { key = k; image = i } }
    private var made: [Key: Box] = [:], order: [Key] = [], bytes = 0

    /// How much of each corner has a shape of its own; nil when the outline cannot be stretched.
    private static func corner(_ f: Figure, _ s: CGSize) -> CGSize? {
        switch f {
        case .rect: .zero
        // Continuous corners reach about half again as far as their radius.
        case .rounded(let r): min(r, min(s.width, s.height) / 2) * 3.1 < min(s.width, s.height) ? CGSize(width: r * 1.55, height: r * 1.55) : nil
        case .chamfer(let c): CGSize(width: c, height: c)
        case .notched(let c): CGSize(width: 2 * c, height: 2 * c)
        case .plaque(let c): CGSize(width: c, height: c)
        default: nil
        }
    }

    func picture(_ v: Shade, _ s: CGSize, _ scale: Double) -> (UIImage, EdgeInsets?) {
        let e = v.reach
        var size = CGSize(width: (s.width * 2).rounded() / 2, height: (s.height * 2).rounded() / 2), caps: EdgeInsets?
        if let c = Self.corner(v.figure, s) {
            // The blur of one corner must have faded out before the stretched part begins.
            let a = (c.width + 3 * v.sigma + abs(v.x)).rounded(.up) + 1, b = (c.height + 3 * v.sigma + abs(v.y)).rounded(.up) + 1
            if s.width >= 2 * a + 2, s.height >= 2 * b + 2 {
                size = CGSize(width: 2 * a + 2, height: 2 * b + 2); caps = EdgeInsets(top: e + b, leading: e + a, bottom: e + b, trailing: e + a)
            }
        }
        let k = Key(figure: v.figure, color: v.color, sigma: v.sigma, x: v.x, y: v.y, hollow: v.hollow, w: size.width, h: size.height, scale: scale)
        if let b = made[k] { return (b.image, caps) }
        let i = Self.paint(v, size, scale); made[k] = Box(k, i); order.append(k); bytes += Self.cost(i)
        // The oldest go first; 24 MB holds several worlds.
        while bytes > 24 << 20, order.count > 1, let b = made.removeValue(forKey: order.removeFirst()) { bytes -= Self.cost(b.image) }
        return (i, caps)
    }
    private static func cost(_ i: UIImage) -> Int { Int(i.size.width * i.scale * i.size.height * i.scale) * 4 }

    static func paint(_ v: Shade, _ s: CGSize, _ scale: Double) -> UIImage {
        let e = v.reach, w = s.width + 2 * e, h = s.height + 2 * e
        // Painted in pixels: shadow settings ignore the drawing scale.
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = false; f.preferredRange = .standard
        let px = CGSize(width: (w * scale).rounded(), height: (h * scale).rounded())
        let i = UIGraphicsImageRenderer(size: px, format: f).image { r in
            let c = r.cgContext; c.scaleBy(x: px.width / w, y: px.height / h)
            let p = Path(v.figure.path(x: e, y: e, w: s.width, h: s.height)).cgPath
            if v.sigma > 0.01 {
                // The shape itself is drawn outside the picture; only its shadow falls inside.
                c.saveGState(); c.setShadow(offset: CGSize(width: px.width * 2, height: 0), blur: 2 * v.sigma * scale, color: v.color.ui.cgColor)
                c.translateBy(x: v.x - w * 2, y: v.y); c.addPath(p); c.setFillColor(UIColor.black.cgColor); c.fillPath(); c.restoreGState()
            } else { c.saveGState(); c.translateBy(x: v.x, y: v.y); c.addPath(p); c.setFillColor(v.color.ui.cgColor); c.fillPath(); c.restoreGState() }
            if v.hollow { c.setBlendMode(.destinationOut); c.addPath(p); c.setFillColor(UIColor.black.cgColor); c.fillPath() }
        }
        return UIImage(cgImage: i.cgImage!, scale: scale, orientation: .up)
    }
}
