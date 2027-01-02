import StarLibrary
import StarThemes
import SwiftUI

/// A cover in the world's frame. Songs without artwork get a design of their own, drawn from their name.
struct ArtworkView: View {
    enum Look { case row, card, hero }
    let name: String?, seed: String
    var glyph = Glyph.song
    var look = Look.card
    /// Position in a shelf, for worlds that hang their pictures by hand.
    var index = 0
    @Environment(\.world) private var w
    @Environment(AppModel.self) private var app
    @State private var image: UIImage?
    /// The name whose picture was looked for and is not there.
    @State private var without: String?

    private var border: Double { let b = w.frame.width; return look == .row ? min(b, 2.5) : look == .card ? min(b, 7) : b * 1.25 }
    private var figure: Figure {
        guard look == .row else { return w.frame.figure }
        // Small covers keep a simple outline so they stay recognisable.
        return switch w.frame.figure { case .rounded(let r): .rounded(min(r, 9)); case .chamfer: .chamfer(7); case .circle: .circle; case .oval: .oval; case .arch: .arch; case .rect: .rect; case .leaf: .leaf; case .hexagon: .hexagon; default: .rounded(10) }
    }

    var body: some View {
        let shape = FigureShape(figure), size: ArtworkStore.Size = look == .row ? .row : look == .card ? .card : .full
        // A cover that is in memory is there from the first frame, so a list does not draw a stand-in for every row it scrolls in.
        let shown = name.flatMap { app.artwork.cached($0, size) } ?? image
        GeometryReader { g in
            ZStack {
                if let s = w.frame.shadow, look != .row {
                    Shade(figure: figure, color: s.color, sigma: s.radius * (look == .hero ? 0.8 : 0.35), x: s.x * (look == .hero ? 1 : 0.5), y: s.y * (look == .hero ? 1 : 0.5))
                }
                if border > 0 { shape.fill(w.frame.border.style) }
                Group {
                    if let shown { Image(uiImage: shown).resizable().scaledToFill() } else if let name, without != name { w.palette.accent.mix(w.palette.second, 0.5).color } else { GeneratedCover(seed: seed, glyph: glyph, big: look != .row) }
                }
                .frame(width: max(0, g.size.width - border * 2), height: max(0, g.size.height - border * 2 - polaroid))
                .clipShape(shape)
                .offset(y: -polaroid / 2)
                overlay(shape, g.size)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .rotationEffect(.degrees(look == .row ? 0 : w.frame.tilt * (index % 2 == 0 ? 1 : -1) * (look == .hero ? 0.6 : 1)))
        .task(id: "\(name ?? "")\(size.rawValue)") {
            guard let name else { image = nil; return }
            if let c = app.artwork.cached(name, size) { image = c; return }
            if size == .full, let c = app.artwork.cached(name, .card) { image = c }
            let i = await app.artwork.image(name, size)
            if let i { image = i } else if image == nil, !Task.isCancelled { without = name }
        }
        .accessibilityHidden(true)
    }
    private var polaroid: Double { w.id == .cottagecore && look != .row ? border * 2 : 0 }

    @ViewBuilder private func overlay(_ shape: FigureShape, _ s: CGSize) -> some View {
        if look != .row {
            switch w.frame.gloss {
            case .top(let a): shape.fill(LinearGradient(stops: [.init(color: .white.opacity(a), location: 0), .init(color: .white.opacity(a * 0.2), location: 0.48), .init(color: .clear, location: 0.485)], startPoint: .top, endPoint: .bottom)).padding(border)
            case .diagonal(let a): shape.fill(LinearGradient(stops: [.init(color: .white.opacity(a), location: 0), .init(color: .white.opacity(a * 0.15), location: 0.42), .init(color: .clear, location: 0.425)], startPoint: .topLeading, endPoint: .bottomTrailing)).padding(border)
            default: EmptyView()
            }
            if ![.none, .sleeve, .cap, .window].contains(w.frame.ornament) { OrnamentView(kind: w.frame.ornament, hero: look == .hero) }
        }
    }
}

/// Decoration around a cover.
private struct OrnamentView: View {
    let kind: Ornament, hero: Bool
    @Environment(\.world) private var w
    var body: some View {
        Canvas { c, s in
            let m = min(s.width, s.height), mid = CGPoint(x: s.width / 2, y: s.height / 2), k = m / 300
            func ring(_ r: Double, _ col: Color, _ lw: Double) { c.stroke(Path(ellipseIn: CGRect(x: mid.x - r, y: mid.y - r, width: 2 * r, height: 2 * r)), with: .color(col), lineWidth: lw) }
            switch kind {
            case .none, .sleeve, .cap, .flowers, .leaves: break
            case .disc:
                let r = m * 0.1
                c.fill(Path(ellipseIn: CGRect(x: mid.x - r, y: mid.y - r, width: 2 * r, height: 2 * r)), with: .linearGradient(Gradient(colors: [.white, RGBA(0x8f99c4).color, .white]), startPoint: CGPoint(x: mid.x - r, y: mid.y - r), endPoint: CGPoint(x: mid.x + r, y: mid.y + r)))
                c.fill(Path(ellipseIn: CGRect(x: mid.x - r * 0.45, y: mid.y - r * 0.45, width: r * 0.9, height: r * 0.9)), with: .color(RGBA(0x4a5284).color))
            case .ring:
                var g = c; g.translateBy(x: mid.x, y: mid.y); g.rotate(by: .degrees(-18)); g.scaleBy(x: 1, y: 0.3)
                for (r, a) in [(0.56, 0.55), (0.61, 0.3), (0.5, 0.18)] { var p = Path(); p.addArc(center: .zero, radius: m * r, startAngle: .degrees(-12), endAngle: .degrees(192), clockwise: false); g.stroke(p, with: .color(w.palette.accent.alpha(a).color), lineWidth: 5 * k) }
            case .tape:
                if w.id == .analogDreams {
                    for x in [0.34, 0.66] { let r = m * 0.075, p = CGPoint(x: s.width * x, y: s.height * 0.5)
                        c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(RGBA(0xe9e2ee).color))
                        for i in 0..<6 { let a = Double(i) * .pi / 3; c.fill(Path(CGRect(x: p.x + cos(a) * r * 0.62 - 2 * k, y: p.y + sin(a) * r * 0.62 - 2 * k, width: 4 * k, height: 4 * k)), with: .color(.black)) }
                        ring(0, .clear, 0)
                    }
                    c.fill(Path(CGRect(x: 0, y: s.height - 30 * k, width: s.width, height: 20 * k)), with: .color(RGBA(0xf6efff, 0.94).color))
                    for (i, h) in [UInt32(0xff4e88), 0xff9a3c, 0x3fd0d8].enumerated() { c.fill(Path(CGRect(x: 0, y: s.height - (28 - Double(i) * 6) * k, width: s.width, height: 4 * k)), with: .color(RGBA(h).color)) }
                } else {
                    var g = c; g.translateBy(x: s.width * 0.5, y: 2 * k); g.rotate(by: .degrees(-4))
                    g.fill(Path(CGRect(x: -38 * k, y: -11 * k, width: 76 * k, height: 23 * k)), with: .color(RGBA(0xe7c79a, 0.82).color))
                }
            case .corners:
                for (x, y) in [(0.0, 0.0), (1, 0), (0, 1), (1, 1)] {
                    var g = c; g.translateBy(x: s.width * x, y: s.height * y); g.scaleBy(x: x == 0 ? k : -k, y: y == 0 ? k : -k)
                    g.fill(Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 42, y: 0)); p.addLine(to: CGPoint(x: 0, y: 42)); p.closeSubpath() }, with: .color(RGBA(0xd9933f).color))
                    g.stroke(Path { p in p.move(to: CGPoint(x: 34, y: 0)); p.addLine(to: CGPoint(x: 0, y: 34)) }, with: .color(RGBA(0xffdb9c).color), lineWidth: 2)
                }
            case .gilt:
                for (x, y) in [(0.5, 0.0), (0.5, 1), (0, 0.5), (1, 0.5)] {
                    var g = c; g.translateBy(x: s.width * x, y: s.height * y); g.rotate(by: .radians(x == 0.5 ? (y == 0 ? 0 : .pi) : x == 0 ? -.pi / 2 : .pi / 2)); g.scaleBy(x: k, y: k)
                    let gold = GraphicsContext.Shading.linearGradient(Gradient(colors: [RGBA(0xfff0b8).color, RGBA(0xa8752a).color]), startPoint: CGPoint(x: 0, y: -14), endPoint: CGPoint(x: 0, y: 18))
                    for d in [-1.0, 1] { g.fill(Path { p in p.move(to: .zero); p.addCurve(to: CGPoint(x: 46 * d, y: 2), control1: CGPoint(x: 14 * d, y: -20), control2: CGPoint(x: 34 * d, y: -12)); p.addCurve(to: .zero, control1: CGPoint(x: 30 * d, y: 8), control2: CGPoint(x: 14 * d, y: 14)) }, with: gold) }
                    g.fill(Path(ellipseIn: CGRect(x: -9, y: -11, width: 18, height: 18)), with: .color(RGBA(0xd98c97).color)); g.fill(Path(ellipseIn: CGRect(x: -4, y: -6, width: 8, height: 8)), with: .color(RGBA(0xfbe6a2).color))
                }
            case .window: break
            case .stars:
                for (i, a) in stride(from: 0.0, to: 360, by: hero ? 30 : 45).enumerated() {
                    let r = m * 0.53, p = CGPoint(x: mid.x + cos(a * .pi / 180) * r, y: mid.y + sin(a * .pi / 180) * r), q = (i % 2 == 0 ? 7.0 : 4) * k
                    c.fill(Path(Pen.poly(Pen.starPoints(p.x, p.y, q, 4, 0.25, 0), closed: true)), with: .color(w.dark ? RGBA(0xffe3f7).color : RGBA(0xd29a2c).color))
                }
            case .holes:
                let r = m * 0.5 - w.frame.width * 0.62
                for i in 0..<12 { let a = Double(i) * .pi / 6, p = w.frame.figure == .circle ? CGPoint(x: mid.x + cos(a) * r, y: mid.y + sin(a) * r) : CGPoint(x: i % 2 == 0 ? 6 * k : s.width - 6 * k, y: s.height * (0.08 + 0.84 * Double(i / 2) / 5)); let q = 2.4 * max(k, 0.5)
                    c.fill(Path(ellipseIn: CGRect(x: p.x - q, y: p.y - q, width: 2 * q, height: 2 * q)), with: .linearGradient(Gradient(colors: [.white.opacity(0.7), .black.opacity(0.5)]), startPoint: CGPoint(x: p.x, y: p.y - q), endPoint: CGPoint(x: p.x, y: p.y + q))) }
            }
            if kind == .flowers { for (x, y, h) in [(0.06, 0.08, UInt32(0xff9dbf)), (0.95, 0.94, 0xb7a6f5)] { let r = 20 * k; var g = c; g.translateBy(x: s.width * x - r, y: s.height * y - r)
                g.fill(Path(Figure.flower(5).path(w: 2 * r, h: 2 * r)), with: .color(RGBA(h).color)); g.fill(Path(ellipseIn: CGRect(x: r * 0.65, y: r * 0.65, width: r * 0.7, height: r * 0.7)), with: .color(RGBA(0xfff3b0).color)) } }
            if kind == .leaves { var pen = Pen(s.width, s.height)
                for (x, y, a) in [(0.03, 0.1, 0.5), (0.1, 0.02, 1.1), (0.97, 0.92, 3.7), (0.9, 0.98, 4.2)] { pen.leaf(s.width * x, s.height * y, 46 * k, a, .linear([Stop(0, RGBA(0x93c463)), Stop(1, RGBA(0x3b7f33))], from: Pt(s.width * x, s.height * y), to: Pt(s.width * x + 30 * k, s.height * y + 30 * k)), vein: RGBA(0xe6f5a0, 0.7)) }
                c.play(pen.ops) }
        }.allowsHitTesting(false)
    }
}

/// Artwork for songs that have none: every title makes its own picture, in the world's colours.
struct GeneratedCover: View {
    let seed: String, glyph: Glyph, big: Bool
    @Environment(\.world) private var w
    @Environment(\.displayScale) private var scale
    @Environment(\.dynamicTypeSize) private var type
    private struct Key: Hashable { var seed: String, glyph: Glyph, big: Bool, world: WorldID, width, height, scale: Double, type: DynamicTypeSize }

    var body: some View {
        if Lab.off.contains("painted") { CoverDrawing(seed: seed, glyph: glyph, big: big) } else {
        GeometryReader { g in
            let s = CGSize(width: g.size.width.rounded(.up), height: g.size.height.rounded(.up))
            if s.width > 0, s.height > 0, let i = Pictures.picture(Key(seed: seed, glyph: glyph, big: big, world: w.id, width: s.width, height: s.height, scale: scale, type: type), scale, opaque: true, {
                CoverDrawing(seed: seed, glyph: glyph, big: big).frame(width: s.width, height: s.height).environment(\.world, w).environment(\.dynamicTypeSize, type)
            }) { Image(uiImage: i).resizable() }
        }
        }
    }
}

/// The drawing behind a generated cover.
struct CoverDrawing: View {
    let seed: String, glyph: Glyph, big: Bool
    @Environment(\.world) private var w
    var body: some View {
        let h = seed.utf8.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1) }, p = w.palette
        let mac = w.id == .macintosh
        GeometryReader { size in
            Canvas { c, s in
                paint(c, s, h, p)
                // The symbol and its shadow belong to the same picture, so nothing is blurred again while covers scroll past.
                var g = c; if !mac { g.addFilter(.shadow(color: .black.opacity(0.35), radius: 4, y: 2)) }
                if let i = g.resolveSymbol(id: 0) { g.draw(i, at: CGPoint(x: s.width / 2, y: s.height / 2)) }
            } symbols: {
                Icon(glyph, size: size.size.width * (big ? 0.24 : 0.36)).foregroundStyle(mac ? .black : .white).padding(mac ? 6 : 12).background(mac ? .white : .clear).tag(0)
            }
        }
    }
    private func paint(_ c: GraphicsContext, _ s: CGSize, _ h: UInt64, _ p: Palette) {
        var d = Dice(h)
        let base = p.accent.mix(p.second, d(0, 1)), other = p.second.mix(p.accent, d(0, 0.6)), deep = base.mix(.black, 0.35), lit = other.mix(.white, 0.55), r = CGRect(origin: .zero, size: s)
        if w.id == .macintosh {
            c.fill(Path(r), with: .color(.white)); let n = 16, u = s.width / Double(n)
            for y in 0..<n { for x in 0..<n where (Double(y) / Double(n)) > d.next() * 1.15 { c.fill(Path(CGRect(x: Double(x) * u, y: Double(y) * u, width: u + 0.2, height: u + 0.2)), with: .color(.black)) } }
            return
        }
        c.fill(Path(r), with: .linearGradient(Gradient(colors: [lit, base, deep].map(\.color)), startPoint: CGPoint(x: s.width * d(0, 0.4), y: 0), endPoint: CGPoint(x: s.width * d(0.6, 1), y: s.height)))
        switch Int(h >> 9) % 4 {
        case 0: for i in 0..<6 { let q = s.width * (1.1 - Double(i) * 0.17), x = s.width * 0.5, y = s.height * d(0.45, 0.75); c.fill(Path(ellipseIn: CGRect(x: x - q / 2, y: y - q / 2, width: q, height: q)), with: .color((i % 2 == 0 ? lit : base).alpha(0.3).color)) }
        case 1: for i in 0..<7 { var q = Path(); let y = s.height * (0.15 + Double(i) * 0.14), a = s.height * d(0.03, 0.13); q.move(to: CGPoint(x: 0, y: y)); q.addCurve(to: CGPoint(x: s.width, y: y), control1: CGPoint(x: s.width * 0.3, y: y - a * 3), control2: CGPoint(x: s.width * 0.7, y: y + a * 3)); c.stroke(q, with: .color(lit.alpha(0.55).color), lineWidth: s.width * d(0.006, 0.035)) }
        case 2: for _ in 0..<5 { let q = s.width * d(0.3, 0.8); var g = c; g.translateBy(x: s.width * d(0, 1), y: s.height * d(0, 1)); g.rotate(by: .radians(d(0, 3))); g.fill(Path(w.button.figure.path(x: -q / 2, y: -q / 2, w: q, h: q)), with: .color((d.next() < 0.5 ? lit : deep).alpha(0.32).color)) }
        default: for i in 0..<9 { let a = Double(i) * .pi * 2 / 9 + d(0, 0.2); var q = Path(); q.move(to: CGPoint(x: s.width / 2, y: s.height)); q.addLine(to: CGPoint(x: s.width / 2 + cos(a) * s.width * 1.5, y: s.height + sin(a) * s.height * 1.5)); q.addLine(to: CGPoint(x: s.width / 2 + cos(a + 0.34) * s.width * 1.5, y: s.height + sin(a + 0.34) * s.height * 1.5)); q.closeSubpath(); c.fill(q, with: .color(lit.alpha(0.4).color)) }
        }
    }
}
