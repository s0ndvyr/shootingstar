import Foundation

extension Scene {
    static let aeroGlass = Scene { p in
        let w = p.w, h = p.h
        p.wash(.linear([Stop(0, RGBA(0x0b3f7f)), Stop(0.35, RGBA(0x1b74b8)), Stop(0.6, RGBA(0x1c8fc4)), Stop(1, RGBA(0x062a5c))], from: Point(0, 0), to: Point(w, h)))
        p.glow(w * 0.52, h * 0.44, w * 0.95, RGBA(0x86eaff, 0.85), blend: .screen); p.glow(w * 0.5, h * 0.42, w * 0.3, RGBA(0xffffff, 0.6), blend: .screen)
        p.glow(w * 0.1, h * 0.9, w * 0.7, RGBA(0x4be08a, 0.4), blend: .screen); p.glow(w, h * 0.08, w * 0.6, RGBA(0xa7c7ff, 0.5), blend: .screen)
        for i in 0..<9 {
            let k = Double(i), y = h * (0.3 + 0.045 * k)
            p.add([.move(Point(-30, y + 130 - k * 9)), .curve(Point(w * 0.3, y - 110), Point(w * 0.62, y + 190 - k * 12), Point(w + 30, y - 70 + k * 15)), .line(Point(w + 30, y - 52 + k * 15)), .curve(Point(w * 0.62, y + 216 - k * 12), Point(w * 0.3, y - 76), Point(-30, y + 138 - k * 9)), .close], .linear([Stop(0, RGBA(0xffffff, 0)), Stop(0.45, RGBA(0xd9fbff, 0.34)), Stop(1, RGBA(0xffffff, 0))], from: Point(0, 0), to: Point(w, 0)), blend: .screen)
        }
        // Ghosted glass windows, as if dragged and dropped long ago.
        for q in [(0.56, 0.1, 190.0, 130.0), (-0.1, 0.68, 210, 150)] { let x = w * q.0, y = h * q.1; p.box(x, y, q.2, q.3, .linear([Stop(0, RGBA(0xffffff, 0.3)), Stop(0.5, RGBA(0xffffff, 0.06)), Stop(1, RGBA(0xffffff, 0.16))], from: Point(x, y), to: Point(x + q.2, y + q.3)), r: 9); p.box(x, y, q.2, q.3, .hex(0xffffff, 0.45), r: 9, stroke: 1); p.box(x + 7, y + 25, q.2 - 14, q.3 - 32, .hex(0x06305f, 0.25), r: 2) }
    } live: { p, t in
        let w = p.w, h = p.h
        for i in 0..<3 {
            let k = Double(i), x = wrap(t * (26 + 9 * k) + k * 200, w * 2.4) - w * 0.7, y = h * (0.24 + 0.27 * k)
            p.add([.move(Point(x - 190, y + 46)), .curve(Point(x - 60, y - 30), Point(x + 60, y + 50), Point(x + 190, y - 34))], .linear([Stop(0, RGBA(0xffffff, 0)), Stop(0.5, RGBA(0xe5fdff)), Stop(1, RGBA(0xffffff, 0))], from: Point(x - 190, y), to: Point(x + 190, y)), stroke: 2.2, alpha: 0.75, blend: .screen)
            p.glow(x, y + 8, 52, RGBA(0xcaf8ff, 0.7), blend: .screen)
        }
        p.glow(w * 0.52, h * 0.44, w * 0.55, RGBA(0xb5f4ff, 0.5), alpha: 0.5 + 0.5 * wave(t, 12), blend: .screen)
    }

    static let retroTech = Scene { p in
        let w = p.w, h = p.h
        p.wash(.linear([Stop(0, RGBA(0x36c5c9)), Stop(0.5, RGBA(0x1fa3b8)), Stop(1, RGBA(0x0f7595))], from: Point(0, 0), to: Point(w, h)))
        // The circuit board shows through the plastic.
        var d = Dice(19)
        p.box(w * 0.07, h * 0.09, w * 0.86, h * 0.8, .hex(0x0c6b72, 0.5), r: 20)
        for i in 0..<30 {
            var x = w * 0.1 + d(0, w * 0.75), y = h * 0.12 + d(0, h * 0.7); var pts = [Point(x, y)]
            for k in 0..<4 { if k % 2 == 0 { x = min(w * 0.9, max(w * 0.1, x + d(-90, 90))) } else { let s = d(-46, 46); y = min(h * 0.86, max(h * 0.11, y + s)) }; pts.append(Point(x, y)) }
            p.line(pts, RGBA(i % 4 == 0 ? 0xffd25e : 0x8ff0e3), 1.5, alpha: 0.35); p.circle(pts[0].x, pts[0].y, 3, .hex(0xffe08a), alpha: 0.6); p.circle(pts[4].x, pts[4].y, 3, .hex(0xffe08a), alpha: 0.6)
        }
        for c in [(0.18, 0.2, 76.0, 50.0), (0.6, 0.56, 92, 62), (0.24, 0.68, 60, 60)] { let x = w * c.0, y = h * c.1; for k in 0..<8 { p.box(x + 6 + Double(k) * (c.2 - 14) / 7.4, y - 6, 4, c.3 + 12, .hex(0xd7e0e0, 0.6)) }; p.box(x, y, c.2, c.3, .hex(0x12343c, 0.72), r: 4); p.circle(x + 9, y + 9, 3, .hex(0x6b9aa0)) }
        p.wash(.linear([Stop(0, RGBA(0x5ce6e2, 0.62)), Stop(0.45, RGBA(0x22b2c4, 0.5)), Stop(1, RGBA(0x0d7ea4, 0.72))], from: Point(0, 0), to: Point(w, h)))
        p.add([.move(Point(-10, -10)), .line(Point(w * 0.72, -10)), .curve(Point(w * 0.44, h * 0.2), Point(w * 0.2, h * 0.34), Point(-10, h * 0.48)), .close], .linear([Stop(0, RGBA(0xffffff, 0.5)), Stop(1, RGBA(0xffffff, 0.05))], from: Point(0, 0), to: Point(w * 0.4, h * 0.4)))
        for q in [(18.0, 62.0), (w - 18, 62), (18, h - 20), (w - 18, h - 20)] { p.circle(q.0, q.1, 8, .linear([Stop(0, RGBA(0xf6fbfb)), Stop(1, RGBA(0x7c9a9e))], from: Point(q.0 - 8, q.1 - 8), to: Point(q.0 + 8, q.1 + 8))); p.line([Point(q.0 - 4.5, q.1 - 3), Point(q.0 + 4.5, q.1 + 3)], RGBA(0x3c5c60), 2); p.line([Point(q.0 + 3, q.1 - 4.5), Point(q.0 - 3, q.1 + 4.5)], RGBA(0x3c5c60), 2) }
        for i in 0..<9 { for j in 0..<5 { p.circle(w * 0.5 + (Double(i) - 4) * 13, h * 0.945 + (Double(j) - 2) * 10, 2.7, .hex(0x07485c, 0.75)) } }
    } live: { p, t in
        let w = p.w, h = p.h
        for (i, c) in [0xff4f5e, 0xffd43b, 0x7dff6a, 0xff8c2e].enumerated() { let beat: Double = sin(t * (1.7 + Double(i) * 0.9) + Double(i) * 2), on: Bool = beat > 0.1, x: Double = w * 0.72 + Double(i) * 17, y = 66.0, k: RGBA = RGBA(UInt32(c)); if on { p.glow(x, y, 17, k.alpha(0.9), blend: .screen) }; p.circle(x, y, 4.2, .radial([Stop(0, on ? .white : k.mix(.black, 0.3)), Stop(1, on ? k : k.mix(.black, 0.55))], center: Point(x - 1, y - 1), radius: 5)) }
        for g in [(0.9, 0.79, 34.0, 0.5), (0.76, 0.835, 23.0, -0.74)] {
            let x = w * g.0, y = h * g.1, n = g.2 > 30 ? 12 : 8, turn = (t * 0.6).rounded(.down) * g.3 + min(1, (t * 0.6 - (t * 0.6).rounded(.down)) * 5) * g.3
            p.poly((0..<n * 4).map { i in let a = Double(i) * .pi / Double(2 * n) + turn, r = i % 4 < 2 ? g.2 : g.2 * 0.78; return Point(x + cos(a) * r, y + sin(a) * r) }, .hex(0xff8a3c, 0.42)); p.circle(x, y, g.2 * 0.36, .hex(0x0d7ea4, 0.7))
        }
        let seg = Int(wrap(t * 2.2, 10)); for i in 0..<10 { p.box(w * 0.09 + Double(i) * 9, 60, 6, 12, .hex(i <= seg ? 0xb8ff5e : 0x0b5b6a, i <= seg ? 0.95 : 0.5), r: 1.5) }
    }

    static let analog = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0x120a24)), Stop(0.4, RGBA(0x2b1240)), Stop(0.62, RGBA(0x5a1f4f)), Stop(1, RGBA(0x0b0716))])
        p.glow(w * 0.5, h * 0.42, w * 0.9, RGBA(0xff4e88, 0.35), blend: .screen)
        // A test card seen through a tired tube.
        let bars: [UInt32] = [0xc8c8c0, 0xc4bf3c, 0x3fbdbb, 0x3cb44a, 0xb84bb5, 0xb8403c, 0x3f48b8]
        let x0 = w * 0.08, bw = w * 0.84 / 7, y0 = h * 0.16, bh = h * 0.34
        for (i, c) in bars.enumerated() { for (dx, tint, a) in [(-3.0, 0xff2f5f, 0.3), (3, 0x22e0ff, 0.3), (0, c, 0.62)] { p.box(x0 + Double(i) * bw + dx, y0, bw + 0.6, bh, .hex(UInt32(tint), a), blend: a < 0.5 ? .screen : .normal) } }
        for i in 0..<7 { p.box(x0 + Double(i) * bw, y0 + bh, bw + 0.6, h * 0.03, .hex([0x3f48b8, 0x141414, 0xb84bb5, 0x141414, 0x3fbdbb, 0x141414, 0xc8c8c0][i], 0.6)) }
        for i in 0..<8 { p.box(x0 + Double(i) * w * 0.105, y0 + bh + h * 0.03, w * 0.105 + 0.6, h * 0.05, .hex(UInt32(i) * 0x242424, 0.7)) }
        p.circle(w * 0.5, y0 + bh * 0.52, bh * 0.36, .hex(0xffffff, 0.5), stroke: 1.6); p.line([Point(w * 0.5, y0 + bh * 0.1), Point(w * 0.5, y0 + bh * 0.94)], RGBA(0xffffff, 0.45), 1.2); p.line([Point(w * 0.16, y0 + bh * 0.52), Point(w * 0.84, y0 + bh * 0.52)], RGBA(0xffffff, 0.45), 1.2)
        for i in 0..<9 { let y = h * 0.66 + pow(Double(i) / 9, 1.8) * h * 0.34; p.line([Point(0, y), Point(w, y)], RGBA(0xff5fa2), 1, alpha: 0.25) }
        for i in -9...9 { p.line([Point(w * 0.5 + Double(i) * 14, h * 0.66), Point(w * 0.5 + Double(i) * 74, h)], RGBA(0xff5fa2), 1, alpha: 0.2) }
        for i in 0..<Int(h / 3) { p.box(0, Double(i) * 3, w, 1.1, .hex(0x000000, 0.28)) }
        var d = Dice(99); for _ in 0..<420 { p.box(d(0, w), d(0, h), d(0.6, 2.4), 0.9, .hex(0xffffff), alpha: d(0.03, 0.2)) }
        p.wash(.radial([Stop(0.45, RGBA(0x000000, 0)), Stop(1, RGBA(0x000000, 0.8))], center: Point(w / 2, h * 0.45), radius: h * 0.66))
    } live: { p, t in
        let w = p.w, h = p.h, q = (t * 12).rounded(.down)
        let y = wrap(t * 46, h * 1.5) - h * 0.1
        p.box(0, y, w, 46, .linear([Stop(0, RGBA(0xffffff, 0)), Stop(0.5, RGBA(0xffffff, 0.09)), Stop(1, RGBA(0xffffff, 0))], from: Point(0, y), to: Point(0, y + 46)))
        var d = Dice(UInt64(q) &+ 3)
        for _ in 0..<16 { p.box(d(-20, w), h - d(4, 60), d(14, 110), d(0.8, 2.6), .hex(0xffffff), alpha: d(0.08, 0.5)) }
        if Int(q) % 47 < 3 { let yy = d(0.1, 0.8) * h; p.box(0, yy, w, d(3, 12), .hex(0x35f0ff, 0.2), blend: .screen); p.box(d(-12, 12), yy + 9, w, 3, .hex(0xff3b7a, 0.3), blend: .screen) }
        for _ in 0..<26 { p.box(d(0, w), d(0, h), d(1, 3), 1, .hex(0xffffff), alpha: d(0.05, 0.3)) }
        p.wash(.solid(.black), alpha: 0.03 + 0.03 * d.next())
    }

    static let macintosh = Scene { p in
        let w = p.w, h = p.h
        p.wash(.hex(0xffffff))
        // The one-bit desktop: every other pixel, at a size the eye still reads as pattern.
        let s = 2.0
        var path: [Seg] = []
        for j in 0..<Int(h / s) where j % 2 == 0 { for i in stride(from: (j / 2) % 2, to: Int(w / s), by: 2) { path.append(.rect(x: Double(i) * s, y: Double(j) * s, w: s, h: s, r: 0)) } }
        p.add(path, .hex(0x000000, 0.62))
        func icon(_ x: Double, _ y: Double, _ rows: [String]) {
            for (j, r) in rows.enumerated() { for (i, c) in r.enumerated() where c != " " { p.box(x + Double(i) * 3, y + Double(j) * 3, 3, 3, .hex(c == "#" ? 0x000000 : 0xffffff)) } }
        }
        icon(20, h - 150, ["###############", "#.............#", "#.###########.#", "#.#.........#.#", "#.#.........#.#", "#.#.........#.#", "#.#.........#.#", "#.###########.#", "#.............#", "#.......#####.#", "#.............#", "###############", " #...........# ", " ############# "])
        icon(w - 59, h - 150, ["    #####    ", "   #.....#   ", "#############", "#...........#", "#############", " #.........# ", " #.#.#.#.#.# ", " #.#.#.#.#.# ", " #.#.#.#.#.# ", " #.#.#.#.#.# ", " #.#.#.#.#.# ", " #.........# ", " ########### "])
    } live: { p, t in
        // A wristwatch, patiently waiting.
        let x = p.w / 2, y = p.h - 130, k = Int(wrap(t, 8)), a = Double(k) * .pi / 4 - .pi / 2
        p.box(x - 7, y - 18, 14, 36, .hex(0x000000)); p.box(x - 4, y - 16, 8, 32, .hex(0xffffff)); p.circle(x, y, 12, .hex(0x000000)); p.circle(x, y, 9.5, .hex(0xffffff))
        p.line([Point(x, y), Point(x + cos(a) * 6.5, y + sin(a) * 6.5)], .black, 2); p.line([Point(x, y), Point(x, y - 5)], .black, 2)
    }
}
