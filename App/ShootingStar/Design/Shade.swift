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

    /// How much of each end has a shape of its own, across and down; nil where the outline cannot be stretched.
    private static func ends(_ f: Figure, _ s: CGSize) -> (Double?, Double?) {
        let m = min(s.width, s.height), wide = s.width > s.height
        /// Both ways if the corners leave room between them, otherwise only along the longer side.
        func bar(_ c: Double) -> (Double?, Double?) {
            let free = m > 2 * c
            return (free || wide ? c : nil, free || !wide ? c : nil)
        }
        switch f {
        case .rect: return (0, 0)
        // Continuous corners reach about half again as far as their radius, and change shape where they nearly meet.
        case .rounded(let r): return bar(min(r, m / 2) * 1.55)
        case .capsule: return bar(m * 0.78)
        case .chamfer(let c), .plaque(let c): return m > 2 * c ? (c, c) : (nil, nil)
        case .notched(let c): return m > 4 * c ? (2 * c, 2 * c) : (nil, nil)
        default: return (nil, nil)
        }
    }

    func picture(_ v: Shade, _ s: CGSize, _ scale: Double) -> (UIImage, EdgeInsets?) {
        let e = v.reach, (across, down) = Self.ends(v.figure, s)
        /// One direction: the length to paint and how much of each end must not be stretched.
        func plan(_ length: Double, _ end: Double?, _ shift: Double) -> (Double, Double) {
            // The blur of one end must have faded out before the stretched part begins.
            if let end { let n = (end + 3 * v.sigma + abs(shift)).rounded(.up) + 1; if length >= 2 * n + 2 { return (2 * n + 2, e + n) } }
            // Otherwise nearby sizes share a picture, so a surface that grows or shrinks is not painted anew for every frame.
            let step = length > 120 ? 4.0 : length > 60 ? 2 : 0.5
            return (max(step, (length / step).rounded() * step), 0)
        }
        let (w, a) = plan(s.width, across, v.x), (h, b) = plan(s.height, down, v.y), size = CGSize(width: w, height: h)
        let caps = a > 0 || b > 0 ? EdgeInsets(top: b, leading: a, bottom: b, trailing: a) : nil
        // A wide blur holds no fine detail; only the cut-out edge does.
        let scale = !v.hollow && v.sigma >= 4 ? 1 : scale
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
