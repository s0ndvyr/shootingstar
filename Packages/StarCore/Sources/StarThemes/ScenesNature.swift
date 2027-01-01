import Foundation

extension Scene {
    static let solarpunk = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0x6cc4c4)), Stop(0.3, RGBA(0xbfe5c0)), Stop(0.52, RGBA(0xffe7a6)), Stop(0.7, RGBA(0xffc97a)), Stop(1, RGBA(0xe2b25f))])
        p.glow(w * 0.68, h * 0.4, w * 0.8, RGBA(0xfff6cf, 0.95)); p.circle(w * 0.68, h * 0.4, 40, .hex(0xfffbe8))
        p.hill([Point(-20, h * 0.58), Point(w * 0.3, h * 0.53), Point(w * 0.7, h * 0.57), Point(w + 20, h * 0.52)], .hex(0x9fcf9a, 0.8))
        // Terraced towers: white shells, glass bands, planted balconies.
        func tower(_ x: Double, _ base: Double, _ tw: Double, _ th: Double, _ dome: Bool) {
            let y = base - th
            p.add([.move(Point(x, base)), .line(Point(x + tw * 0.08, y + tw * 0.4)), .curve(Point(x + tw * 0.12, y - tw * (dome ? 0.3 : 0.05)), Point(x + tw * 0.88, y - tw * (dome ? 0.3 : 0.05)), Point(x + tw * 0.92, y + tw * 0.4)), .line(Point(x + tw, base)), .close], .linear([Stop(0, RGBA(0xfffdf2)), Stop(0.55, RGBA(0xf1e9cf)), Stop(1, RGBA(0xc4bb94))], from: Point(x, 0), to: Point(x + tw, 0)))
            if dome { p.add([.move(Point(x + tw * 0.14, y + tw * 0.36)), .curve(Point(x + tw * 0.2, y - tw * 0.14), Point(x + tw * 0.8, y - tw * 0.14), Point(x + tw * 0.86, y + tw * 0.36)), .close], .linear([Stop(0, RGBA(0xd8fff4)), Stop(1, RGBA(0x69b8b3))], from: Point(x, y), to: Point(x + tw, y + tw * 0.4))) }
            var d = Dice(UInt64(x * 7 + 3)), f = y + tw * 0.56
            while f < base - 12 {
                p.box(x + tw * 0.1, f, tw * 0.8, 6, .hex(0x6fb6b4, 0.75), r: 3)
                for i in 0..<6 { p.circle(x + tw * (0.12 + 0.15 * Double(i)), f + 10 + d(-1, 2), d(3.5, 7), .hex(d.next() > 0.5 ? 0x5fa845 : 0x86c559)) }
                f += 27
            }
        }
        tower(w * 0.06, h * 0.66, 62, h * 0.24, true); tower(w * 0.27, h * 0.66, 44, h * 0.15, false); tower(w * 0.8, h * 0.66, 70, h * 0.19, true)
        p.hill([Point(-20, h * 0.65), Point(w * 0.35, h * 0.62), Point(w * 0.7, h * 0.655), Point(w + 20, h * 0.62)], .linear([Stop(0, RGBA(0x93cb5a)), Stop(1, RGBA(0x4f9340))], from: Point(0, h * 0.62), to: Point(0, h * 0.8)))
        for i in 0..<6 { let y = h * (0.685 + 0.022 * Double(i)); p.curve([Point(-10, y + 6), Point(w * 0.4, y - 3), Point(w + 10, y + 5)], RGBA(i % 2 == 0 ? 0xf3d672 : 0x3d7d33), 3.2, alpha: 0.5) }
        p.hill([Point(-20, h * 0.83), Point(w * 0.3, h * 0.8), Point(w * 0.65, h * 0.85), Point(w + 20, h * 0.79)], .linear([Stop(0, RGBA(0x3f8a3b)), Stop(1, RGBA(0x143f26))], from: Point(0, h * 0.8), to: Point(0, h)))
        var d = Dice(15)
        for i in 0..<26 { let x = Double(i) / 25 * (w + 40) - 20; for k in 0..<4 { p.leaf(x, h * 0.9 + d(0, 50), d(36, 84), -.pi / 2 + (Double(k) - 1.5) * 0.45 + d(-0.1, 0.1), .hex([0x2f7a35, 0x57a848, 0x1d5a30, 0x7cc35a][k]), width: 0.2, vein: RGBA(0xd8f5a0, 0.35)) } }
        for i in 0..<7 { let x = w * (0.08 + 0.14 * Double(i)), y = h * d(0.88, 0.95); p.add(Pen.smooth(Pen.starPoints(x, y, 11, 6, 0.55, d(0, 1)), closed: true), .hex([0xff9f5a, 0xffdc62, 0xffffff][i % 3])); p.circle(x, y, 3.4, .hex(0xb5651d)) }
    } live: { p, t in
        let w = p.w, h = p.h
        for (i, c) in [(0.55, 0.57, 82.0), (0.68, 0.585, 56), (0.47, 0.59, 46)].enumerated() {
            let x = w * c.0, b = h * c.1 + 10, y = b - c.2
            p.poly([Point(x - 1.6, b), Point(x - 0.8, y), Point(x + 0.8, y), Point(x + 1.6, b)], .hex(0xffffff, 0.95))
            for k in 0..<3 { p.leaf(x, y, c.2 * 0.48, t * (0.8 + 0.2 * Double(i)) + Double(k) * 2.094 + Double(i), .hex(0xffffff), width: 0.07) }; p.circle(x, y, 2.4, .hex(0xf1e9cf))
        }
        p.glow(w * 0.68, h * 0.4, w * 0.5, RGBA(0xfff3bd, 0.55), alpha: 0.6 + 0.4 * wave(t, 11), blend: .screen)
        for side in 0..<2 { for k in 0..<5 { let s = side == 0 ? 1.0 : -1, x = side == 0 ? -12 : w + 12, a = -0.3 - Double(k) * 0.24 + 0.05 * wave(t, 6, Double(k) * 0.15); p.leaf(x, h * 0.84 + Double(k) * 9, 128 - Double(k) * 9, side == 0 ? a : .pi - a, .linear([Stop(0, RGBA(0x1d5a30)), Stop(1, RGBA(0x7cc35a))], from: Point(x, h * 0.84), to: Point(x + s * 120, h * 0.76)), width: 0.17, vein: RGBA(0xe3f7ad, 0.5)) } }
        p.drift(12, seed: 61, t: t, speed: 4...12, up: true, sway: 22) { p, x, y, life, d in p.circle(x, y, d(1, 2.6), .hex(0xfff7c9), alpha: 0.9 * sin(life * .pi)) }
    }

    static let aquatica = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0xbff9ee)), Stop(0.16, RGBA(0x5ce3df)), Stop(0.5, RGBA(0x16a8c7)), Stop(1, RGBA(0x0a5e95))])
        p.glow(w * 0.3, -30, w * 1.05, RGBA(0xffffff, 0.75), blend: .screen)
        p.hill([Point(-20, h * 0.82), Point(w * 0.35, h * 0.78), Point(w * 0.7, h * 0.83), Point(w + 20, h * 0.77)], .hex(0x0d7fa8, 0.7))
        p.hill([Point(-20, h * 0.9), Point(w * 0.3, h * 0.875), Point(w * 0.7, h * 0.91), Point(w + 20, h * 0.88)], .linear([Stop(0, RGBA(0xffe9b8)), Stop(1, RGBA(0xd9a866))], from: Point(0, h * 0.87), to: Point(0, h)))
        var d = Dice(33)
        func coral(_ x: Double, _ y: Double, _ len: Double, _ a: Double, _ n: Int, _ c: RGBA, _ d: inout Dice) {
            let e = Point(x + cos(a) * len, y + sin(a) * len); p.line([Point(x, y), e], c, Double(n) * 2.3 + 2)
            p.circle(e.x, e.y, Double(n) * 1.2 + 1.6, .solid(c.mix(.white, 0.25)))
            guard n > 0 else { return }
            for s in [-1.0, 1] { coral(e.x, e.y, len * d(0.62, 0.84), a + s * d(0.28, 0.6), n - 1, c, &d) }
        }
        for c in [(0.1, 0.9, 40.0, 0xff6f91), (0.88, 0.9, 46, 0xff9f45), (0.3, 0.93, 26, 0xc86dd7), (0.68, 0.94, 28, 0xffd23f)] { coral(w * c.0, h * c.1, c.2, -.pi / 2, 3, RGBA(UInt32(c.3)), &d) }
        for c in [(0.5, 0.945, 30.0, 0xff8fb1), (0.2, 0.97, 36, 0x27c2a0), (0.8, 0.97, 32, 0x9a6bff)] {
            p.add([.move(Point(w * c.0 - c.2, h * c.1)), .curve(Point(w * c.0 - c.2, h * c.1 - c.2 * 1.4), Point(w * c.0 + c.2, h * c.1 - c.2 * 1.4), Point(w * c.0 + c.2, h * c.1)), .close], .radial([Stop(0, RGBA(UInt32(c.3)).mix(.white, 0.4)), Stop(1, RGBA(UInt32(c.3)))], center: Point(w * c.0 - 8, h * c.1 - c.2), radius: c.2 * 1.5))
            for k in 0..<5 { p.curve([Point(w * c.0 - c.2 * 0.8 + Double(k) * c.2 * 0.4, h * c.1 - 3), Point(w * c.0 - c.2 * 0.5 + Double(k) * c.2 * 0.25, h * c.1 - c.2 * 0.6), Point(w * c.0 - c.2 * 0.2 + Double(k) * c.2 * 0.1, h * c.1 - c.2)], RGBA(0xffffff, 0.45), 1.6) }
        }
        p.add(Pen.smooth(Pen.starPoints(w * 0.42, h * 0.965, 17, 5, 0.45, 0.3), closed: true), .hex(0xff7b54))
    } live: { p, t in
        let w = p.w, h = p.h
        for i in 0..<5 { p.ray(w * (0.02 + 0.2 * Double(i)), -30, 1.25 + 0.1 * Double(i) + 0.05 * wave(t, 12, Double(i) * 0.3), 0.05, h * 0.85, RGBA(0xf2ffe9), alpha: 0.22 + 0.12 * wave(t, 6, Double(i) * 0.27)) }
        // Caustic net on the sand and across the upper water.
        for band in [(0.0, 0.2, 4), (0.86, 0.14, 4)] { for r in 0..<band.2 { for s in [1.0, -1] {
            let y = h * (band.0 + band.1 * (Double(r) + 0.5) / Double(band.2))
            p.curve((0...10).map { i in let u = Double(i) / 10; return Point(u * w, y + s * 9 * sin(u * 16 + t * 0.8 + Double(r) * 1.9) + 4 * sin(u * 29 - t * 1.1)) }, .white, 1.6, alpha: 0.26, blend: .screen)
        } } }
        for i in 0..<7 {
            var d = Dice(UInt64(i) * 19 + 2); let left = i % 2 == 0, v = d(10, 24), s = d(8, 17), y = h * d(0.14, 0.8) + 8 * wave(t, 5, d.next()), u = wrap(d(0, w) + t * v, w + 120) - 60, x = left ? u : w - u, f = left ? 1.0 : -1, c = RGBA([0xffb627, 0xff6b6b, 0xfff3b0, 0x7b5cff][i % 4]), flap = 0.25 * sin(t * 6 + Double(i))
            p.poly([Point(x - f * s * 0.8, y), Point(x - f * s * 1.55, y - s * (0.5 + flap)), Point(x - f * s * 1.35, y), Point(x - f * s * 1.55, y + s * (0.5 - flap))], .solid(c.mix(.black, 0.12)))
            p.add([.move(Point(x + f * s, y)), .curve(Point(x + f * s * 0.4, y - s * 0.85), Point(x - f * s * 0.5, y - s * 0.7), Point(x - f * s, y)), .curve(Point(x - f * s * 0.5, y + s * 0.7), Point(x + f * s * 0.4, y + s * 0.85), Point(x + f * s, y)), .close], .solid(c))
            p.add([.move(Point(x + f * s * 0.25, y - s * 0.6)), .quad(Point(x - f * s * 0.05, y), Point(x + f * s * 0.25, y + s * 0.6))], .hex(0xffffff, 0.9), stroke: s * 0.16)
            p.circle(x + f * s * 0.56, y - s * 0.12, s * 0.12, .solid(.white)); p.circle(x + f * s * 0.59, y - s * 0.12, s * 0.065, .hex(0x12263a))
        }
        p.drift(14, seed: 70, t: t, speed: 14...34, up: true, sway: 8) { p, x, y, life, d in p.bubble(x, y, d(2, 7), alpha: min(1, 4 * (1 - life)) * 0.85) }
    }

    static let autumn = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0xe58a3c)), Stop(0.3, RGBA(0xf7b65b)), Stop(0.52, RGBA(0xffe0a0)), Stop(1, RGBA(0xd98b3d))])
        p.glow(w * 0.3, h * 0.44, w * 0.9, RGBA(0xfff3c8, 0.95)); p.circle(w * 0.3, h * 0.44, 36, .hex(0xfffaea))
        p.hill([Point(-20, h * 0.56), Point(w * 0.3, h * 0.52), Point(w * 0.65, h * 0.57), Point(w + 20, h * 0.51)], .hex(0xe7a75e, 0.85))
        var d = Dice(12)
        let cs: [UInt32] = [0xc8501e, 0xe37b22, 0xf2a531, 0xa83c1b, 0xd9952a]
        func tree(_ x: Double, _ y: Double, _ s: Double, _ d: inout Dice) {
            let c = RGBA(cs[Int(d(0, 4.99))])
            p.poly([Point(x - s * 0.07, y), Point(x - s * 0.03, y - s * 0.7), Point(x + s * 0.03, y - s * 0.7), Point(x + s * 0.07, y)], .hex(0x4e2c17))
            for k in 0..<7 { let a = Double(k) * 0.9, r = s * d(0.22, 0.34), cx = x + cos(a) * s * 0.26, cy = y - s * 0.95 + sin(a) * s * 0.26; p.circle(cx, cy, r, .radial([Stop(0, c.mix(RGBA(0xffe08a), 0.55)), Stop(1, c)], center: Point(cx - r * 0.5, cy - r * 0.5), radius: r * 1.5)) }
        }
        for i in 0..<11 { tree(Double(i) / 10 * w + d(-12, 12), h * 0.585 + d(-4, 8), d(34, 54), &d) }
        p.hill([Point(-20, h * 0.63), Point(w * 0.35, h * 0.585), Point(w * 0.75, h * 0.64), Point(w + 20, h * 0.6)], .linear([Stop(0, RGBA(0xdb8a35)), Stop(1, RGBA(0x9a4a1e))], from: Point(0, h * 0.58), to: Point(0, h * 0.8)))
        // A path winding home.
        p.add([.move(Point(w * 0.62, h * 0.632)), .curve(Point(w * 0.3, h * 0.7), Point(w * 0.95, h * 0.76), Point(w * 0.36, h)), .line(Point(w * 0.84, h)), .curve(Point(w * 1.1, h * 0.77), Point(w * 0.42, h * 0.7), Point(w * 0.645, h * 0.632)), .close], .linear([Stop(0, RGBA(0xffe2ab)), Stop(1, RGBA(0xc98a4c))], from: Point(0, h * 0.63), to: Point(0, h)))
        tree(w * 0.1, h * 0.74, 120, &d); tree(w * 0.94, h * 0.71, 96, &d)
        for _ in 0..<110 { let y = h * (0.7 + 0.3 * pow(d.next(), 0.7)); p.leaf(d(0, w), y, d(5, 15) * (y / h), d(0, 6.28), .hex(cs[Int(d(0, 4.99))]), width: 0.42, alpha: 0.85) }
        p.wash(.linear([Stop(0, RGBA(0x4a1d0a, 0)), Stop(1, RGBA(0x4a1d0a, 0.45))], from: Point(0, h * 0.7), to: Point(0, h)))
    } live: { p, t in
        let w = p.w, h = p.h
        for i in 0..<4 { p.ray(w * 0.3, h * 0.44, -0.5 + Double(i) * 0.62 + 0.06 * wave(t, 23, Double(i) * 0.25), 0.07, h * 0.7, RGBA(0xfff0c0), alpha: 0.2 + 0.1 * wave(t, 9, Double(i) * 0.3)) }
        let cs: [UInt32] = [0xd1571f, 0xf09a2c, 0xffc64d, 0xa8401b]
        p.drift(20, seed: 88, t: t, speed: 16...38, up: false, sway: 46) { p, x, y, _, d in
            let s = d(9, 19), flip = abs(cos(t * d(0.6, 1.6) + d(0, 6))), a = t * d(-0.9, 0.9) + d(0, 6), c = RGBA(cs[Int(d(0, 3.99))])
            p.leaf(x, y, s, a, .solid(c.mix(RGBA(0xffe7ab), 0.3 * flip)), width: 0.12 + 0.34 * flip, vein: RGBA(0x5a2a10, 0.5))
        }
    }

    static let frostbite = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0x5d93c8)), Stop(0.35, RGBA(0xa5cdea)), Stop(0.6, RGBA(0xe3f2fb)), Stop(1, RGBA(0xf7fcff))])
        p.glow(w * 0.24, h * 0.2, w * 0.6, RGBA(0xffffff, 0.8)); p.circle(w * 0.24, h * 0.2, 24, .hex(0xffffff))
        var d = Dice(41)
        func peak(_ x: Double, _ y: Double, _ s: Double, _ base: Double, _ dark: UInt32) {
            p.poly([Point(x, y), Point(x + s * 0.62, base), Point(x - s * 0.62, base)], .linear([Stop(0, RGBA(0xf4fbff)), Stop(1, RGBA(0xa9cbe4))], from: Point(x, y), to: Point(x, base)))
            p.poly([Point(x, y), Point(x + s * 0.14, y + (base - y) * 0.3), Point(x + s * 0.04, y + (base - y) * 0.5), Point(x + s * 0.2, base), Point(x + s * 0.62, base)], .linear([Stop(0, RGBA(dark)), Stop(1, RGBA(0x9dc3e0))], from: Point(x, y), to: Point(x, base)), alpha: 0.85)
            for k in 0..<4 { let v = 0.28 + 0.15 * Double(k); p.line([Point(x - s * 0.62 * v * 0.7, y + (base - y) * v), Point(x - s * 0.1 * v, y + (base - y) * (v + 0.1))], RGBA(0x7fa9cb), 1, alpha: 0.5) }
        }
        peak(w * 0.84, h * 0.32, 300, h * 0.67, 0x6f9dc4); peak(w * 0.16, h * 0.4, 250, h * 0.67, 0x7ba7cb); peak(w * 0.5, h * 0.27, 340, h * 0.68, 0x5f90ba)
        p.hill([Point(-20, h * 0.66), Point(w * 0.3, h * 0.63), Point(w * 0.7, h * 0.67), Point(w + 20, h * 0.64)], .linear([Stop(0, RGBA(0xffffff)), Stop(1, RGBA(0xc8dff0))], from: Point(0, h * 0.63), to: Point(0, h * 0.85)))
        func pine(_ x: Double, _ y: Double, _ s: Double) {
            p.box(x - s * 0.04, y - s * 0.1, s * 0.08, s * 0.14, .hex(0x3a4a58))
            for k in 0..<4 { let yy = y - s * (0.08 + 0.22 * Double(k)), ww = s * (0.34 - 0.07 * Double(k)); p.poly([Point(x, yy - s * 0.34), Point(x + ww, yy), Point(x - ww, yy)], .hex(0x2d5a72)); p.add([.move(Point(x, yy - s * 0.34)), .line(Point(x + ww * 0.86, yy - s * 0.045)), .quad(Point(x + ww * 0.3, yy - s * 0.15), Point(x, yy - s * 0.08)), .quad(Point(x - ww * 0.3, yy - s * 0.15), Point(x - ww * 0.86, yy - s * 0.045)), .close], .hex(0xffffff, 0.93)) }
        }
        for i in 0..<9 { pine(Double(i) / 8 * w + d(-14, 14), h * 0.675 + d(-6, 12), d(36, 66)) }
        p.hill([Point(-20, h * 0.79), Point(w * 0.4, h * 0.74), Point(w * 0.8, h * 0.8), Point(w + 20, h * 0.76)], .linear([Stop(0, RGBA(0xffffff)), Stop(1, RGBA(0xb9d6eb))], from: Point(0, h * 0.74), to: Point(0, h)))
        pine(w * 0.07, h * 0.82, 130); pine(w * 0.96, h * 0.84, 112)
        // Crystals growing out of the corners.
        for c in [(0.0, 1.0, -0.9, 1.0), (1.0, 1.0, -2.2, 0.9), (1.0, 0.0, 2.3, 0.6)] { for k in 0..<7 {
            let a = c.2 + (Double(k) - 3) * 0.2, l = (d(70, 150) - abs(Double(k) - 3) * 10) * c.3, b = Point(w * c.0, h * c.1), e = Point(b.x + cos(a) * l, b.y + sin(a) * l), m = Point(b.x + cos(a) * l * 0.82, b.y + sin(a) * l * 0.82), nx = -sin(a) * 9, ny = cos(a) * 9
            p.poly([b, Point(m.x + nx, m.y + ny), e, m], .hex(0xffffff, 0.75)); p.poly([b, Point(m.x - nx, m.y - ny), e, m], .hex(0x8fc4ea, 0.75)); p.line([b, e], RGBA(0xffffff, 0.9), 0.8)
        } }
    } live: { p, t in
        let w = p.w, h = p.h
        p.drift(46, seed: 200, t: t, speed: 14...46, up: false, sway: 26) { p, x, y, _, d in let r = d(0.9, 3.6); p.circle(x, y, r, .hex(0xffffff), alpha: d(0.55, 1)); if r > 3.2 { for k in 0..<3 { let a = Double(k) * 1.047 + t * 0.3; p.line([Point(x - cos(a) * 7, y - sin(a) * 7), Point(x + cos(a) * 7, y + sin(a) * 7)], .white, 1, alpha: 0.9) } } }
        for i in 0..<8 { var d = Dice(UInt64(i) * 3 + 50); let x = i < 4 ? d(0, 90) : w - d(0, 90), y = h - d(10, 130), s = pow(max(0, wave(t, d(2.5, 5), d.next())), 4); p.star(x, y, 13 * s, .white, inner: 0.08, alpha: s) }
    }

    static let wildwood = Scene { p in
        let w = p.w, h = p.h
        p.sky([Stop(0, RGBA(0xe4f0a8)), Stop(0.25, RGBA(0xa3cc7a)), Stop(0.55, RGBA(0x4f8c55)), Stop(1, RGBA(0x0f2b1d))])
        p.glow(w * 0.55, h * 0.16, w * 0.9, RGBA(0xfdffd8, 0.9))
        var d = Dice(64)
        for (layer, c) in [(0, 0x86b378), (1, 0x4e7f54), (2, 0x27513a)] { for i in 0..<(9 - layer * 2) {
            let n = Double(8 - layer * 2), x = Double(i) / n * (w + 40) - 20 + d(-16, 16), tw = 7.0 + Double(layer) * 8 + d(0, 6), base = h * (0.66 + 0.07 * Double(layer)), col = RGBA(UInt32(c))
            p.poly([Point(x - tw * 0.9, base + 30), Point(x - tw * 0.5, h * 0.3), Point(x - tw * 0.36, -10), Point(x + tw * 0.36, -10), Point(x + tw * 0.5, h * 0.3), Point(x + tw * 0.9, base + 30)], .linear([Stop(0, col.mix(.white, 0.12)), Stop(1, col.mix(.black, 0.2))], from: Point(x - tw, 0), to: Point(x + tw, 0)))
        }
            p.hill((0...6).map { Point(w * Double($0) / 6, h * (0.67 + 0.07 * Double(layer)) + d(-10, 10)) }, .solid(RGBA(UInt32(c)).mix(RGBA(0x7fae3e), 0.3)))
        }
        // Two ancient trunks frame the clearing.
        for s in [0.0, 1] {
            let x = s * w, f = s == 0 ? 1.0 : -1
            p.add([.move(Point(x - f * 10, -10)), .line(Point(x + f * 44, -10)), .curve(Point(x + f * 30, h * 0.3), Point(x + f * 40, h * 0.6), Point(x + f * 92, h * 0.9)), .line(Point(x - f * 10, h * 0.92)), .close], .linear([Stop(0, RGBA(0x2a1c12)), Stop(0.7, RGBA(0x4e3823)), Stop(1, RGBA(0x6d5230))], from: Point(x, 0), to: Point(x + f * 70, 0)))
            for k in 0..<6 { let u = 8 + Double(k) * 6; p.curve([Point(x + f * u, 0), Point(x + f * (u - 3), h * 0.35), Point(x + f * (u + 3), h * 0.62), Point(x + f * (u + 16), h * 0.86)], RGBA(0x1a100a), 1.5, alpha: 0.45) }
            for _ in 0..<34 { p.circle(x + f * d(0, 62), h * d(0.5, 0.88), d(5, 14), .hex(d.next() > 0.5 ? 0x6e9a35 : 0x4b7a2c), alpha: 0.85) }
        }
        p.hill([Point(-20, h * 0.86), Point(w * 0.3, h * 0.84), Point(w * 0.7, h * 0.88), Point(w + 20, h * 0.85)], .linear([Stop(0, RGBA(0x5f8f34)), Stop(1, RGBA(0x10261a))], from: Point(0, h * 0.84), to: Point(0, h)))
        for i in 0..<7 { let x = w * Double(i) / 6, y = h * d(0.93, 1.0); for k in 0..<7 { let a = -.pi / 2 + (Double(k) - 3) * 0.3, l = d(54, 96); for m in 1..<8 { let v = Double(m) / 8, q = Point(x + cos(a) * l * v, y + sin(a) * l * v + 12 * v * v); for s in [-1.0, 1] { p.leaf(q.x, q.y, 15 * (1 - v * 0.7), a + s * 1.0, .hex(k % 2 == 0 ? 0x3c7a34 : 0x5c9c40), width: 0.3) } } } }
        for k in 0..<30 { p.leaf(Double(k) / 29 * w, d(-16, 22), d(28, 54), d(0.7, 2.4), .hex(k % 3 == 0 ? 0x9cc85a : k % 3 == 1 ? 0x4d8a3c : 0x2b5f34), width: 0.36, vein: RGBA(0xe6ffb0, 0.3)) }
    } live: { p, t in
        let w = p.w, h = p.h
        for i in 0..<6 { p.ray(w * (0.3 + 0.1 * Double(i)), -60, 1.95 - 0.05 * Double(i) + 0.02 * wave(t, 19, Double(i) * 0.2), 0.03, h * 1.05, RGBA(0xfbffc8), alpha: 0.28 + 0.16 * wave(t, 8, Double(i) * 0.29)) }
        for side in 0..<2 { for k in 0..<4 { let a = (side == 0 ? 0.55 : 2.6) + Double(k) * 0.2 * (side == 0 ? 1 : -1) + 0.07 * wave(t, 5, Double(k) * 0.2); p.leaf(side == 0 ? -6 : w + 6, h * 0.05 + Double(k) * 15, 112, a, .hex(k % 2 == 0 ? 0x3d7a38 : 0x6ea644), width: 0.26, vein: RGBA(0xe6ffb0, 0.5)) } }
        p.drift(18, seed: 512, t: t, speed: 3...10, up: true, sway: 30) { p, x, y, _, d in let a = 0.5 + 0.5 * wave(t, d(2, 4), d.next()); p.glow(x, y, d(7, 13), RGBA(0xf6ff8f, 0.85), alpha: a, blend: .screen); p.circle(x, y, 1.4, .hex(0xffffe0), alpha: a) }
    }
}
