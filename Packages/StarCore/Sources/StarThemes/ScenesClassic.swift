import Foundation

/// A world's environment: a static base, painted once, and a light moving layer on top.
public struct Scene: Sendable {
    public let base: @Sendable (inout Pen) -> Void
    public let live: @Sendable (inout Pen, Double) -> Void
    /// Nothing on it moves, so it is never drawn again.
    public let still: Bool
    init(still: Bool = false, base: @escaping @Sendable (inout Pen) -> Void, live: @escaping @Sendable (inout Pen, Double) -> Void) { self.still = still; self.base = base; self.live = live }

    public func baseOps(_ w: Double, _ h: Double) -> [Op] { var p = Pen(w, h); base(&p); return p.ops }
    public func liveOps(_ w: Double, _ h: Double, time: Double) -> [Op] { var p = Pen(w, h); live(&p, time); return p.ops }

    public static func of(_ w: WorldID) -> Scene {
        switch w {
        case .frutigerAero: frutigerAero
        case .bliss: bliss
        case .y2kCyber: y2k
        case .spatialGlass: spatial
        case .dreamcore: dreamcore
        case .aurora: aurora
        case .deepSpace: deepSpace
        case .kawaii: kawaii
        case .abyss: abyss
        case .solarpunk: solarpunk
        case .aquatica: aquatica
        case .goldenAutumn: autumn
        case .frostbite: frostbite
        case .wildwood: wildwood
        case .aeroGlass: aeroGlass
        case .retroTech: retroTech
        case .analogDreams: analog
        case .macintosh: macintosh
        case .celestia: celestia
        case .enchanted: enchanted
        case .cottagecore: cottagecore
        case .surrealism: surrealism
        case .rococo: rococo
        case .liminal: liminal
        // These depend on the chosen accent too; `World.scene` passes it on.
        case .studio, .vivid, .pulse: style(World.named(w))
        }
    }
}

@inline(__always) func wrap(_ v: Double, _ n: Double) -> Double { let r = v.truncatingRemainder(dividingBy: n); return r < 0 ? r + n : r }
@inline(__always) func wave(_ t: Double, _ period: Double, _ phase: Double = 0) -> Double { sin(2 * .pi * (t / period + phase)) }

extension Pen {
    /// Items that travel through the frame and re-enter; `f` gets position, a 0...1 life value and a per-item dice.
    mutating func drift(_ n: Int, seed: UInt64, t: Double, speed: ClosedRange<Double>, up: Bool, sway: Double = 0, _ f: (inout Pen, Double, Double, Double, inout Dice) -> Void) {
        for i in 0..<n {
            var d = Dice(seed &+ UInt64(i) &* 977)
            let v = d(speed.lowerBound, speed.upperBound), x0 = d(0, w), y0 = d(0, h + 80), ph = d.next()
            let y = wrap(y0 + v * t, h + 80), life = y / (h + 80)
            f(&self, wrap(x0 + sway * wave(t, 6 + 4 * ph, ph) + 20, w + 40) - 20, up ? h + 40 - y : y - 40, life, &d)
        }
    }
    mutating func bubble(_ x: Double, _ y: Double, _ r: Double, tint: RGBA = .white, alpha: Double = 1) {
        circle(x, y, r, .radial([Stop(0, tint.alpha(0.02)), Stop(0.72, tint.alpha(0.10)), Stop(0.93, tint.alpha(0.38)), Stop(1, RGBA.white.alpha(0.75))], center: Point(x, y), radius: r), alpha: alpha)
        oval(x - r * 0.3, y - r * 0.45, r * 0.34, r * 0.2, .solid(.white), blur: r * 0.05, alpha: 0.75 * alpha)
        oval(x + r * 0.38, y + r * 0.52, r * 0.16, r * 0.08, .solid(.white), alpha: 0.4 * alpha)
    }
    mutating func ray(_ x: Double, _ y: Double, _ angle: Double, _ spread: Double, _ len: Double, _ c: RGBA, alpha: Double, blend: Blend = .screen) {
        let a = angle - spread, b = angle + spread
        poly([Point(x, y), Point(x + cos(a) * len, y + sin(a) * len), Point(x + cos(b) * len, y + sin(b) * len)],
             .radial([Stop(0, c), Stop(0.6, c.alpha(0.35)), Stop(1, c.alpha(0))], center: Point(x, y), radius: len), alpha: alpha, blend: blend)
    }
    mutating func stars(_ n: Int, seed: UInt64, below: Double = 1, color: RGBA = .white) {
        var d = Dice(seed)
        for _ in 0..<n { let r = pow(d.next(), 3) * 1.3 + 0.35; circle(d(0, w), d(0, h * below), r, .solid(color), alpha: d(0.25, 0.95)) }
    }
}

extension Scene {
    static let frutigerAero = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0x0577c9)), Stop(0.34, RGBA(0x31b1ef)), Stop(0.58, RGBA(0xa6ecff)), Stop(0.72, RGBA(0xe9fdf0)), Stop(1, RGBA(0x9be564))])
        p.glow(w * 0.82, h * 0.1, w * 0.75, RGBA(0xffffff, 0.85), blend: .screen)
        p.cloud(w * 0.2, h * 0.3, 62, RGBA(0xffffff, 0.9)); p.cloud(w * 0.86, h * 0.4, 44, RGBA(0xffffff, 0.8))
        // A distant glassy city keeps the optimism of the era.
        for (i, b) in [(0.58, 92.0), (0.64, 140), (0.70, 112), (0.76, 168), (0.82, 100), (0.87, 128)].enumerated() {
            let bw = 17.0, x = w * b.0, y = h * 0.635 - b.1 * 0.62
            p.box(x, y, bw, b.1, .linear([Stop(0, RGBA(0xffffff, 0.85)), Stop(1, RGBA(0x6fd0f5, 0.5))], from: Point(x, y), to: Point(x + bw, y + b.1)), r: i % 2 == 0 ? 8 : 3)
            p.box(x + 3, y + 7, 3, b.1 - 20, .hex(0xffffff, 0.8), r: 1.5)
        }
        p.hill([Point(-20, h * 0.66), Point(w * 0.25, h * 0.585), Point(w * 0.6, h * 0.64), Point(w + 20, h * 0.6)], .linear([Stop(0, RGBA(0xa4e84a)), Stop(1, RGBA(0x2f9e2b))], from: Point(0, h * 0.58), to: Point(0, h * 0.8)))
        p.hill([Point(-20, h * 0.64), Point(w * 0.18, h * 0.612), Point(w * 0.5, h * 0.66), Point(w + 20, h * 0.655)], .linear([Stop(0, RGBA(0xd9ff8a, 0.75)), Stop(0.2, RGBA(0x7ad33c, 0))], from: Point(0, h * 0.6), to: Point(0, h * 0.8)))
        // One tree on the slope, built from glossy spheres.
        let tx = w * 0.2, ty = h * 0.6
        p.poly([Point(tx - 4, ty + 6), Point(tx - 2, ty - 42), Point(tx + 2, ty - 42), Point(tx + 5, ty + 6)], .hex(0x6b4a25))
        for c in [(-20.0, -50.0, 21.0), (18, -52, 22), (0, -70, 26), (-4, -44, 20)] {
            p.circle(tx + c.0, ty + c.1, c.2, .radial([Stop(0, RGBA(0xd4ff74)), Stop(0.5, RGBA(0x58bd2c)), Stop(1, RGBA(0x1f7d1e))], center: Point(tx + c.0 - 7, ty + c.1 - 9), radius: c.2 * 1.4))
        }
        let wy = h * 0.72
        p.hill([Point(-20, wy + 14), Point(w * 0.3, wy), Point(w * 0.7, wy + 20), Point(w + 20, wy + 4)], .linear([Stop(0, RGBA(0xbff6ff)), Stop(0.16, RGBA(0x43c7f2)), Stop(1, RGBA(0x0369b6))], from: Point(0, wy), to: Point(0, h)))
        p.curve([Point(-20, wy + 15), Point(w * 0.3, wy + 1), Point(w * 0.7, wy + 21), Point(w + 20, wy + 5)], RGBA(0xffffff, 0.9), 2.5)
        for b in [(0.12, 0.17, 34.0), (0.9, 0.56, 42), (0.72, 0.24, 17), (0.06, 0.5, 20), (0.4, 0.13, 12)] { p.bubble(w * b.0, h * b.1, b.2) }
    } live: { p, t in
        let w = p.w, h = p.h
        for i in 0..<4 { p.ray(w * 0.84, h * 0.06, 1.75 + Double(i) * 0.28 + 0.05 * wave(t, 13, Double(i) * 0.3), 0.05, h * 0.75, RGBA(0xffffff), alpha: 0.24 + 0.1 * wave(t, 7, Double(i) * 0.21)) }
        for i in 0..<5 {
            let y = h * (0.77 + Double(i) * 0.047)
            p.curve((0...6).map { Point(w * Double($0) / 6, y + 4 * wave(t, 5 + Double(i), Double($0) * 0.31 + Double(i) * 0.2)) }, RGBA(0xffffff), 1.4, alpha: 0.3)
        }
        p.drift(13, seed: 11, t: t, speed: 9...26, up: true, sway: 12) { p, x, y, life, d in p.bubble(x, y, d(4, 17), alpha: min(1, 4 * (1 - life)) * 0.9) }
    }

    static let bliss = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0x2a63c9)), Stop(0.3, RGBA(0x5a93e6)), Stop(0.62, RGBA(0xc2defb)), Stop(1, RGBA(0xdfeefc))])
        for c in [(0.24, 0.13, 50.0, 0.35), (0.82, 0.2, 66, 0.15), (0.4, 0.32, 78, 0.05), (0.95, 0.44, 52, 0.12), (0.04, 0.45, 44, 0.2)] { p.cloud(w * c.0, h * c.1, c.2, RGBA(0xffffff).mix(RGBA(0x8fb8f0), c.3), shade: RGBA(0x7fa6dc, 0.35)) }
        p.hill([Point(-30, h * 0.66), Point(w * 0.3, h * 0.6), Point(w * 0.62, h * 0.605), Point(w + 30, h * 0.655)], .linear([Stop(0, RGBA(0x8fb964)), Stop(0.5, RGBA(0x5f9a3b))], from: Point(0, h * 0.6), to: Point(0, h * 0.75)))
        let g = Paint.linear([Stop(0, RGBA(0xa9d84a)), Stop(0.3, RGBA(0x6cb52c)), Stop(1, RGBA(0x3a7d1a))], from: Point(w * 0.7, h * 0.6), to: Point(w * 0.3, h))
        p.hill([Point(-30, h * 0.755), Point(w * 0.22, h * 0.72), Point(w * 0.62, h * 0.635), Point(w * 0.9, h * 0.645), Point(w + 40, h * 0.69)], g)
        // Long folds of light across the slope.
        p.blob([Point(w * 0.45, h * 0.7), Point(w * 0.75, h * 0.655), Point(w * 1.02, h * 0.69), Point(w * 0.8, h * 0.74), Point(w * 0.5, h * 0.755)], .hex(0xd7f27a, 0.55), blur: 16)
        p.blob([Point(-20, h * 0.8), Point(w * 0.35, h * 0.765), Point(w * 0.6, h * 0.82), Point(w * 0.3, h * 0.9), Point(-20, h * 0.9)], .hex(0x2f6e16, 0.5), blur: 20)
        p.blob([Point(w * 0.3, h * 0.88), Point(w * 0.8, h * 0.82), Point(w * 1.1, h * 0.9), Point(w * 0.7, h * 0.97)], .hex(0x9ed244, 0.45), blur: 18)
        var d = Dice(5)
        for _ in 0..<130 { let y = h * (0.76 + 0.24 * d.next()), x = d(0, w), s = 2 + 5 * (y / h - 0.74) * 4; p.line([Point(x, y), Point(x + d(-2, 2), y - s)], RGBA(d.next() > 0.5 ? 0xc4ea66 : 0x2f7015), 1, alpha: 0.45) }
    } live: { p, t in
        let w = p.w, h = p.h
        for (i, c) in [(0.1, 0.24, 46.0, 7.0), (0.55, 0.09, 38, 4.5), (0.8, 0.36, 56, 5.5), (0.3, 0.52, 34, 3)].enumerated() {
            let span = w + c.2 * 4
            p.cloud(wrap(w * c.0 + t * c.3, span) - c.2 * 2, h * c.1 + 2 * wave(t, 11, Double(i) * 0.3), c.2, .white)
        }
        p.wash(.linear([Stop(0, RGBA(0xffe9a8, 0.3)), Stop(0.7, RGBA(0xffe9a8, 0))], from: Point(w, 0), to: Point(0, h)), alpha: 0.5 + 0.5 * wave(t, 40))
    }

    static let y2k = Scene { p in
        let w = p.w, h = p.h
        p.wash(.linear([Stop(0, RGBA(0xf4f6ff)), Stop(0.22, RGBA(0xb9c2dd)), Stop(0.38, RGBA(0xe9dcf8)), Stop(0.55, RGBA(0x9fb4d8)), Stop(0.72, RGBA(0xf7eefb)), Stop(1, RGBA(0x8f9cc6))], from: Point(0, 0), to: Point(w, h)))
        p.glow(w * 0.1, h * 0.25, w * 0.7, RGBA(0xff8ae2, 0.5)); p.glow(w * 0.95, h * 0.62, w * 0.75, RGBA(0x5cf0ff, 0.55)); p.glow(w * 0.3, h * 0.92, w * 0.6, RGBA(0xb79bff, 0.6))
        for i in 0..<15 { for j in 0..<8 { p.circle(w * 0.55 + Double(j) * 15, 64 + Double(i) * 15, max(0.4, 2.6 - Double(i) * 0.15), .hex(0x4b58a6, 0.34)) } }
        func chrome(_ x: Double, _ y: Double, _ r: Double) -> Paint { .linear([Stop(0, RGBA(0xffffff)), Stop(0.3, RGBA(0xaab6d6)), Stop(0.48, RGBA(0x4f5a86)), Stop(0.53, RGBA(0xf3f6ff)), Stop(0.75, RGBA(0xc6a7e6)), Stop(1, RGBA(0x6b78a8))], from: Point(x - r, y - r), to: Point(x + r * 0.5, y + r)) }
        // Interlocking chrome rings.
        for r in [(0.8, 0.3, 92.0, 15.0), (0.16, 0.6, 118, 11), (0.75, 0.86, 74, 18)] {
            let x = w * r.0, y = h * r.1
            p.oval(x + 5, y + 9, r.2, r.2 * 0.62, .hex(0x3b4678, 0.28), stroke: r.3, blur: 9)
            p.oval(x, y, r.2, r.2 * 0.62, chrome(x, y, r.2), stroke: r.3)
            p.oval(x, y - r.3 * 0.24, r.2, r.2 * 0.62, .hex(0xffffff, 0.75), stroke: 1.4)
        }
        for b in [(0.28, 0.2, 30.0), (0.9, 0.52, 20), (0.44, 0.76, 42)] {
            let x = w * b.0, y = h * b.1
            p.circle(x, y, b.2, chrome(x, y, b.2)); p.oval(x - b.2 * 0.3, y - b.2 * 0.5, b.2 * 0.36, b.2 * 0.18, .hex(0xffffff, 0.95), blur: 1)
        }
        for i in 0..<5 { p.line([Point(0, h * 0.44 + Double(i) * 5), Point(w * 0.34 - Double(i) * 13, h * 0.44 + Double(i) * 5), Point(w * 0.42 - Double(i) * 13, h * 0.47 + Double(i) * 5), Point(w, h * 0.47 + Double(i) * 5)], RGBA(0x5563ad), 1, alpha: 0.28) }
    } live: { p, t in
        let w = p.w, h = p.h, x = wrap(t * 62, w * 3.2) - w * 1.1
        p.poly([Point(x, 0), Point(x + 70, 0), Point(x - w * 0.3 + 70, h), Point(x - w * 0.3, h)], .linear([Stop(0, RGBA(0xffffff, 0)), Stop(0.3, RGBA(0x9ff6ff, 0.5)), Stop(0.5, RGBA(0xffffff, 0.85)), Stop(0.7, RGBA(0xffa8ef, 0.5)), Stop(1, RGBA(0xffffff, 0))], from: Point(x, 0), to: Point(x + 70, 0)), alpha: 0.55)
        for i in 0..<9 {
            var d = Dice(UInt64(i) * 31 + 4); let px = d(0.05, 0.95) * w, py = d(0.05, 0.95) * h, s = pow(max(0, wave(t, d(3, 6), d.next())), 3)
            p.star(px, py, d(10, 24) * (0.4 + 0.6 * s), .white, inner: 0.1, alpha: s); p.glow(px, py, 18, RGBA(0xffffff, 0.8), alpha: s)
        }
    }

    static let spatial = Scene { p in
        let w = p.w, h = p.h
        p.wash(.linear([Stop(0, RGBA(0x39415a)), Stop(0.5, RGBA(0x5d5f78)), Stop(1, RGBA(0x2b2f42))], from: Point(0, 0), to: Point(w * 0.6, h)))
        p.glow(w * 0.9, h * 0.06, w * 0.95, RGBA(0xffd9b0, 0.55)); p.glow(w * 0.05, h * 0.5, w * 0.85, RGBA(0x7d9bff, 0.45)); p.glow(w * 0.95, h * 0.85, w * 0.8, RGBA(0xd28bd6, 0.4))
        p.poly([Point(w * 0.46, h * 0.08), Point(w * 0.96, h * 0.02), Point(w * 0.8, h * 0.5), Point(w * 0.32, h * 0.53)], .hex(0xfff1dc, 0.16), blur: 34)
        // Panes of glass hanging at different depths.
        for g in [(0.62, 0.13, 170.0, 220.0, 0.5), (-0.12, 0.36, 190, 150, 0.7), (0.5, 0.63, 230, 170, 0.9)] {
            let x = w * g.0, y = h * g.1
            p.box(x + 4, y + 22, g.2, g.3, .hex(0x0a0d1c, 0.5), r: 30, blur: 26)
            p.box(x, y, g.2, g.3, .linear([Stop(0, RGBA(0xffffff, 0.26 * g.4)), Stop(0.5, RGBA(0xffffff, 0.07 * g.4)), Stop(1, RGBA(0xffffff, 0.15 * g.4))], from: Point(x, y), to: Point(x + g.2, y + g.3)), r: 30)
            p.box(x, y, g.2, g.3, .linear([Stop(0, RGBA(0xffffff, 0.75 * g.4)), Stop(0.4, RGBA(0xffffff, 0.1)), Stop(1, RGBA(0xffffff, 0.4 * g.4))], from: Point(x, y), to: Point(x + g.2, y + g.3)), r: 30, stroke: 1.1)
        }
        p.add([.rect(x: 0, y: h * 0.72, w: w, h: h * 0.28, r: 0)], .linear([Stop(0, RGBA(0x1c2032, 0)), Stop(1, RGBA(0x141726, 0.75))], from: Point(0, h * 0.72), to: Point(0, h)))
    } live: { p, t in
        let w = p.w, h = p.h
        for (i, c) in [RGBA(0x8fb7ff), RGBA(0xffc4a1), RGBA(0xd7a6ff)].enumerated() {
            let a = Double(i) / 3, cx = w * (0.5 + 0.34 * wave(t, 37, a)), cy = h * (0.42 + 0.28 * wave(t, 47, a + 0.25)), r = w * 0.34
            let pts = (0..<8).map { k -> Point in let q = 2 * .pi * Double(k) / 8, rr = r * (1 + 0.16 * wave(t, 17, Double(k) * 0.37 + a)); return Point(cx + cos(q) * rr, cy + sin(q) * rr) }
            p.blob(pts, .radial([Stop(0, c.alpha(0.5)), Stop(0.5, c.alpha(0.2)), Stop(1, c.alpha(0))], center: Point(cx, cy), radius: r * 0.82), alpha: 0.75, blend: .screen)
        }
    }

    static let dreamcore = Scene { p in
        let w = p.w, h = p.h, hz = h * 0.66
        p.sky([Stop(0, RGBA(0x8fb8f2)), Stop(0.28, RGBA(0xc7c5f6)), Stop(0.5, RGBA(0xf8cfe3)), Stop(0.66, RGBA(0xffe9d2)), Stop(1, RGBA(0xffe9d2))])
        p.glow(w * 0.5, hz, w * 0.8, RGBA(0xfffbe6, 0.9))
        p.circle(w * 0.8, h * 0.17, 42, .radial([Stop(0, RGBA(0xffffff)), Stop(0.75, RGBA(0xfff3e9)), Stop(1, RGBA(0xf3cfe6))], center: Point(w * 0.77, h * 0.155), radius: 60)); p.glow(w * 0.8, h * 0.17, 110, RGBA(0xffffff, 0.45))
        // Checkerboard to infinity.
        let rows = 13
        for r in 0..<rows {
            let a = pow(Double(r) / Double(rows), 2.1), b = pow(Double(r + 1) / Double(rows), 2.1), y0 = hz + (h - hz) * a, y1 = hz + (h - hz) * b
            let s0 = 14 + 150 * a, s1 = 14 + 150 * b
            for c in -16...16 where (c + r) & 1 == 0 {
                let q = [Point(w / 2 + Double(c) * s0, y0), Point(w / 2 + Double(c + 1) * s0, y0), Point(w / 2 + Double(c + 1) * s1, y1), Point(w / 2 + Double(c) * s1, y1)]
                if q.allSatisfy({ $0.x < -10 }) || q.allSatisfy({ $0.x > w + 10 }) { continue }
                p.poly(q, .linear([Stop(0, RGBA(0xf3c6de, 0.5)), Stop(1, RGBA(0xb79be0))], from: Point(0, hz), to: Point(0, h)))
            }
        }
        // A doorway that leads somewhere else.
        let dx = w * 0.2, dw = 62.0, dy = hz + 42, dh = 136.0
        p.poly([Point(dx, dy), Point(dx + dw, dy), Point(dx + dw + 88, dy + 66), Point(dx + 50, dy + 66)], .hex(0x7e6bb5, 0.35), blur: 5)
        p.box(dx - 6, dy - dh - 6, dw + 12, dh + 6, .hex(0xffffff)); p.box(dx, dy - dh, dw, dh, .linear([Stop(0, RGBA(0x27356f)), Stop(1, RGBA(0x7f6fd0))], from: Point(0, dy - dh), to: Point(0, dy)))
        for s in [(0.25, 0.2), (0.7, 0.14), (0.5, 0.42), (0.18, 0.62), (0.82, 0.5)] { p.star(dx + dw * s.0, dy - dh + dh * s.1, 3.4, RGBA(0xfff6c9)) }
        p.poly([Point(dx + dw, dy - dh), Point(dx + dw + 30, dy - dh + 13), Point(dx + dw + 30, dy + 13), Point(dx + dw, dy)], .linear([Stop(0, RGBA(0xfffaf4)), Stop(1, RGBA(0xe6c9dc))], from: Point(dx + dw, 0), to: Point(dx + dw + 30, 0))); p.circle(dx + dw + 24, dy - dh * 0.45, 2.6, .hex(0xd9a441))
        // Stairs that stop in mid-air.
        for i in 0..<7 {
            let x = w * 0.62 + Double(i) * 17, y = h * 0.53 - Double(i) * 14
            p.poly([Point(x, y), Point(x + 26, y), Point(x + 34, y + 7), Point(x + 8, y + 7)], .hex(0xffffff)); p.poly([Point(x + 8, y + 7), Point(x + 34, y + 7), Point(x + 34, y + 20), Point(x + 8, y + 20)], .hex(0xe0b9db)); p.poly([Point(x, y), Point(x + 8, y + 7), Point(x + 8, y + 20), Point(x, y + 13)], .hex(0xc79fd0))
        }
        p.cloud(w * 0.14, h * 0.24, 44, RGBA(0xffffff, 0.9)); p.cloud(w * 0.55, h * 0.36, 30, RGBA(0xffffff, 0.75))
    } live: { p, t in
        let w = p.w, h = p.h
        for (i, c) in [(0.3, 0.1, 40.0, 3.5), (0.7, 0.45, 50, 2.6), (0.1, 0.62, 56, 4.4), (0.85, 0.68, 46, 3.2)].enumerated() { p.cloud(wrap(w * c.0 + t * c.3, w + 240) - 120, h * c.1 + 4 * wave(t, 15, Double(i) * 0.4), c.2, RGBA(0xfffafd), alpha: 0.72) }
        for (i, c) in [(0.5, 0.22, 15.0, 0xffb7cf), (0.33, 0.41, 10, 0xa9c6ff), (0.9, 0.34, 11, 0xfff0a8)].enumerated() {
            let x = w * c.0, y = h * c.1 + 9 * wave(t, 8 + Double(i) * 2, Double(i) * 0.3), s = c.2, q = 0.35 * wave(t, 20, Double(i) * 0.4), col = RGBA(UInt32(c.3))
            func r(_ a: Double, _ b: Double) -> Point { Point(x + a * cos(q) - b * sin(q), y + a * sin(q) + b * cos(q)) }
            p.poly([r(0, -s), r(s, -s * 0.5), r(0, 0), r(-s, -s * 0.5)], .solid(col.mix(.white, 0.55))); p.poly([r(-s, -s * 0.5), r(0, 0), r(0, s), r(-s, s * 0.5)], .solid(col)); p.poly([r(s, -s * 0.5), r(0, 0), r(0, s), r(s, s * 0.5)], .solid(col.mix(RGBA(0x8a6fc0), 0.35)))
        }
    }

    static let aurora = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0x020616)), Stop(0.4, RGBA(0x06173a)), Stop(0.66, RGBA(0x0d3a55)), Stop(0.75, RGBA(0x176367)), Stop(1, RGBA(0x04121f))])
        p.stars(150, seed: 9, below: 0.64, color: RGBA(0xe6fbff))
        var d = Dice(3)
        func range(_ base: Double, _ amp: Double, _ n: Int, _ d: inout Dice) -> [Point] {
            (0...n).map { (k: Int) -> Point in
                let dip: Double = k % 2 == 1 ? d(0.5, 1) : d(0, 0.32)
                return Point(w * Double(k) / Double(n), h * base - dip * amp)
            }
        }
        p.ridge(range(0.72, 86, 9, &d), .linear([Stop(0, RGBA(0x1c4b62)), Stop(1, RGBA(0x0c2a3c))], from: Point(0, h * 0.6), to: Point(0, h * 0.75)))
        let front = range(0.745, 62, 13, &d)
        p.ridge(front, .linear([Stop(0, RGBA(0x0a2436)), Stop(1, RGBA(0x04101c))], from: Point(0, h * 0.66), to: Point(0, h * 0.76)))
        for i in stride(from: 1, to: front.count, by: 2) { let q = front[i]; p.poly([q, Point(q.x + 9, q.y + 14), Point(q.x + 2, q.y + 11), Point(q.x - 3, q.y + 17), Point(q.x - 9, q.y + 13)], .hex(0xcdf5f0, 0.5)) }
        p.add([.rect(x: 0, y: h * 0.745, w: w, h: h * 0.255, r: 0)], .linear([Stop(0, RGBA(0x1a7270)), Stop(0.2, RGBA(0x0a3347)), Stop(1, RGBA(0x020a14))], from: Point(0, h * 0.745), to: Point(0, h)))
        for i in 0..<26 { let y = h * 0.75 + pow(Double(i) / 26, 1.6) * h * 0.24; p.line([Point(d(0, w * 0.6), y), Point(d(w * 0.5, w), y)], RGBA(0x8ef5d6), 0.8, alpha: d(0.03, 0.16)) }
        for i in 0..<12 { let x = Double(i) / 11 * w + d(-10, 10), s = d(26, 60), y = h * 0.765 + d(0, 10); p.poly([Point(x, y - s), Point(x + s * 0.2, y), Point(x - s * 0.2, y)], .hex(0x020b13)) }
    } live: { p, t in
        let w = p.w, h = p.h
        for (k, band) in [(0.44, 0.33, 0x3dffb0, 0x1fb6c9, 23.0), (0.33, 0.27, 0x59ffd8, 0x7a5cff, 31), (0.53, 0.22, 0x9dff7a, 0x24d6a0, 19)].enumerated() {
            let n = 15, c = RGBA(UInt32(band.2)), top = RGBA(UInt32(band.3)), kk = Double(k)
            let foot = (0...n).map { (i: Int) -> Point in
                let u: Double = Double(i) / Double(n), turn: Double = 2 * .pi * t
                let slow: Double = 34 * sin(u * 5 + turn / band.4 + kk * 2), quick: Double = 14 * sin(u * 11 - turn / (band.4 * 0.6))
                return Point(u * w * 1.2 - w * 0.1, h * band.0 - slow - quick)
            }
            for i in 0..<n {
                let a = foot[i], b = foot[i + 1], hh = h * band.1 * (0.75 + 0.25 * sin(Double(i) * 1.7 + t * 0.35 + kk)), g = 0.5 + 0.5 * sin(Double(i) * 0.9 - t * 0.5 + kk * 1.3)
                p.poly([Point(a.x - 1, a.y), Point(b.x + 1, b.y), Point(b.x + 15, b.y - hh), Point(a.x + 13, a.y - hh)], .linear([Stop(0, c.alpha(0)), Stop(0.06, c.alpha(0.7)), Stop(0.4, c.mix(top, 0.6).alpha(0.3)), Stop(1, top.alpha(0))], from: Point(a.x, a.y + 6), to: Point(a.x + 8, a.y - hh)), alpha: 0.28 + 0.5 * g, blend: .screen)
            }
        }
        for i in 0..<14 { var d = Dice(UInt64(i) * 7 + 90); p.circle(d(0, w), d(0, h * 0.6), d(0.8, 1.8), .solid(.white), alpha: 0.5 + 0.5 * wave(t, d(2, 5), d.next())) }
    }

    static let deepSpace = Scene { p in
        let w = p.w, h = p.h
        p.wash(.linear([Stop(0, RGBA(0x05040f)), Stop(0.5, RGBA(0x0d0b26)), Stop(1, RGBA(0x04030b))], from: Point(w, 0), to: Point(0, h)))
        for g in [(0.2, 0.22, 0.8, 0x5b2a9c, 0.55), (0.75, 0.36, 0.72, 0x1b4fa8, 0.5), (0.5, 0.3, 0.42, 0xd1478f, 0.38), (0.85, 0.16, 0.34, 0xff8f5a, 0.28), (0.3, 0.72, 0.7, 0x27307f, 0.5)] { p.glow(w * g.0, h * g.1, w * g.2, RGBA(UInt32(g.3), g.4), blend: .screen) }
        var d = Dice(21)
        for _ in 0..<40 { let x = d(0.05, 0.95), y = 0.5 - 0.32 * x + d(-0.06, 0.06); p.glow(w * x, h * y, d(18, 52), RGBA(d.next() > 0.5 ? 0xff9ad1 : 0x8cc6ff, 0.13), blend: .screen) }
        p.stars(260, seed: 77)
        for r in [0.56, 0.78, 1.02] { p.oval(w * 0.86, h * 0.79, w * r, w * r * 0.34, .hex(0xa9b6ff, 0.22), stroke: 0.8) }
        // Ringed giant rising from the corner.
        let x = w * 0.86, y = h * 0.79, r = w * 0.3
        p.circle(x, y, r * 1.5, .radial([Stop(0.5, RGBA(0x7f8cff, 0.5)), Stop(1, RGBA(0x7f8cff, 0))], center: Point(x, y), radius: r * 1.5))
        p.circle(x, y, r, .linear([Stop(0, RGBA(0xffd9a8)), Stop(0.22, RGBA(0xe9a07c)), Stop(0.36, RGBA(0xc2719a)), Stop(0.5, RGBA(0x8a5bb0)), Stop(0.66, RGBA(0x4c3f97)), Stop(1, RGBA(0x140f3a))], from: Point(x - r * 0.5, y - r), to: Point(x + r * 0.5, y + r)))
        p.circle(x, y, r, .radial([Stop(0.55, RGBA(0x05040f, 0)), Stop(1, RGBA(0x05040f, 0.9))], center: Point(x - r * 0.45, y - r * 0.5), radius: r * 1.75))
        for k in 0..<7 {
            let rr = r * (1.38 + Double(k) * 0.07), tilt = -0.32
            p.add(Pen.smooth((0...24).map { i in let a = 0.1 + (Double.pi - 0.2) * Double(i) / 24, u = cos(a) * rr, v = sin(a) * rr * 0.26; return Point(x + u * cos(tilt) - v * sin(tilt), y + u * sin(tilt) + v * cos(tilt)) }, closed: false), .hex(k % 3 == 1 ? 0xffe2c4 : 0xc9b6ff, 0.5), stroke: 2.4)
        }
        p.circle(w * 0.17, h * 0.47, 15, .radial([Stop(0, RGBA(0xd8f3ff)), Stop(0.5, RGBA(0x5f9fd6)), Stop(1, RGBA(0x0b1a3e))], center: Point(w * 0.17 - 5, h * 0.47 - 6), radius: 22))
    } live: { p, t in
        let w = p.w, h = p.h
        for i in 0..<26 { var d = Dice(UInt64(i) * 13 + 5); let x = d(0, w), y = d(0, h), a = 0.5 + 0.5 * wave(t, d(1.8, 5), d.next()); p.circle(x, y, d(0.8, 1.7), .solid(.white), alpha: a); if i % 6 == 0 { p.star(x, y, 9 * a, RGBA(0xdfe8ff), inner: 0.06, alpha: a * 0.8) } }
        for (i, r) in [0.56, 0.78, 1.02].enumerated() {
            let a = 2 * .pi * t / (46 + Double(i) * 27) + Double(i) * 2.2 + 2, x = w * 0.86 + cos(a) * w * r, y = h * 0.79 + sin(a) * w * r * 0.34, c = [RGBA(0xbfe3ff), RGBA(0xffc7a0), RGBA(0xd3b8ff)][i]
            p.circle(x, y, 5 + Double(i) * 1.6, .radial([Stop(0, .white), Stop(0.5, c), Stop(1, c.mix(.black, 0.8))], center: Point(x + 2, y + 1), radius: 9))
        }
        let s = wrap(t, 9)
        if s < 1.1 { let u = s / 1.1, x = w * (0.95 - 0.8 * u), y = h * (0.08 + 0.2 * u); p.add(Pen.poly([Point(x, y), Point(x + 90, y - 50)], closed: false), .linear([Stop(0, .white), Stop(1, RGBA(0xffffff, 0))], from: Point(x, y), to: Point(x + 90, y - 50)), stroke: 1.8, alpha: sin(u * .pi)) }
    }

    static let kawaii = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0xbfe3ff)), Stop(0.35, RGBA(0xe3d5ff)), Stop(0.7, RGBA(0xffd3e8)), Stop(1, RGBA(0xfff0d6))])
        for i in 0..<9 { for j in 0..<16 where (i + j) % 2 == 0 { p.circle(Double(i) * w / 8, Double(j) * 56 + 20, 4, .hex(0xffffff, 0.42)) } }
        for (i, c) in [0xffb3c7, 0xffd8a8, 0xfff3b0, 0xbff0cf, 0xb8dcff, 0xd9c4ff].enumerated() { p.circle(w * 0.5, h * 0.58, w * 0.62 - Double(i) * 15, .hex(UInt32(c), 0.85), stroke: 15.4) }
        func cloud(_ x: Double, _ y: Double, _ s: Double, _ c: UInt32, face: Bool) {
            for q in [(-0.95, 0.15, 0.45), (-0.45, -0.2, 0.58), (0.2, -0.32, 0.66), (0.82, 0.05, 0.5)] { p.circle(x + q.0 * s, y + q.1 * s, q.2 * s, .hex(c)) }
            p.box(x - 1.38 * s, y + 0.02 * s, 2.7 * s, 0.58 * s, .hex(c), r: 0.29 * s)
            guard face else { return }
            for e in [-0.34, 0.34] { p.oval(x + e * s, y + 0.03 * s, 0.07 * s, 0.1 * s, .hex(0x5b4664)); p.circle(x + e * s - 0.02 * s, y - 0.01 * s, 0.03 * s, .solid(.white)); p.oval(x + e * 1.75 * s, y + 0.2 * s, 0.13 * s, 0.08 * s, .hex(0xffa3bd, 0.85)) }
            p.add([.move(Point(x - 0.11 * s, y + 0.14 * s)), .quad(Point(x - 0.05 * s, y + 0.25 * s), Point(x, y + 0.15 * s)), .quad(Point(x + 0.05 * s, y + 0.25 * s), Point(x + 0.11 * s, y + 0.14 * s))], .hex(0x5b4664), stroke: max(1.4, 0.035 * s))
        }
        cloud(w * 0.12, h * 0.6, 58, 0xffffff, face: true); cloud(w * 0.9, h * 0.61, 50, 0xffffff, face: true)
        cloud(w * 0.8, h * 0.13, 36, 0xffffff, face: false); cloud(w * 0.18, h * 0.2, 30, 0xfffafc, face: false)
        for (k, c) in [0xffc2da, 0xffdcec, 0xffffff].enumerated() { let y = h * (0.82 + Double(k) * 0.065); for i in -1...Int(w / 44) + 1 { p.circle(Double(i) * 44 + Double(k % 2) * 22, y, 29, .hex(UInt32(c))) }; p.box(0, y, w, h, .hex(UInt32(c))) }
    } live: { p, t in
        let c: [UInt32] = [0xff9dbf, 0xfff1a1, 0xb9d9ff, 0xd6beff, 0xffffff]
        p.drift(15, seed: 40, t: t, speed: 8...20, up: true, sway: 16) { p, x, y, life, d in
            let s = d(5, 12), col = RGBA(c[Int(d(0, 4.99))]), q = 0.3 * wave(t, 4, d.next()), a = min(1, 5 * (1 - life)) * 0.95
            if d.next() > 0.5 { p.heart(x, y, s, .solid(col), alpha: a); p.oval(x - s * 0.4, y - s * 0.3, s * 0.2, s * 0.14, .solid(.white), alpha: 0.8 * a) } else { p.add(Pen.smooth(Pen.starPoints(x, y, s * 1.2, 5, 0.58, q), closed: true), .solid(col), alpha: a) }
        }
    }

    static let abyss = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0x0a3a5c)), Stop(0.22, RGBA(0x05213f)), Stop(0.55, RGBA(0x020d20)), Stop(1, RGBA(0x01040c))])
        p.glow(w * 0.55, -20, w * 0.95, RGBA(0x4fd6f5, 0.5), blend: .screen)
        p.hill([Point(-20, h * 0.86), Point(w * 0.2, h * 0.8), Point(w * 0.45, h * 0.88), Point(w * 0.75, h * 0.79), Point(w + 20, h * 0.86)], .hex(0x03182b))
        p.hill([Point(-20, h * 0.92), Point(w * 0.3, h * 0.93), Point(w * 0.6, h * 0.87), Point(w + 20, h * 0.94)], .hex(0x010a15))
        var d = Dice(8)
        for i in 0..<11 {
            let x = d(0, w), base = h * d(0.87, 0.95), hh = d(36, 120), bend = d(-16, 16)
            let pts = [Point(x, base + 20), Point(x + bend, base - hh * 0.4), Point(x - bend * 0.6, base - hh * 0.75), Point(x + bend, base - hh)]
            p.curve(pts, RGBA(0x021222), 4); if i % 2 == 0 { p.glow(pts[3].x, pts[3].y, 15, RGBA(0x37f3e0, 0.9)); p.circle(pts[3].x, pts[3].y, 2.3, .hex(0xc8fff8)) }
        }
        for _ in 0..<24 { let x = d(0, w), y = h * d(0.88, 0.99); p.circle(x, y, d(0.8, 2), .hex(0x2be6ff), alpha: d(0.3, 0.8)) }
    } live: { p, t in
        let w = p.w, h = p.h
        for i in 0..<5 { p.ray(w * (0.3 + 0.13 * Double(i)), -40, .pi / 2 + (Double(i) - 2) * 0.14 + 0.04 * wave(t, 17, Double(i) * 0.3), 0.045, h * 0.72, RGBA(0x6fe3ff), alpha: 0.13 + 0.07 * wave(t, 9, Double(i) * 0.37)) }
        p.drift(30, seed: 300, t: t, speed: 2...9, up: false, sway: 14) { p, x, y, _, d in p.circle(x, y, d(0.5, 1.6), .hex(0xa8ecff), alpha: d(0.15, 0.6)) }
        for (i, j) in [(0.22, 0.34, 34.0, 0x39e7ff), (0.8, 0.52, 24, 0xa07bff), (0.58, 0.18, 15, 0x5affd0)].enumerated() {
            let beat = wave(t, 3.6 + Double(i), Double(i) * 0.33), x = w * j.0 + 16 * wave(t, 21, Double(i) * 0.4), y = h * j.1 - 12 * beat + 20 * wave(t, 33, Double(i) * 0.2), s = j.2, c = RGBA(UInt32(j.3)), rx = s * (1 - 0.1 * beat), ry = s * (0.78 + 0.1 * beat)
            p.glow(x, y, s * 3, c.alpha(0.34), blend: .screen)
            for k in 0..<7 {
                let u = (Double(k) - 3) / 3, len = s * (k % 2 == 0 ? 2.9 : 2)
                let strand = (0...4).map { (m: Int) -> Point in
                    let v: Double = Double(m) / 4, sway: Double = sin(2 * .pi * (t / 4 - v * 0.8) + Double(k)), base: Double = x + u * rx * (0.75 - 0.2 * v)
                    return Point(base + s * 0.2 * v * sway, y + len * v)
                }
                p.add(Pen.smooth(strand, closed: false), .linear([Stop(0, c.alpha(0.75)), Stop(1, c.alpha(0))], from: Point(x, y), to: Point(x, y + len)), stroke: k % 2 == 0 ? 1.1 : 2)
            }
            p.add([.move(Point(x - rx, y + ry * 0.2)), .curve(Point(x - rx, y - ry * 1.25), Point(x + rx, y - ry * 1.25), Point(x + rx, y + ry * 0.2)), .quad(Point(x + rx * 0.5, y + ry * 0.5), Point(x, y + ry * 0.22)), .quad(Point(x - rx * 0.5, y + ry * 0.5), Point(x - rx, y + ry * 0.2)), .close], .radial([Stop(0, RGBA(0xffffff, 0.8)), Stop(0.35, c.alpha(0.55)), Stop(1, c.alpha(0.2))], center: Point(x, y - ry * 0.1), radius: s * 1.1))
            p.add([.move(Point(x - rx, y + ry * 0.2)), .curve(Point(x - rx, y - ry * 1.25), Point(x + rx, y - ry * 1.25), Point(x + rx, y + ry * 0.2))], .solid(c.mix(.white, 0.6)), stroke: 1, alpha: 0.8)
        }
    }
}
