import StarDSP
import StarThemes
import SwiftUI

/// Moves only with what is actually playing: every frame reads the samples the effect chain just produced.
struct VisualizerView: View {
    let kind: VisualizerKind
    let player: Player
    @Environment(\.world) private var w
    @Environment(\.calm) private var calm
    @Environment(\.scenePhase) private var phase
    @State private var feed = Feed()

    @MainActor final class Feed {
        let analyzer = SpectrumAnalyzer(bars: 48)
        private var last = 0.0
        private(set) var travel = 0.0, turn = 0.0
        private(set) var hits: [(at: Double, x: Double, strength: Double)] = []
        private var floor = 0.0
        func step(_ p: Player, _ t: Double) {
            guard t != last else { return }
            let dt = last == 0 ? 1.0 / 60 : min(t - last, 0.1); last = t
            analyzer.update(from: p.engine.effect.chain, sampleRate: p.engine.effect.chain.sampleRate, dt: dt)
            let b = Double(analyzer.bass); travel += dt * (0.25 + b * 1.6); turn = (turn + dt * 1.5).truncatingRemainder(dividingBy: 2 * .pi)
            // A hit is the low end rising clearly above its own recent average.
            if b > floor * 1.22 + 0.05, (hits.last.map { t - $0.at > 0.16 } ?? true) { hits.append((t, Double.random(in: 0.15...0.85), b)) }
            floor += (b - floor) * min(1, dt * 4); hits.removeAll { t - $0.at > 2 }
        }
    }

    var body: some View {
        switch kind {
        case .echoes, .disc: CoverPicture(track: player.current, plain: kind == .disc) { c in frames { g, s, _ in if let c { kind == .disc ? disc(g, s, c) : echoes(g, s, c) } } }
        default: frames(draw)
        }
    }
    private func frames(_ paint: @escaping (GraphicsContext, CGSize, Double) -> Void) -> some View {
        TimelineView(.animation(minimumInterval: calm ? 1.0 / 12 : 1.0 / 60, paused: !player.isPlaying || phase != .active)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { c, s in
                feed.step(player, t)
                paint(c, s, t)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }

    /// The cover, and how it echoes: the further out, the later and fainter, pushed by the part of the sound that belongs there.
    private func echoes(_ c: GraphicsContext, _ s: CGSize, _ cover: Cover) {
        let m = min(s.width, s.height), mid = CGPoint(x: s.width / 2, y: s.height / 2), side = m * (0.46 + 0.02 * Double(feed.analyzer.bass)), n = 18
        let soft = c.resolve(Image(uiImage: cover.haze)), turn = feed.travel * 0.22
        for i in stride(from: n, to: 0, by: -1) {
            let k = Double(i) / Double(n), e = Double(feed.analyzer.bars[min(47, i * 2)]), q = side * 1.6 * (1 + k * (0.5 + 1.1 * e)), out = k * m * (0.1 + 0.2 * e)
            var g = c; g.opacity = (1 - k * 0.85) * (0.1 + 0.25 * e)
            g.draw(soft, in: CGRect(x: mid.x + cos(turn + k * 1.4) * out - q / 2, y: mid.y + sin(turn + k * 1.4) * out - q / 2, width: q, height: q))
        }
        let r = CGRect(x: mid.x - side / 2, y: mid.y - side / 2, width: side, height: side), shape = Path(roundedRect: r, cornerRadius: side * 0.045, style: .continuous)
        var g = c; g.clip(to: shape); g.draw(c.resolve(Image(uiImage: cover.image)), in: r)
        c.stroke(shape, with: .color(.white.opacity(0.14)), lineWidth: 0.7)
    }

    /// The cover printed on a disc that turns while music plays. The light on it stays where the lamp is.
    private func disc(_ c: GraphicsContext, _ s: CGSize, _ cover: Cover) {
        let r = min(s.width, s.height) * 0.49, mid = CGPoint(x: s.width / 2, y: s.height / 2)
        func round(_ q: Double) -> Path { Path(ellipseIn: CGRect(x: mid.x - q, y: mid.y - q, width: 2 * q, height: 2 * q)) }
        var face = c; face.clip(to: round(r)); face.translateBy(x: mid.x, y: mid.y); face.rotate(by: .radians(feed.turn))
        face.draw(c.resolve(Image(uiImage: cover.image)), in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
        var light = c; light.blendMode = .screen; light.clip(to: round(r))
        let a = [0.0, 0.3, 0, 0.1, 0, 0.3, 0, 0.1, 0]
        light.fill(round(r), with: .conicGradient(Gradient(colors: a.map { Color.white.opacity($0) }), center: mid, angle: .degrees(20 + Double(feed.analyzer.bass) * 8)))
        c.fill(round(r * 0.2), with: .color(.white.opacity(0.3))); c.fill(round(r * 0.2), with: .color(w.palette.backdrop.alpha(0.55).color)); c.stroke(round(r * 0.2), with: .color(.white.opacity(0.35)), lineWidth: 1)
        c.fill(round(r * 0.075), with: .color(w.palette.backdrop.color)); c.stroke(round(r * 0.075), with: .color(.white.opacity(0.3)), lineWidth: 1); c.stroke(round(r - 0.5), with: .color(.white.opacity(0.28)), lineWidth: 1)
    }

    private func draw(_ c: GraphicsContext, _ s: CGSize, _ t: Double) {
        let a = feed.analyzer, bars = a.bars.map(Double.init), n = bars.count, r = CGRect(origin: .zero, size: s), mid = CGPoint(x: s.width / 2, y: s.height / 2), m = min(s.width, s.height)
        let paint = w.wave.played.shading(in: r), one = w.accent(.scene), two = w.palette.second.color
        switch kind {
        case .echoes, .disc: break
        case .bars:
            let u = s.width / Double(n); var p = Path()
            for i in 0..<n { let h = max(2, bars[i] * s.height); p.addRoundedRect(in: CGRect(x: Double(i) * u + 1, y: s.height - h, width: u - 2, height: h), cornerSize: CGSize(width: (u - 2) / 2, height: (u - 2) / 2)) }
            c.fill(p, with: paint)
        case .blocks:
            let cols = 16, rows = 12, u = s.width / Double(cols), v = s.height / Double(rows)
            for x in 0..<cols { let e = bars[x * 3..<x * 3 + 3].max()!; for y in 0..<rows { let on = Double(y) < e * Double(rows); c.fill(Path(CGRect(x: Double(x) * u + 1.5, y: s.height - Double(y + 1) * v + 1.5, width: u - 3, height: v - 3)), with: on ? paint : .color(w.palette.ink.alpha(0.08).color)) } }
        case .radial:
            let base = m * (0.2 + 0.05 * Double(a.bass)); var p = Path()
            for i in 0..<n * 2 { let b = bars[i < n ? i : 2 * n - 1 - i], g = Double(i) / Double(2 * n) * 2 * .pi - .pi / 2 + feed.travel * 0.12, l = m * 0.28 * b + 2
                p.move(to: CGPoint(x: mid.x + cos(g) * base, y: mid.y + sin(g) * base)); p.addLine(to: CGPoint(x: mid.x + cos(g) * (base + l), y: mid.y + sin(g) * (base + l))) }
            c.stroke(p, with: paint, style: StrokeStyle(lineWidth: max(2, m * 0.011), lineCap: .round))
            c.stroke(Path(ellipseIn: CGRect(x: mid.x - base + 5, y: mid.y - base + 5, width: 2 * base - 10, height: 2 * base - 10)), with: .color(two), lineWidth: 1.5)
        case .scope:
            var p = Path(); let k = a.waveform.count
            // Starting at a rising zero crossing holds the picture still.
            let z = (1..<k / 3).first { a.waveform[$0 - 1] <= 0 && a.waveform[$0] > 0 } ?? 0, span = k * 2 / 3
            for i in 0..<span { let q = CGPoint(x: s.width * Double(i) / Double(span - 1), y: mid.y - Double(a.waveform[z + i].clamped(to: -1...1)) * s.height * 0.48); i == 0 ? p.move(to: q) : p.addLine(to: q) }
            var g = c; g.addFilter(.blur(radius: 6)); g.stroke(p, with: paint, lineWidth: 5); c.stroke(p, with: paint, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        case .blobs:
            for j in 0..<5 {
                let e = bars[j * 9..<j * 9 + 9].reduce(0, +) / 9, q = m * (0.12 + 0.34 * e), g = feed.travel * (0.3 + Double(j) * 0.07) + Double(j) * 1.26, x = mid.x + cos(g) * m * 0.23, y = mid.y + sin(g * 1.3) * m * 0.19
                let pts = (0..<8).map { i -> Pt in let k = Double(i) * .pi / 4, v = q * (1 + 0.16 * sin(k * 3 + feed.travel * 2 + Double(j))); return Pt(x + cos(k) * v, y + sin(k) * v) }
                c.fill(Path(Pen.smooth(pts, closed: true)), with: .radialGradient(Gradient(colors: [(j % 2 == 0 ? one : two).opacity(0.75), (j % 2 == 0 ? two : one).opacity(0.25)]), center: CGPoint(x: x - q * 0.3, y: y - q * 0.3), startRadius: 0, endRadius: q * 1.3))
            }
        case .constellation:
            var d = Dice(77); let pts = (0..<26).map { i in (CGPoint(x: s.width * d(0.04, 0.96) + sin(feed.travel * 0.2 + Double(i)) * 6, y: s.height * d(0.06, 0.94) + cos(feed.travel * 0.17 + Double(i)) * 6), bars[i * 48 / 26]) }
            for i in pts.indices { for j in pts.indices where j > i { let l = hypot(pts[i].0.x - pts[j].0.x, pts[i].0.y - pts[j].0.y), e = min(pts[i].1, pts[j].1); if l < m * 0.38, e > 0.18 { var p = Path(); p.move(to: pts[i].0); p.addLine(to: pts[j].0); c.stroke(p, with: .color(two.opacity(e * (1 - l / (m * 0.38)))), lineWidth: 1) } } }
            for (p, e) in pts { let q = 2 + e * m * 0.045; c.fill(Path(ellipseIn: CGRect(x: p.x - q * 2, y: p.y - q * 2, width: q * 4, height: q * 4)), with: .radialGradient(Gradient(colors: [one.opacity(0.6 * e), .clear]), center: p, startRadius: 0, endRadius: q * 2)); c.fill(Path(Pen.poly(Pen.starPoints(p.x, p.y, q, 4, 0.3, 0), closed: true)), with: .color(one)) }
        case .ripples:
            for h in feed.hits { let k = (t - h.at) / 2, q = m * 0.75 * k; c.stroke(Path(ellipseIn: CGRect(x: s.width * h.x - q, y: mid.y - q * 0.45, width: 2 * q, height: q * 0.9)), with: .color(one.opacity((1 - k) * 0.9)), lineWidth: 1 + 5 * (1 - k) * h.strength) }
            var p = Path(); for i in 0...60 { let x = s.width * Double(i) / 60, y = mid.y + Double(a.waveform[i * 4].clamped(to: -1...1)) * s.height * 0.2; i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y)) }
            c.stroke(p, with: paint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        case .ribbons:
            for j in 0..<4 {
                let pts = (0..<9).map { i -> Pt in let b = bars[min(n - 1, i * 5 + j)], x = s.width * Double(i) / 8, y = mid.y + sin(Double(i) * 0.9 + feed.travel * (1 + Double(j) * 0.2) + Double(j)) * s.height * 0.16 - (b - 0.3) * s.height * 0.42 + Double(j - 2) * s.height * 0.05; return Pt(x, y) }
                c.stroke(Path(Pen.smooth(pts, closed: false)), with: .color((j % 2 == 0 ? one : two).opacity(0.85 - Double(j) * 0.14)), style: StrokeStyle(lineWidth: 3 + 9 * Double(a.bass) * (1 - Double(j) * 0.2), lineCap: .round))
            }
        }
    }
}
