import Foundation

extension Scene {
    static let celestia = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0xf9dfa4)), Stop(0.25, RGBA(0xffeecb)), Stop(0.55, RGBA(0xfde3cf)), Stop(0.8, RGBA(0xe9d6ea)), Stop(1, RGBA(0xfff4df))])
        p.glow(w * 0.5, h * 0.2, w * 1.1, RGBA(0xffffff, 0.95)); p.glow(w * 0.5, h * 0.2, w * 0.4, RGBA(0xffe08a, 0.7))
        for r in [64.0, 76, 104] { p.circle(w * 0.5, h * 0.2, r, .hex(0xc9962f, 0.55), stroke: r == 76 ? 2.2 : 0.9) }
        for i in 0..<24 { let a = Double(i) * .pi / 12, r1 = i % 2 == 0 ? 130.0 : 116; p.line([Point(w * 0.5 + cos(a) * 82, h * 0.2 + sin(a) * 82), Point(w * 0.5 + cos(a) * r1, h * 0.2 + sin(a) * r1)], RGBA(0xc9962f), i % 2 == 0 ? 1.5 : 0.8, alpha: 0.6) }
        // Temples resting on cloud.
        func temple(_ x: Double, _ y: Double, _ s: Double) {
            let stone = Paint.linear([Stop(0, RGBA(0xfffdf6)), Stop(1, RGBA(0xe5cfa8))], from: Point(x, y), to: Point(x + s, y + s))
            p.poly([Point(x - s * 0.06, y), Point(x + s * 0.5, y - s * 0.3), Point(x + s * 1.06, y)], stone); p.poly([Point(x + s * 0.1, y - s * 0.03), Point(x + s * 0.5, y - s * 0.24), Point(x + s * 0.9, y - s * 0.03)], .hex(0xdcb56a, 0.7))
            p.box(x - s * 0.03, y, s * 1.06, s * 0.08, stone); p.box(x - s * 0.03, y + s * 0.07, s * 1.06, 1.5, .hex(0xc9962f))
            for i in 0..<5 { let cx = x + s * (0.03 + 0.205 * Double(i)); p.box(cx, y + s * 0.08, s * 0.1, s * 0.6, .linear([Stop(0, RGBA(0xffffff)), Stop(0.5, RGBA(0xf3e2c4)), Stop(1, RGBA(0xc9a877))], from: Point(cx, 0), to: Point(cx + s * 0.1, 0))) }
            p.box(x - s * 0.08, y + s * 0.68, s * 1.16, s * 0.08, stone); p.box(x - s * 0.14, y + s * 0.76, s * 1.28, s * 0.08, stone)
            p.poly([Point(x - s * 0.14, y + s * 0.84), Point(x + s * 1.14, y + s * 0.84), Point(x + s * 0.8, y + s * 1.14), Point(x + s * 0.5, y + s * 1.3), Point(x + s * 0.2, y + s * 1.1)], .linear([Stop(0, RGBA(0xe8d3b0)), Stop(1, RGBA(0xcfae9c, 0.5))], from: Point(0, y + s * 0.84), to: Point(0, y + s * 1.3)))
        }
        temple(w * 0.05, h * 0.47, 96); temple(w * 0.7, h * 0.42, 72); temple(w * 0.44, h * 0.56, 46)
        for c in [(0.18, 0.62, 76.0), (0.8, 0.56, 68), (0.52, 0.64, 56), (0.02, 0.74, 88), (0.95, 0.76, 92), (0.5, 0.82, 110), (0.14, 0.93, 110), (0.86, 0.95, 118)] { p.cloud(w * c.0, h * c.1, c.2, RGBA(0xfffdf8), shade: RGBA(0xe9bfa6, 0.5)) }
    } live: { p, t in
        let w = p.w, h = p.h
        for i in 0..<9 { p.ray(w * 0.5, h * 0.2, Double(i) * .pi * 2 / 9 + t * 0.02, 0.06, h * 0.75, RGBA(0xfff2c4), alpha: 0.34 + 0.12 * wave(t, 8, Double(i) * 0.23), blend: .softLight) }
        for (i, c) in [(0.2, 0.36, 46.0, 4.0), (0.75, 0.7, 62, 3), (0.5, 0.9, 74, 5)].enumerated() { p.cloud(wrap(w * c.0 + t * c.3, w + 260) - 130, h * c.1 + 3 * wave(t, 14, Double(i) * 0.3), c.2, .white, alpha: 0.72) }
        p.drift(24, seed: 140, t: t, speed: 4...13, up: true, sway: 18) { p, x, y, life, d in let a = sin(life * .pi) * (0.55 + 0.45 * wave(t, d(1.6, 3.4), d.next())); p.star(x, y, d(3, 8), RGBA(0xd9a22e), inner: 0.22, alpha: a) }
    }

    static let enchanted = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0x0d0a2c)), Stop(0.3, RGBA(0x251655)), Stop(0.58, RGBA(0x3a2a7c)), Stop(0.75, RGBA(0x1d3c5e)), Stop(1, RGBA(0x07131f))])
        p.circle(w * 0.7, h * 0.15, 38, .hex(0xfff3d2)); p.circle(w * 0.7 + 15, h * 0.15 - 8, 33, .hex(0x1a1244)); p.glow(w * 0.7, h * 0.15, 150, RGBA(0xd9c2ff, 0.5), blend: .screen)
        p.stars(70, seed: 31, below: 0.4, color: RGBA(0xffeeff)); p.glow(w * 0.45, h * 0.66, w * 0.8, RGBA(0x5cf0d0, 0.4), blend: .screen)
        var d = Dice(5)
        for (layer, c) in [0x33286e, 0x211a50, 0x120f33].enumerated() { for i in 0..<(8 - layer * 2) {
            let x = Double(i) / Double(7 - layer * 2) * w + d(-22, 22), tw = 8.0 + 9 * Double(layer), base = h * (0.68 + 0.05 * Double(layer)), lean = d(-28, 28), col = RGBA(UInt32(c))
            p.add([.move(Point(x - tw, base + 40)), .curve(Point(x - tw * 0.3, h * 0.5), Point(x + lean, h * 0.3), Point(x + lean - tw * 0.3, h * 0.06)), .line(Point(x + lean + tw * 0.3, h * 0.06)), .curve(Point(x + lean + tw * 0.5, h * 0.3), Point(x + tw * 0.4, h * 0.5), Point(x + tw, base + 40)), .close], .solid(col))
            for k in 0..<3 { let y = h * (0.12 + 0.1 * Double(k)), s = k % 2 == 0 ? 1.0 : -1; p.curve([Point(x + lean * 0.8, y + 30), Point(x + lean + s * 26, y + 6), Point(x + lean + s * 40, y - 20), Point(x + lean + s * 62, y - 24)], col, tw * 0.2) }
            for _ in 0..<5 { p.circle(x + lean + d(-50, 50), h * d(-0.02, 0.16), d(18, 42), .solid(col.mix(RGBA(0x2c6f78), 0.25)), alpha: 0.9) }
        } }
        p.hill([Point(-20, h * 0.8), Point(w * 0.3, h * 0.77), Point(w * 0.7, h * 0.82), Point(w + 20, h * 0.78)], .linear([Stop(0, RGBA(0x1f5a55)), Stop(1, RGBA(0x060f1a))], from: Point(0, h * 0.77), to: Point(0, h)))
        for m in Scene.mushrooms {
            let x = w * m.0, y = h * m.1, s = m.2, c = RGBA(m.3)
            p.glow(x, y - s * 0.7, s * 2.6, c.alpha(0.5), blend: .screen)
            p.add([.move(Point(x - s * 0.15, y)), .curve(Point(x - s * 0.1, y - s * 0.4), Point(x - s * 0.18, y - s * 0.6), Point(x - s * 0.14, y - s * 0.8)), .line(Point(x + s * 0.14, y - s * 0.8)), .curve(Point(x + s * 0.18, y - s * 0.6), Point(x + s * 0.12, y - s * 0.4), Point(x + s * 0.2, y)), .close], .linear([Stop(0, RGBA(0xfff6e0)), Stop(1, c.mix(RGBA(0x2a2450), 0.6))], from: Point(x, y - s), to: Point(x, y)))
            p.oval(x, y - s * 0.76, s * 0.6, s * 0.14, .solid(c.mix(.white, 0.65)))
            p.add([.move(Point(x - s * 0.72, y - s * 0.74)), .curve(Point(x - s * 0.62, y - s * 1.6), Point(x + s * 0.62, y - s * 1.6), Point(x + s * 0.72, y - s * 0.74)), .quad(Point(x, y - s * 0.96), Point(x - s * 0.72, y - s * 0.74)), .close], .radial([Stop(0, c.mix(.white, 0.6)), Stop(0.6, c), Stop(1, c.mix(RGBA(0x3a1466), 0.5))], center: Point(x - s * 0.2, y - s * 1.2), radius: s))
            for q in [(-0.36, -1.0, 0.09), (0.02, -1.22, 0.12), (0.36, -0.98, 0.08), (0.14, -0.94, 0.05)] { p.oval(x + q.0 * s, y + q.1 * s, q.2 * s * 1.1, q.2 * s * 0.8, .hex(0xffffff, 0.9)) }
        }
        for i in 0..<30 { let x = Double(i) / 29 * w, y = h * d(0.93, 1.02); p.leaf(x, y, d(28, 66), -.pi / 2 + d(-0.5, 0.5), .hex(i % 2 == 0 ? 0x12383f : 0x1c5350), width: 0.14) }
    } live: { p, t in
        let w = p.w, h = p.h
        for (i, m) in Scene.mushrooms.enumerated() { p.glow(w * m.0, h * m.1 - m.2, m.2 * 2.3, RGBA(m.3).alpha(0.6), alpha: 0.5 + 0.5 * wave(t, 4 + Double(i), Double(i) * 0.3), blend: .screen) }
        for i in 0..<20 { var d = Dice(UInt64(i) * 23 + 7); let x = d(0, w) + 30 * wave(t, d(9, 17), d.next()), y = h * d(0.3, 0.94) + 24 * wave(t, d(7, 13), d.next()), a = pow(0.5 + 0.5 * wave(t, d(2, 4.5), d.next()), 2); p.glow(x, y, 15, RGBA(0xf9ff9c, 0.95), alpha: a, blend: .screen); p.circle(x, y, 1.7, .hex(0xffffe6), alpha: a) }
        p.drift(14, seed: 820, t: t, speed: 6...15, up: true, sway: 20) { p, x, y, life, d in p.star(x, y, d(3, 7), RGBA(d.next() > 0.5 ? 0xff9df0 : 0x8cf5ff), inner: 0.16, turn: t * 0.5, alpha: sin(life * .pi) * (0.4 + 0.6 * abs(wave(t, 2.4, d.next())))) }
    }
    static let mushrooms: [(Double, Double, Double, UInt32)] = [(0.13, 0.9, 62, 0xff5fa8), (0.29, 0.93, 34, 0x4fe3ff), (0.88, 0.89, 54, 0x9b6bff), (0.72, 0.94, 32, 0xffb04f), (0.52, 0.97, 24, 0x54ffb0)]

    static let cottagecore = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0xfbf3de)), Stop(1, RGBA(0xf3e6c8))])
        var d = Dice(28)
        for _ in 0..<260 { let x = d(0, w), y = d(0, h); p.line([Point(x, y), Point(x + d(-9, 9), y + d(-3, 3))], RGBA(0xb59a68), 0.6, alpha: d(0.06, 0.2)) }
        // Watercolour meadow with a cottage, painted into the page.
        p.glow(w * 0.72, h * 0.17, 130, RGBA(0xffe3a0, 0.8))
        for (i, c) in [0xc9d8b0, 0xaec596, 0x93b07c].enumerated() { let y = h * (0.6 + 0.065 * Double(i)); p.hill([Point(-30, y + 12), Point(w * 0.25, y - 14), Point(w * 0.6, y + 12), Point(w + 30, y - 10)], .linear([Stop(0, RGBA(UInt32(c), 0.75)), Stop(1, RGBA(UInt32(c), 0.15))], from: Point(0, y - 14), to: Point(0, y + 150)), blur: 1.2) }
        let x = w * 0.63, y = h * 0.6
        p.box(x, y - 42, 84, 46, .hex(0xfff7e6, 0.95)); p.box(x + 60, y - 92, 11, 30, .hex(0xb98a72)); p.add([.move(Point(x - 13, y - 38)), .quad(Point(x + 18, y - 74), Point(x + 22, y - 82)), .line(Point(x + 64, y - 82)), .quad(Point(x + 72, y - 66), Point(x + 97, y - 38)), .close], .hex(0xb9835f)); p.box(x + 35, y - 25, 17, 29, .hex(0x7d9069), r: 7)
        for q in [10.0, 61] { p.box(x + q, y - 27, 14, 14, .hex(0xffdf8f)); p.line([Point(x + q + 7, y - 27), Point(x + q + 7, y - 13)], RGBA(0x8a6b4d), 1.2); p.line([Point(x + q, y - 20), Point(x + q + 14, y - 20)], RGBA(0x8a6b4d), 1.2) }
        for i in 0..<15 { let fx = w * 0.02 + Double(i) * 15; p.box(fx, h * 0.632, 4.5, 24, .hex(0xfffaf0, 0.9), r: 2) }; p.box(0, h * 0.64, w * 0.56, 3, .hex(0xfffaf0, 0.9))
        func flower(_ x: Double, _ y: Double, _ s: Double, _ c: UInt32, _ d: inout Dice) { let a = d(0, 1.2); for k in 0..<6 { let q = a + Double(k) * 1.047; p.oval(x + cos(q) * s * 0.55, y + sin(q) * s * 0.55, s * 0.42, s * 0.42, .radial([Stop(0, RGBA(c).mix(.white, 0.45)), Stop(1, RGBA(c))], center: Point(x + cos(q) * s * 0.3, y + sin(q) * s * 0.3), radius: s * 0.8), alpha: 0.92) }; p.circle(x, y, s * 0.3, .hex(0xe9b84d)) }
        let cs: [UInt32] = [0xd98c8c, 0xf0c36b, 0xe7b7c0, 0xa9b9d6, 0xfaf1e6]
        for corner in 0..<4 { let cx = corner % 2 == 0 ? 0 : w, cy = corner < 2 ? 0 : h, sx = corner % 2 == 0 ? 1.0 : -1, sy = corner < 2 ? 1.0 : -1
            for _ in 0..<15 { let r = d(8, 118), a = d(0, 1.57); p.leaf(cx + sx * cos(a) * r, cy + sy * sin(a) * r, d(18, 38), d(0, 6.28), .hex(d.next() > 0.5 ? 0x8ba377 : 0xa9bd8d), width: 0.24, vein: RGBA(0x5f7a50, 0.5), alpha: 0.9) }
            for k in 0..<8 { let r = d(6, 98), a = d(0.05, 1.5); flower(cx + sx * cos(a) * r, cy + sy * sin(a) * r, d(10, 20), cs[k % 5], &d) }
        }
        for _ in 0..<34 { flower(d(0, w), h * d(0.77, 0.97), d(4, 9), cs[Int(d(0, 4.99))], &d) }
    } live: { p, t in
        let w = p.w, h = p.h
        p.glow(w * 0.72, h * 0.17, w * 0.75, RGBA(0xffdf9a, 0.4), alpha: 0.55 + 0.45 * wave(t, 10))
        for k in 0..<3 { let u = wrap(t * 0.07 + Double(k) / 3, 1); p.circle(w * 0.63 + 66 + 12 * sin(u * 5), h * 0.6 - 94 - 64 * u, 4 + 9 * u, .hex(0xffffff), alpha: 0.5 * (1 - u)) }
        p.drift(17, seed: 66, t: t, speed: 11...26, up: false, sway: 40) { p, x, y, _, d in p.leaf(x, y, d(7, 13), t * d(-0.7, 0.7) + d(0, 6), .hex([0xe7a9b2, 0xf4cfd0, 0xfbe7e2][Int(d(0, 2.99))]), width: 0.22 + 0.26 * abs(cos(t * d(0.5, 1.2))), alpha: 0.9) }
    }

    static let surrealism = Scene { p in
        let w = p.w, h = p.h, hz = h * 0.56
        p.sky([Stop(0, RGBA(0x0f6d78)), Stop(0.35, RGBA(0x54b0a4)), Stop(0.56, RGBA(0xf6d58a)), Stop(0.561, RGBA(0xe08a3c)), Stop(1, RGBA(0x9c3a24))])
        // A torn hole in the sky shows another one behind it.
        p.blob([Point(w * 0.1, h * 0.14), Point(w * 0.3, h * 0.09), Point(w * 0.47, h * 0.16), Point(w * 0.42, h * 0.27), Point(w * 0.22, h * 0.3), Point(w * 0.08, h * 0.23)], .linear([Stop(0, RGBA(0xffd9c2)), Stop(1, RGBA(0xffb3c0))], from: Point(0, h * 0.09), to: Point(0, h * 0.3)))
        var d = Dice(4); for _ in 0..<18 { p.circle(w * d(0.15, 0.4), h * d(0.13, 0.26), d(0.8, 2.2), .hex(0xb0164a), alpha: 0.55) }
        func shadow(_ x: Double, _ y: Double, _ l: Double, _ ww: Double) { p.poly([Point(x - ww, y), Point(x + ww, y), Point(x + ww - l, y + l * 0.34), Point(x - ww - l, y + l * 0.34)], .linear([Stop(0, RGBA(0x3a0f1c, 0.6)), Stop(1, RGBA(0x3a0f1c, 0))], from: Point(x, y), to: Point(x - l, y + l * 0.34))) }
        // Column that turns into a staircase, a sphere, an arch and an apple-green cube.
        shadow(w * 0.86, h * 0.72, 210, 16)
        for i in 0..<7 { let y = h * 0.72 - Double(i) * 27, s = 32.0 + Double(i) * 5, x = w * 0.86 - s / 2 + 9 * sin(Double(i) * 0.9); p.poly([Point(x, y - 20), Point(x + s, y - 20), Point(x + s + 8, y - 27), Point(x + 8, y - 27)], .hex(0xfff0d2)); p.box(x, y - 20, s, 20, .linear([Stop(0, RGBA(0xf5d9ad)), Stop(1, RGBA(0xb0654a))], from: Point(x, 0), to: Point(x + s, 0))); p.poly([Point(x + s, y - 20), Point(x + s + 8, y - 27), Point(x + s + 8, y - 7), Point(x + s, y)], .hex(0x7c3a35)) }
        shadow(w * 0.27, h * 0.83, 190, 44)
        p.add([.move(Point(w * 0.13, h * 0.83)), .line(Point(w * 0.13, h * 0.69)), .curve(Point(w * 0.13, h * 0.6), Point(w * 0.41, h * 0.6), Point(w * 0.41, h * 0.69)), .line(Point(w * 0.41, h * 0.83)), .line(Point(w * 0.345, h * 0.83)), .line(Point(w * 0.345, h * 0.7)), .curve(Point(w * 0.345, h * 0.645), Point(w * 0.195, h * 0.645), Point(w * 0.195, h * 0.7)), .line(Point(w * 0.195, h * 0.83)), .close], .linear([Stop(0, RGBA(0xf06a8a)), Stop(1, RGBA(0x7a1f4f))], from: Point(w * 0.13, 0), to: Point(w * 0.41, 0)))
        // A clock that gave up, over the edge of a table that is not there.
        let cx = w * 0.56, cy = h * 0.735
        p.add([.move(Point(cx - 50, cy)), .curve(Point(cx - 50, cy - 26), Point(cx + 42, cy - 30), Point(cx + 50, cy - 2)), .curve(Point(cx + 56, cy + 30), Point(cx + 46, cy + 82), Point(cx + 30, cy + 82)), .curve(Point(cx + 14, cy + 82), Point(cx + 26, cy + 26), Point(cx - 2, cy + 20)), .curve(Point(cx - 26, cy + 16), Point(cx - 50, cy + 18), Point(cx - 50, cy)), .close], .linear([Stop(0, RGBA(0xfff6dc)), Stop(1, RGBA(0x9ad0cf))], from: Point(cx - 50, cy - 20), to: Point(cx + 40, cy + 80)))
        p.add([.move(Point(cx - 50, cy)), .curve(Point(cx - 50, cy - 26), Point(cx + 42, cy - 30), Point(cx + 50, cy - 2)), .curve(Point(cx + 56, cy + 30), Point(cx + 46, cy + 82), Point(cx + 30, cy + 82))], .hex(0xc8902c), stroke: 3.5)
        p.line([Point(cx, cy - 2), Point(cx - 24, cy - 8)], RGBA(0x26202c), 2.5); p.curve([Point(cx, cy - 2), Point(cx + 28, cy + 4), Point(cx + 37, cy + 44)], RGBA(0x26202c), 2)
        p.glow(w * 0.5, hz, w * 0.7, RGBA(0xfff0b8, 0.4))
    } live: { p, t in
        let w = p.w, h = p.h
        let x = w * 0.72 + 12 * wave(t, 17), y = h * 0.27 + 15 * wave(t, 12, 0.2), r = 42.0
        p.circle(x, y, r, .radial([Stop(0, RGBA(0xfff2cf)), Stop(0.35, RGBA(0xff8f4f)), Stop(1, RGBA(0x8c1f3f))], center: Point(x - 15, y - 17), radius: 62))
        // The sphere opens an eye now and then.
        let open = max(0, min(1, 1.6 * wave(t, 11) + 0.5)); if open > 0.02 { p.add([.move(Point(x - 26, y)), .quad(Point(x, y - 36 * open), Point(x + 26, y)), .quad(Point(x, y + 30 * open), Point(x - 26, y)), .close], .hex(0xfffdf2)); let q = 6 * wave(t, 7); p.circle(x + q, y - open, min(10, 14 * open), .hex(0x0f6d78)); p.circle(x + q, y - open, min(4.6, 7 * open), .hex(0x101018)) }
        for i in 0..<4 {
            let k = Double(i), a = t * (0.08 + 0.03 * k) * (i % 2 == 0 ? 1 : -1), cx = w * [0.16, 0.9, 0.5, 0.33][i] + 14 * wave(t, 21, k * 0.2), cy = h * [0.42, 0.1, 0.44, 0.06][i] + 10 * wave(t, 15, k * 0.3), s = [26.0, 20, 15, 18][i], c = RGBA([0xf4c430, 0xe63e6d, 0x2f4bd8, 0xfff2df][i])
            switch i {
            case 0: p.poly((0..<3).map { Point(cx + cos(a + Double($0) * 2.094) * s, cy + sin(a + Double($0) * 2.094) * s) }, .solid(c))
            case 1: p.add(Pen.smooth(Pen.starPoints(cx, cy, s, 5, 0.5, a), closed: true), .solid(c))
            case 2: p.poly((0..<4).map { Point(cx + cos(a + Double($0) * 1.571) * s * (1 + 0.3 * wave(t, 9)), cy + sin(a + Double($0) * 1.571) * s) }, .solid(c))
            default: p.circle(cx, cy, s, .solid(c), stroke: 7)
            }
        }
    }

    static let rococo = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0xfbeee6)), Stop(0.5, RGBA(0xf8e0dc)), Stop(1, RGBA(0xf3e3cf))])
        // Damask wall covering.
        let g = RGBA(0xd9a7a0)
        func motif(_ x: Double, _ y: Double, _ s: Double) {
            for k in 0..<7 { let a = -.pi / 2 + (Double(k) - 3) * 0.42; p.leaf(x + cos(a) * s * 0.12, y + sin(a) * s * 0.12, s * (1.15 - 0.1 * abs(Double(k) - 3)), a, .solid(g), width: 0.15, alpha: 0.34) }
            for m in [1.0, -1] {
                p.add([.move(Point(x, y + s * 0.15)), .curve(Point(x + m * s * 0.2, y + s * 0.75), Point(x + m * s, y + s * 0.8), Point(x + m * s * 0.95, y + s * 0.35)), .curve(Point(x + m * s * 0.9, y + s * 0.1), Point(x + m * s * 0.55, y + s * 0.15), Point(x + m * s * 0.62, y + s * 0.42))], .solid(g), stroke: 1.6, alpha: 0.42)
                p.leaf(x + m * s * 0.3, y + s * 0.62, s * 0.6, .pi / 2 - m * 0.5, .solid(g), width: 0.2, alpha: 0.3)
            }
            p.add(Figure.flower(5).path(x: x - s * 0.2, y: y - s * 0.02, w: s * 0.4, h: s * 0.4), .solid(g), alpha: 0.45)
        }
        var r = 0; var y = 30.0; while y < h + 60 { var x = r % 2 == 0 ? w / 8 : 0; while x < w + 40 { motif(x, y, 23); x += w / 4 }; y += 62; r += 1 }
        p.glow(w * 0.5, h * 0.32, w * 0.85, RGBA(0xfffaf2, 0.9))
        // Gilded frame with acanthus corners.
        let gold = Paint.linear([Stop(0, RGBA(0xfff0b8)), Stop(0.25, RGBA(0xc99a3f)), Stop(0.5, RGBA(0xfbe6a2)), Stop(0.75, RGBA(0xa8752a)), Stop(1, RGBA(0xf2d489))], from: Point(0, 0), to: Point(w, h))
        p.box(9, 52, w - 18, h - 64, .hex(0x9a6b2a, 0.3), r: 20, stroke: 5, blur: 4); p.box(8, 50, w - 16, h - 62, gold, r: 20, stroke: 4); p.box(15, 57, w - 30, h - 76, gold, r: 15, stroke: 1.2)
        for c in 0..<4 {
            let cx = c % 2 == 0 ? 12.0 : w - 12, cy = c < 2 ? 54.0 : h - 16, sx = c % 2 == 0 ? 1.0 : -1, sy = c < 2 ? 1.0 : -1
            func q(_ a: Double, _ b: Double) -> Point { Point(cx + sx * a, cy + sy * b) }
            for f in [false, true] { func z(_ a: Double, _ b: Double) -> Point { f ? q(b, a) : q(a, b) }
                p.add([.move(z(0, 0)), .curve(z(34, -10), z(70, 4), z(74, 24)), .curve(z(76, 40), z(54, 42), z(52, 28)), .curve(z(52, 18), z(62, 18), z(62, 26))], gold, stroke: 4.4)
                p.add([.move(z(10, 6)), .curve(z(36, 4), z(50, 14), z(46, 34)), .curve(z(38, 24), z(26, 20), z(10, 6)), .close], gold); p.add([.move(z(64, 2)), .curve(z(88, -6), z(104, 2), z(118, 0)), .curve(z(104, 10), z(84, 12), z(64, 2)), .close], gold)
            }
            p.circle(q(13, 13).x, q(13, 13).y, 9, gold); p.circle(q(13, 13).x - 2, q(13, 13).y - 2, 4, .hex(0xfff8dc, 0.9))
        }
        for s in [1.0, -1] { let y = s > 0 ? 50.0 : h - 12; for m in [1.0, -1] { p.add([.move(Point(w / 2, y)), .curve(Point(w / 2 + m * 20, y + s * 26), Point(w / 2 + m * 52, y + s * 20), Point(w / 2 + m * 56, y)), .curve(Point(w / 2 + m * 40, y + s * 10), Point(w / 2 + m * 24, y + s * 8), Point(w / 2, y)), .close], gold) }; p.add(Figure.flower(6).path(x: w / 2 - 13, y: y - 13, w: 26, h: 26), .hex(0xe9a6a8)); p.circle(w / 2, y, 4.5, gold) }
    } live: { p, t in
        let w = p.w, h = p.h, x = wrap(t * 48, w * 3) - w * 0.8
        for e in [(8.0, 50.0, w - 16, h - 62, 20.0)] { p.box(e.0, e.1, e.2, e.3, .linear([Stop(0, RGBA(0xffffff, 0)), Stop(0.5, RGBA(0xfffdf0)), Stop(1, RGBA(0xffffff, 0))], from: Point(x, 0), to: Point(x + 130, 60)), r: e.4, stroke: 4.5) }
        p.drift(15, seed: 909, t: t, speed: 5...14, up: false, sway: 24) { p, x, y, life, d in let a = sin(life * .pi) * (0.5 + 0.5 * wave(t, d(1.5, 3), d.next())); p.star(x, y, d(3, 7), RGBA(0xd8a94a), inner: 0.2, alpha: a) }
        for i in 0..<4 { let cx = i % 2 == 0 ? 25.0 : w - 25, cy = i < 2 ? 67.0 : h - 29, s = pow(max(0, wave(t, 5, Double(i) * 0.25)), 5); p.star(cx, cy, 20 * s, .white, inner: 0.08, alpha: s) }
    }

    static let liminal = Scene { p in
        let w = p.w, h = p.h
        p.wash(.hex(0xc9c08a))
        let v = Point(w * 0.57, h * 0.47)
        // Each ring of the corridor is a rectangle scaled toward the vanishing point.
        func at(_ k: Double, _ sx: Double, _ sy: Double) -> Point { Point(v.x + (sx < 0 ? -v.x - 30 : w + 30 - v.x) * k, v.y + (sy < 0 ? -v.y * 0.86 : (h - v.y) * 1.0) * k) }
        let near = 1.05, far = 0.115
        p.poly([at(near, -1, -1), at(near, 1, -1), at(far, 1, -1), at(far, -1, -1)], .linear([Stop(0, RGBA(0xd9d2a6)), Stop(1, RGBA(0x9c9468))], from: Point(0, 0), to: Point(0, v.y)))
        p.poly([at(near, -1, 1), at(near, 1, 1), at(far, 1, 1), at(far, -1, 1)], .linear([Stop(0, RGBA(0x6e6640)), Stop(1, RGBA(0xa39659))], from: Point(0, v.y), to: Point(0, h)))
        p.poly([at(near, -1, -1), at(far, -1, -1), at(far, -1, 1), at(near, -1, 1)], .linear([Stop(0, RGBA(0xd8cb84)), Stop(1, RGBA(0x93864c))], from: Point(0, 0), to: Point(v.x, 0)))
        p.poly([at(near, 1, -1), at(far, 1, -1), at(far, 1, 1), at(near, 1, 1)], .linear([Stop(0, RGBA(0x8a7e48)), Stop(1, RGBA(0xcbbd76))], from: Point(v.x, 0), to: Point(w, 0)))
        for i in 0..<26 { let y = -1.0 + Double(i) * 0.08; func q(_ k: Double, _ s: Double) -> Point { let a = at(k, s, -1), b = at(k, s, 1), u = (y + 1) / 2; return Point(a.x, a.y + (b.y - a.y) * u) }; if i % 2 == 0 { p.line([q(near, -1), q(far, -1)], RGBA(0x7d713a), 0.7, alpha: 0.28); p.line([q(near, 1), q(far, 1)], RGBA(0x6d6232), 0.7, alpha: 0.28) } }
        var ks: [Double] = []; var z = 1.0; while 1 / z > far { ks.append(1 / z); z += 0.62 }
        for (i, k) in ks.enumerated() {
            p.line([at(k, -1, -1), at(k, 1, -1)], RGBA(0x857c50), 1, alpha: 0.6)
            p.line([at(k, -1, 1), at(k, 1, 1)], RGBA(0x5f5732), 0.8, alpha: 0.25)
            // Openings: some lead on, some are simply dark.
            if i % 3 == 1, i + 1 < ks.count { let k2 = ks[i + 1], s = i % 2 == 0 ? 1.0 : -1; func q(_ k: Double, _ u: Double) -> Point { let a = at(k, s, -1), b = at(k, s, 1); return Point(a.x, a.y + (b.y - a.y) * u) }; p.poly([q(k, 0.2), q(k2, 0.2), q(k2, 1), q(k, 1)], .linear([Stop(0, RGBA(0x2e2a18)), Stop(1, RGBA(0x5b522d))], from: q(k, 0.5), to: q(k2, 0.5))); p.line([q(k, 1), q(k, 0.2), q(k2, 0.2)], RGBA(0xe8deab), 1.6 * k + 0.6, alpha: 0.8) }
        }
        for i in -5...5 { let a = at(near, -1, -1), b = at(near, 1, -1), c = at(far, -1, -1), e = at(far, 1, -1), u = (Double(i) + 5) / 10; p.line([Point(a.x + (b.x - a.x) * u, a.y), Point(c.x + (e.x - c.x) * u, c.y)], RGBA(0x857c50), 0.8, alpha: 0.5) }
        for s in [-1.0, 1] { p.line([at(near, s, 1), at(far, s, 1)], RGBA(0xf0e7bb), 5, alpha: 0.55) }
        // End wall, with a door nobody has opened.
        let a = at(far, -1, -1), b = at(far, 1, 1); p.box(a.x, a.y, b.x - a.x, b.y - a.y, .hex(0xb5a968)); let dw = (b.x - a.x) * 0.3, dh = (b.y - a.y) * 0.68; p.box((a.x + b.x) / 2 - dw / 2, b.y - dh, dw, dh, .hex(0x3b3520)); p.circle((a.x + b.x) / 2 + dw * 0.3, b.y - dh * 0.45, 0.9, .hex(0xe8deab))
        for (i, q) in Scene.panels(w, h).enumerated() { p.poly(q, .hex(i == 2 ? 0xa9a178 : 0xfffde6)); if i != 2 { let cx = (q[0].x + q[2].x) / 2, cy = (q[0].y + q[2].y) / 2; p.glow(cx, cy, abs(q[1].x - q[0].x) * 1.2, RGBA(0xfffbd0, 0.45)) } }
        var d = Dice(71); for _ in 0..<240 { p.circle(d(0, w), h * d(0.62, 1), d(0.5, 1.3), .hex(d.next() > 0.5 ? 0x4f4828 : 0xc4b876), alpha: 0.3) }
        p.wash(.radial([Stop(0.4, RGBA(0x1d1a0c, 0)), Stop(1, RGBA(0x1d1a0c, 0.5))], center: v, radius: h * 0.7))
    } live: { p, t in
        let w = p.w, h = p.h, qs = Scene.panels(w, h)
        // One tube is failing. Most of the time it holds.
        var d = Dice(UInt64((t * 14).rounded(.down)) &+ 11)
        let bad = wrap(t, 9) > 7.2 && d.next() > 0.5
        if qs.count > 1 { if bad { p.poly(qs[1], .hex(0x6f6944, 0.85)); p.wash(.hex(0x14120a), alpha: 0.13) } else { p.poly(qs[1], .hex(0xffffff), alpha: 0.3 + 0.12 * d.next()) } }
        p.drift(12, seed: 33, t: t, speed: 1...4, up: false, sway: 16) { p, x, y, _, d in p.circle(x, y, d(0.6, 1.5), .hex(0xfffbe0), alpha: d(0.15, 0.5)) }
        let far = wrap(t, 41); if far > 33, far < 36 { p.box(w * 0.57 - 2, h * 0.478, 3.4, 11, .hex(0x17140a), r: 1.5, alpha: sin((far - 33) / 3 * .pi)) }
    }
    static func panels(_ w: Double, _ h: Double) -> [[Point]] {
        let v = Point(w * 0.57, h * 0.47)
        func c(_ k: Double, _ u: Double) -> Point { Point(v.x + (-v.x - 30 + (w + 60) * u) * k, v.y - v.y * 0.86 * k) }
        return [(0.98, 0.72), (0.56, 0.45), (0.37, 0.31), (0.27, 0.235), (0.21, 0.187)].map { [c($0.0, 0.36), c($0.0, 0.64), c($0.1, 0.64), c($0.1, 0.36)] }
    }
}
