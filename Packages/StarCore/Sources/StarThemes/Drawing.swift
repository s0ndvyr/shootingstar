import Foundation

// A tiny retained drawing vocabulary. Scenes and ornaments are described with it once;
// the app replays them in SwiftUI's Canvas and the tests replay them as SVG.

public struct RGBA: Hashable, Codable, Sendable {
    public var r, g, b, a: Double
    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
    public init(_ hex: UInt32, _ a: Double = 1) {
        self.init(Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255, a)
    }
    public func alpha(_ v: Double) -> RGBA { RGBA(r, g, b, a * v) }
    public func mix(_ o: RGBA, _ t: Double) -> RGBA { RGBA(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t, a + (o.a - a) * t) }
    public static let clear = RGBA(0, 0, 0, 0), white = RGBA(1, 1, 1), black = RGBA(0, 0, 0)

    /// WCAG relative luminance.
    public var luminance: Double {
        func l(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * l(r) + 0.7152 * l(g) + 0.0722 * l(b)
    }
    public func contrast(with o: RGBA) -> Double {
        let a = luminance, b = o.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
    /// This colour composited over an opaque background.
    public func over(_ b: RGBA) -> RGBA { RGBA(r * a + b.r * (1 - a), g * a + b.g * (1 - a), b_(b), 1) }
    private func b_(_ o: RGBA) -> Double { b * a + o.b * (1 - a) }
}

public struct Point: Hashable, Codable, Sendable {
    public var x, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

public struct Stop: Hashable, Codable, Sendable {
    public var at: Double, color: RGBA
    public init(_ at: Double, _ color: RGBA) { self.at = at; self.color = color }
}

public enum Paint: Hashable, Codable, Sendable {
    case solid(RGBA)
    /// Coordinates are fractions of the shape's own bounds when used in a material,
    /// and absolute points when used in a scene.
    case linear([Stop], from: Point, to: Point)
    case radial([Stop], center: Point, radius: Double)

    public static func vertical(_ colors: RGBA...) -> Paint { .linear(spread(colors), from: Point(0, 0), to: Point(0, 1)) }
    public static func diagonal(_ colors: RGBA...) -> Paint { .linear(spread(colors), from: Point(0, 0), to: Point(1, 1)) }
    public static func horizontal(_ colors: RGBA...) -> Paint { .linear(spread(colors), from: Point(0, 0), to: Point(1, 0)) }
    public static func hex(_ h: UInt32, _ a: Double = 1) -> Paint { .solid(RGBA(h, a)) }
    static func spread(_ c: [RGBA]) -> [Stop] { c.enumerated().map { Stop(c.count > 1 ? Double($0.offset) / Double(c.count - 1) : 0, $0.element) } }

    public var average: RGBA {
        switch self {
        case .solid(let c): return c
        case .linear(let s, _, _), .radial(let s, _, _):
            let n = Double(max(s.count, 1))
            return RGBA(s.map(\.color.r).reduce(0, +) / n, s.map(\.color.g).reduce(0, +) / n, s.map(\.color.b).reduce(0, +) / n, s.map(\.color.a).reduce(0, +) / n)
        }
    }
}

public enum Seg: Hashable, Sendable {
    case move(Point), line(Point), quad(Point, Point), curve(Point, Point, Point), close
    case ellipse(x: Double, y: Double, w: Double, h: Double)
    case rect(x: Double, y: Double, w: Double, h: Double, r: Double)
}

public enum Blend: String, Hashable, Codable, Sendable { case normal, screen, multiply, plusLighter, overlay, softLight }

public struct Op: Hashable, Sendable {
    public var path: [Seg]
    public var paint: Paint
    public var stroke: Double?
    public var blur = 0.0
    public var alpha = 1.0
    public var blend = Blend.normal
}

/// Deterministic generator: a world looks the same every time it is entered.
public struct Dice {
    private var s: UInt64
    public init(_ seed: UInt64) { s = seed &* 0x9E3779B97F4A7C15 | 1 }
    public mutating func next() -> Double { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Double(s >> 11) / Double(1 << 53) }
    public mutating func callAsFunction(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
}

/// Collects drawing operations in absolute coordinates.
public struct Pen {
    public private(set) var ops: [Op] = []
    public let w: Double, h: Double
    public init(_ w: Double, _ h: Double) { self.w = w; self.h = h }

    public mutating func add(_ path: [Seg], _ paint: Paint, stroke: Double? = nil, blur: Double = 0, alpha: Double = 1, blend: Blend = .normal) {
        guard alpha > 0.003 else { return }
        ops.append(Op(path: path, paint: paint, stroke: stroke, blur: blur, alpha: alpha, blend: blend))
    }

    /// Full-bleed vertical gradient.
    public mutating func sky(_ stops: [Stop]) { add([.rect(x: 0, y: 0, w: w, h: h, r: 0)], .linear(stops, from: Point(0, 0), to: Point(0, h))) }
    public mutating func sky(_ c: RGBA...) { sky(Paint.spread(c)) }
    public mutating func wash(_ p: Paint, alpha: Double = 1, blend: Blend = .normal) { add([.rect(x: 0, y: 0, w: w, h: h, r: 0)], p, alpha: alpha, blend: blend) }

    public mutating func circle(_ x: Double, _ y: Double, _ r: Double, _ p: Paint, stroke: Double? = nil, blur: Double = 0, alpha: Double = 1, blend: Blend = .normal) {
        add([.ellipse(x: x - r, y: y - r, w: 2 * r, h: 2 * r)], p, stroke: stroke, blur: blur, alpha: alpha, blend: blend)
    }
    public mutating func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ p: Paint, stroke: Double? = nil, blur: Double = 0, alpha: Double = 1, blend: Blend = .normal) {
        add([.ellipse(x: x - rx, y: y - ry, w: 2 * rx, h: 2 * ry)], p, stroke: stroke, blur: blur, alpha: alpha, blend: blend)
    }
    public mutating func box(_ x: Double, _ y: Double, _ ww: Double, _ hh: Double, _ p: Paint, r: Double = 0, stroke: Double? = nil, blur: Double = 0, alpha: Double = 1, blend: Blend = .normal) {
        add([.rect(x: x, y: y, w: ww, h: hh, r: r)], p, stroke: stroke, blur: blur, alpha: alpha, blend: blend)
    }
    /// Soft light without the cost of a blur: a radial gradient fading to nothing.
    public mutating func glow(_ x: Double, _ y: Double, _ r: Double, _ c: RGBA, alpha: Double = 1, blend: Blend = .normal) {
        circle(x, y, r, .radial([Stop(0, c), Stop(0.45, c.alpha(0.38)), Stop(1, c.alpha(0))], center: Point(x, y), radius: r), alpha: alpha, blend: blend)
    }
    public mutating func line(_ pts: [Point], _ c: RGBA, _ width: Double = 1, closed: Bool = false, alpha: Double = 1, blend: Blend = .normal) {
        add(Self.poly(pts, closed: closed), .solid(c), stroke: width, alpha: alpha, blend: blend)
    }
    public mutating func poly(_ pts: [Point], _ p: Paint, blur: Double = 0, alpha: Double = 1, blend: Blend = .normal) { add(Self.poly(pts, closed: true), p, blur: blur, alpha: alpha, blend: blend) }
    public mutating func blob(_ pts: [Point], _ p: Paint, blur: Double = 0, alpha: Double = 1, blend: Blend = .normal) { add(Self.smooth(pts, closed: true), p, blur: blur, alpha: alpha, blend: blend) }
    public mutating func curve(_ pts: [Point], _ c: RGBA, _ width: Double, alpha: Double = 1, blend: Blend = .normal) { add(Self.smooth(pts, closed: false), .solid(c), stroke: width, alpha: alpha, blend: blend) }

    /// A smooth horizon through `pts`, filled to the bottom edge.
    public mutating func hill(_ pts: [Point], _ p: Paint, blur: Double = 0, alpha: Double = 1) {
        var s = Self.smooth(pts, closed: false)
        s += [.line(Point(pts.last!.x, h + 4)), .line(Point(pts[0].x, h + 4)), .close]
        add(s, p, blur: blur, alpha: alpha)
    }
    public mutating func ridge(_ pts: [Point], _ p: Paint, alpha: Double = 1) {
        add(Self.poly(pts + [Point(pts.last!.x, h + 4), Point(pts[0].x, h + 4)], closed: true), p, alpha: alpha)
    }

    public mutating func cloud(_ x: Double, _ y: Double, _ s: Double, _ c: RGBA, shade: RGBA? = nil, alpha: Double = 1) {
        let puffs: [(Double, Double, Double)] = [(-0.9, 0.1, 0.42), (-0.45, -0.18, 0.55), (0.08, -0.36, 0.68), (0.6, -0.1, 0.52), (1.02, 0.12, 0.36)]
        if let shade { for p in puffs { oval(x + p.0 * s, y + p.1 * s + 0.12 * s, p.2 * s, p.2 * s * 0.8, .solid(shade), blur: s * 0.05, alpha: alpha) } }
        for p in puffs {
            let r = p.2 * s, cx = x + p.0 * s, cy = y + p.1 * s
            oval(cx, cy, r, r * 0.82, .radial([Stop(0, c), Stop(0.6, c.alpha(0.92)), Stop(1, c.alpha(0))], center: Point(cx, cy), radius: r), alpha: alpha)
        }
        oval(x + 0.05 * s, y + 0.2 * s, 1.25 * s, 0.24 * s, .radial([Stop(0, c), Stop(1, c.alpha(0))], center: Point(x, y + 0.2 * s), radius: 1.25 * s), alpha: alpha)
    }

    public mutating func star(_ x: Double, _ y: Double, _ r: Double, _ c: RGBA, points: Int = 4, inner: Double = 0.18, turn: Double = 0, alpha: Double = 1, blend: Blend = .normal) {
        poly(Self.starPoints(x, y, r, points, inner, turn), .solid(c), alpha: alpha, blend: blend)
    }

    public mutating func heart(_ x: Double, _ y: Double, _ s: Double, _ p: Paint, alpha: Double = 1) { add(Self.heart(x, y, s), p, alpha: alpha) }

    public mutating func leaf(_ x: Double, _ y: Double, _ len: Double, _ angle: Double, _ p: Paint, width: Double = 0.34, vein: RGBA? = nil, alpha: Double = 1) {
        let c = cos(angle), s = sin(angle)
        func q(_ u: Double, _ v: Double) -> Point { Point(x + u * c - v * s, y + u * s + v * c) }
        add([.move(q(0, 0)), .quad(q(len * 0.45, -len * width), q(len, 0)), .quad(q(len * 0.45, len * width), q(0, 0)), .close], p, alpha: alpha)
        if let vein { line([q(0, 0), q(len * 0.92, 0)], vein, max(0.6, len * 0.02), alpha: alpha) }
    }

    // MARK: Path helpers

    public static func poly(_ p: [Point], closed: Bool) -> [Seg] { [.move(p[0])] + p.dropFirst().map { .line($0) } + (closed ? [.close] : []) }

    public static func starPoints(_ x: Double, _ y: Double, _ r: Double, _ n: Int, _ inner: Double, _ turn: Double) -> [Point] {
        (0..<n * 2).map { i in
            let a = Double(i) * .pi / Double(n) - .pi / 2 + turn, q = i % 2 == 0 ? r : r * inner
            return Point(x + cos(a) * q, y + sin(a) * q)
        }
    }

    public static func heart(_ x: Double, _ y: Double, _ s: Double) -> [Seg] {
        [.move(Point(x, y + s * 0.9)), .curve(Point(x - s * 1.5, y - s * 0.1), Point(x - s * 0.8, y - s * 1.15), Point(x, y - s * 0.35)),
         .curve(Point(x + s * 0.8, y - s * 1.15), Point(x + s * 1.5, y - s * 0.1), Point(x, y + s * 0.9)), .close]
    }

    /// Catmull-Rom spline as cubic segments.
    public static func smooth(_ p: [Point], closed: Bool) -> [Seg] {
        let n = p.count; guard n > 2 else { return poly(p, closed: closed) }
        var s: [Seg] = [.move(p[0])]
        for i in 0..<(closed ? n : n - 1) {
            let a = closed ? p[(i + n - 1) % n] : p[max(i - 1, 0)], b = p[i], c = p[(i + 1) % n], d = closed ? p[(i + 2) % n] : p[min(i + 2, n - 1)]
            s.append(.curve(Point(b.x + (c.x - a.x) / 6, b.y + (c.y - a.y) / 6), Point(c.x - (d.x - b.x) / 6, c.y - (d.y - b.y) / 6), c))
        }
        return closed ? s + [.close] : s
    }
}

/// Silhouettes for buttons, cards, artwork and indicators.
public enum Figure: Hashable, Codable, Sendable {
    case rect, rounded(Double), capsule, circle, oval
    case chamfer(Double), notched(Double), hexagon, octagon, diamond
    case arch, leaf, blob(Int), heart, star(Int), flower(Int), scallop(Int), shard, slant(Double), cloud, ticket, wave, plaque(Double)

    /// Whether the figure keeps the full bounding box usable for content.
    public var isPanelSafe: Bool {
        switch self {
        case .rect, .rounded, .chamfer, .notched, .plaque, .ticket, .wave, .slant, .capsule: true
        default: false
        }
    }

    public func path(x: Double = 0, y: Double = 0, w: Double, h: Double) -> [Seg] {
        func p(_ u: Double, _ v: Double) -> Point { Point(x + u * w, y + v * h) }
        func q(_ a: Double, _ b: Double) -> Point { Point(x + a, y + b) }
        func around(_ n: Int, _ r: (Int) -> Double, _ turn: Double = -.pi / 2) -> [Point] {
            (0..<n).map { i in let a = 2 * .pi * Double(i) / Double(n) + turn; return p(0.5 + 0.5 * r(i) * cos(a), 0.5 + 0.5 * r(i) * sin(a)) }
        }
        let m = min(w, h)
        switch self {
        case .rect: return [.rect(x: x, y: y, w: w, h: h, r: 0)]
        case .rounded(let r): return [.rect(x: x, y: y, w: w, h: h, r: min(r, m / 2))]
        case .capsule: return [.rect(x: x, y: y, w: w, h: h, r: m / 2)]
        case .circle: return [.ellipse(x: x + (w - m) / 2, y: y + (h - m) / 2, w: m, h: m)]
        case .oval: return [.ellipse(x: x, y: y, w: w, h: h)]
        case .chamfer(let c):
            let c = min(c, m / 2)
            return Pen.poly([q(c, 0), q(w - c, 0), q(w, c), q(w, h - c), q(w - c, h), q(c, h), q(0, h - c), q(0, c)], closed: true)
        case .notched(let c):
            // Stepped pixel corners.
            let c = min(c, m / 4)
            return Pen.poly([q(2 * c, 0), q(w - 2 * c, 0), q(w - 2 * c, c), q(w - c, c), q(w - c, 2 * c), q(w, 2 * c), q(w, h - 2 * c), q(w - c, h - 2 * c), q(w - c, h - c), q(w - 2 * c, h - c),
                             q(w - 2 * c, h), q(2 * c, h), q(2 * c, h - c), q(c, h - c), q(c, h - 2 * c), q(0, h - 2 * c), q(0, 2 * c), q(c, 2 * c), q(c, c), q(2 * c, c)], closed: true)
        case .hexagon: return Pen.poly([p(0.5, 0), p(0.95, 0.25), p(0.95, 0.75), p(0.5, 1), p(0.05, 0.75), p(0.05, 0.25)], closed: true)
        case .octagon: return Pen.poly([p(0.29, 0), p(0.71, 0), p(1, 0.29), p(1, 0.71), p(0.71, 1), p(0.29, 1), p(0, 0.71), p(0, 0.29)], closed: true)
        case .diamond: return Pen.poly([p(0.5, 0), p(1, 0.5), p(0.5, 1), p(0, 0.5)], closed: true)
        case .arch:
            let r = w / 2, top = min(r, h * 0.6)
            return [.move(q(0, h)), .line(q(0, top)), .curve(q(0, top * 0.45), q(r * 0.45, 0), q(r, 0)), .curve(q(w - r * 0.45, 0), q(w, top * 0.45), q(w, top)), .line(q(w, h)), .close]
        case .leaf:
            // Long panels keep a modest tip, so it never cuts into their title.
            let r = abs(w - h) > 0.15 * max(w, h) ? min(m * 0.5, 36) : m * 0.5
            return [.move(q(r, 0)), .line(q(w, 0)), .line(q(w, h - r)), .curve(q(w, h - r * 0.45), q(w - r * 0.55, h), q(w - r, h)), .line(q(0, h)), .line(q(0, r)), .curve(q(0, r * 0.45), q(r * 0.45, 0), q(r, 0)), .close]
        case .blob(let seed):
            var d = Dice(UInt64(seed + 7)); let r = (0..<7).map { _ in d(0.84, 1.0) }
            return Pen.smooth(around(7, { r[$0] }, Double(seed)), closed: true)
        case .heart: return Pen.heart(x + w / 2, y + h * 0.54, m * 0.5)
        case .star(let n): return Pen.poly(around(n * 2, { $0 % 2 == 0 ? 1 : 0.62 }), closed: true)
        case .flower(let n): return Pen.smooth(around(n * 2, { $0 % 2 == 0 ? 1 : 0.74 }), closed: true)
        case .scallop(let n): return Pen.smooth(around(n * 2, { $0 % 2 == 0 ? 1 : 0.91 }), closed: true)
        case .shard: return Pen.poly([p(0.1, 0.05), p(0.72, 0), p(1, 0.34), p(0.9, 0.92), p(0.36, 1), p(0, 0.62)], closed: true)
        case .slant(let d): let d = min(d, w / 3); return Pen.poly([q(d, 0), q(w, 0), q(w - d, h), q(0, h)], closed: true)
        case .cloud: return Pen.smooth([p(0.12, 0.86), p(0.02, 0.6), p(0.16, 0.4), p(0.26, 0.16), p(0.5, 0.04), p(0.74, 0.14), p(0.86, 0.38), p(0.98, 0.58), p(0.88, 0.86), p(0.5, 0.94)], closed: true)
        case .ticket:
            let r = min(10.0, m / 6)
            return [.move(q(0, 0)), .line(q(w, 0)), .line(q(w, h / 2 - r)), .curve(q(w - r * 1.3, h / 2 - r), q(w - r * 1.3, h / 2 + r), q(w, h / 2 + r)), .line(q(w, h)), .line(q(0, h)),
                    .line(q(0, h / 2 + r)), .curve(q(r * 1.3, h / 2 + r), q(r * 1.3, h / 2 - r), q(0, h / 2 - r)), .close]
        case .wave:
            let n = max(2, Int(w / 46)), a = min(7.0, h / 6), s = w / Double(n)
            var o: [Seg] = [.move(q(0, a))]
            for i in 0..<n { let b = Double(i) * s; o.append(.curve(q(b + s * 0.3, -a * 0.4), q(b + s * 0.7, a * 2.4), q(b + s, a))) }
            return o + [.line(q(w, h)), .line(q(0, h)), .close]
        case .plaque(let c):
            // Concave corners, as on engraved nameplates.
            let c = min(c, m / 3)
            return [.move(q(c, 0)), .line(q(w - c, 0)), .quad(q(w - c, c), q(w, c)), .line(q(w, h - c)), .quad(q(w - c, h - c), q(w - c, h)), .line(q(c, h)), .quad(q(c, h - c), q(0, h - c)), .line(q(0, c)), .quad(q(c, c), q(c, 0)), .close]
        }
    }
}
