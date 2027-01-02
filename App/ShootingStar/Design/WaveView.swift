import StarDSP
import StarThemes
import SwiftUI

/// Draws a waveform in the world's own notation. The shape always comes from the audio.
struct WaveDrawing {
    let style: WaveStyle
    /// A style that plays along a plain line still draws the music wherever its shape matters, as slim bars.
    init(style s: WaveStyle) { style = s.kind == .track ? WaveStyle(.bars, played: s.played, rest: s.rest, 2.5, gap: 1.5) : s }

    func count(_ width: Double) -> Int {
        switch style.kind { case .filled, .line, .ribbon: max(2, Int(width / 2)); default: max(2, Int(width / (style.width + style.gap))) }
    }

    /// `played` is the x position up to which the played colour is used.
    func draw(_ c: GraphicsContext, _ cols: [Waveform.Column], in r: CGRect, played: Double, dim: Double = 1) {
        guard !cols.isEmpty else { return }
        let rest = shape(cols, r, rest: true), done = shape(cols, r, rest: false)
        func paint(_ p: Path, _ s: GraphicsContext.Shading, _ g: GraphicsContext) {
            switch style.kind { case .line: g.stroke(p, with: s, lineWidth: style.width); default: g.fill(p, with: s) }
        }
        var right = c; right.opacity = dim; right.clip(to: Path(CGRect(x: max(r.minX, played), y: r.minY - 20, width: max(0, r.maxX - played), height: r.height + 40)))
        paint(rest, .color(style.rest.color), right)
        guard played > r.minX else { return }
        var left = c; left.opacity = dim; left.clip(to: Path(CGRect(x: r.minX - 4, y: r.minY - 20, width: played - r.minX + 4, height: r.height + 40)))
        if style.glow { var g = left; g.addFilter(.blur(radius: 5)); g.opacity = 0.7 * dim; paint(done, style.played.shading(in: r), g) }
        if style.kind == .glitch {
            for (dx, h) in [(-2.0, UInt32(0x5eeaff)), (2, 0xff4e88)] { var g = left; g.translateBy(x: dx, y: 0); g.opacity = 0.6 * dim; paint(done, .color(RGBA(h).color), g) }
        }
        paint(done, style.played.shading(in: r), left)
    }

    private func shape(_ cols: [Waveform.Column], _ r: CGRect, rest: Bool) -> Path {
        var p = Path(); let n = cols.count, u = r.width / Double(n), mid = r.midY, half = r.height / 2, bw = max(1, u - style.gap)
        // Gentle expansion keeps heavily limited songs from turning into a solid block.
        func m(_ i: Int) -> Double { let c = cols[i]; return max(0.015, pow(Double(c.rms * 1.1 + c.magnitude * 0.45), 1.25)).clamped(to: 0...1) }
        func x(_ i: Int) -> Double { r.minX + Double(i) * u }
        switch style.kind {
        case .bars, .glitch, .track:
            for i in 0..<n { let h = max(style.width, m(i) * r.height); p.addRoundedRect(in: CGRect(x: x(i), y: mid - h / 2, width: bw, height: h), cornerSize: CGSize(width: style.kind == .bars ? bw / 2 : 0, height: style.kind == .bars ? bw / 2 : 0)) }
        case .mirrored:
            for i in 0..<n { let h = m(i) * r.height * 0.66, d = m(i) * r.height * 0.26, y = r.minY + r.height * 0.68; p.addRoundedRect(in: CGRect(x: x(i), y: y - h, width: bw, height: max(2, h)), cornerSize: CGSize(width: bw / 2, height: bw / 2)); p.addRect(CGRect(x: x(i), y: y + 3, width: bw, height: max(1, d))) }
        case .filled, .ribbon:
            let ribbon = style.kind == .ribbon
            func edge(_ up: Bool) -> [CGPoint] { (0..<n).map { i in
                let a = i > 0 ? m(i - 1) : m(i), b = i + 1 < n ? m(i + 1) : m(i), v = ribbon ? (a + m(i) + b) / 3 : m(i), sway = ribbon ? sin(Double(i) * 0.06) * half * 0.16 : 0
                return CGPoint(x: x(i) + u / 2, y: mid + sway + (up ? -1 : 1) * max(0.8, v * half * (ribbon ? 0.84 : 1)))
            } }
            p.addLines(edge(true) + edge(false).reversed()); p.closeSubpath()
        case .line:
            // The true signal: alternating low and high points of every column.
            p.move(to: CGPoint(x: r.minX, y: mid))
            for i in 0..<n { let q = cols[i]; p.addLine(to: CGPoint(x: x(i), y: mid - Double(q.high) * half)); p.addLine(to: CGPoint(x: x(i) + u / 2, y: mid - Double(q.low) * half)) }
        case .dots:
            for i in 0..<n { let h = m(i) * half, k = max(1, Int(h / (style.width * 1.9))); for j in 0..<k { for s in j == 0 ? [1.0] : [1.0, -1] { let y = mid + s * Double(j) * style.width * 1.9; p.addEllipse(in: CGRect(x: x(i), y: y - bw / 2, width: bw, height: bw)) } } }
        case .stipple:
            for i in 0..<n { var d = Dice(UInt64(i + 3)); for _ in 0..<max(1, Int(m(i) * 16)) { let y = mid + (d.next() + d.next() - 1) * m(i) * half * 1.15, q = d(1, 2.3); p.addEllipse(in: CGRect(x: x(i) + d(0, 2), y: y, width: q, height: q)) } }
        case .blocks:
            let q = bw + style.gap; for i in 0..<n { let k = max(1, Int((m(i) * r.height / q).rounded())); for j in 0..<k { p.addRect(CGRect(x: x(i), y: r.maxY - Double(j + 1) * q, width: bw, height: bw)) } }
        case .beads:
            for i in 0..<n { let h = m(i) * half * 0.92, b = bw * (0.45 + 0.55 * m(i)); p.addRect(CGRect(x: x(i) + bw / 2 - 0.5, y: mid - h, width: 1, height: 2 * h)); for s in [-1.0, 1] { p.addEllipse(in: CGRect(x: x(i) + (bw - b) / 2, y: mid + s * h - b / 2, width: b, height: b)) } }
        case .needles:
            for i in 0..<n { let h = m(i) * half, c = x(i) + bw / 2; p.addLines([CGPoint(x: c, y: mid - h), CGPoint(x: c + bw * 0.6, y: mid), CGPoint(x: c, y: mid + h), CGPoint(x: c - bw * 0.6, y: mid)]); p.closeSubpath() }
        case .petals:
            for i in 0..<n { let h = max(3, m(i) * r.height), c = x(i) + bw / 2; p.move(to: CGPoint(x: c, y: mid - h / 2)); p.addQuadCurve(to: CGPoint(x: c, y: mid + h / 2), control: CGPoint(x: c + bw, y: mid)); p.addQuadCurve(to: CGPoint(x: c, y: mid - h / 2), control: CGPoint(x: c - bw, y: mid)) }
        }
        return p
    }
}

extension Comparable { func clamped(to r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) } }

/// Loads a song's waveform once and hands it to whoever draws it.
struct WaveLoader<Content: View>: View {
    let url: URL?
    @ViewBuilder var content: (Waveform?) -> Content
    @Environment(AppModel.self) private var app
    @State private var wave: Waveform?
    var body: some View {
        content(wave).task(id: url) { wave = nil; guard let url else { return }; wave = try? await app.analysis.waveform(for: url) }
    }
}

/// The seekable overview on the player. Redraws only its playhead edge as music plays.
struct WaveScrubber: View {
    let wave: Waveform?
    let duration: Double
    var loop: ClosedRange<Double>?
    let position: () -> Double
    let playing: Bool
    /// Draws a plain line with a knob instead of the music.
    var line = false
    let onSeek: (Double) -> Void
    @Environment(\.world) private var w
    @Environment(\.onScreen) private var onScreen
    @State private var drag: Double?
    @State private var cols: [Waveform.Column] = []
    @State private var width = 0.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !onScreen || (!playing && drag == nil))) { _ in
            let now = drag ?? position(), f = duration > 0 ? now / duration : 0
            Canvas { c, s in
                let r = CGRect(x: 0, y: 4, width: s.width, height: s.height - 8), x = s.width * f
                if let loop, duration > 0 {
                    let a = loop.lowerBound / duration * s.width, b = loop.upperBound / duration * s.width
                    c.fill(Path(roundedRect: CGRect(x: a, y: 0, width: b - a, height: s.height), cornerRadius: 5), with: .color(w.palette.second.alpha(0.22).color))
                    for q in [a, b] { c.fill(Path(CGRect(x: q - 1, y: 0, width: 2, height: s.height)), with: .color(w.palette.second.color)) }
                }
                if line {
                    let y = s.height / 2, h = w.wave.width * (drag == nil ? 1 : 1.6), q = drag == nil ? 6.5 : 9
                    c.fill(Path(roundedRect: CGRect(x: 0, y: y - h / 2, width: s.width, height: h), cornerRadius: h / 2), with: .color(w.wave.rest.color))
                    c.fill(Path(roundedRect: CGRect(x: 0, y: y - h / 2, width: max(h, x), height: h), cornerRadius: h / 2), with: w.wave.played.shading(in: r))
                    c.fill(Path(ellipseIn: CGRect(x: min(max(x, q), s.width - q) - q, y: y - q, width: 2 * q, height: 2 * q)), with: .color(w.palette.ink.color))
                } else {
                    WaveDrawing(style: w.wave).draw(c, cols, in: r, played: x)
                    c.fill(Path(roundedRect: CGRect(x: x - 1, y: 0, width: 2, height: s.height), cornerRadius: 1), with: .color(w.palette.ink.color))
                }
                if drag != nil { c.draw(Text(Format.time(now)).font(w.type.numeral.font(15)).foregroundStyle(w.palette.ink.color), at: CGPoint(x: min(max(x, 24), s.width - 24), y: -12)) }
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { g in drag = Double(g.location.x / max(width, 1)).clamped(to: 0...1) * duration }.onEnded { _ in if let d = drag { onSeek(d) }; drag = nil })
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0; rebuild() }
        .onChange(of: wave?.frames) { rebuild() }.onChange(of: w.id) { rebuild() }
        .accessibilityElement().accessibilityLabel("Position").accessibilityValue("\(Format.spoken(position())) of \(Format.spoken(duration))")
        .accessibilityAdjustableAction { onSeek((position() + ($0 == .increment ? 10 : -10)).clamped(to: 0...max(duration, 0))) }
    }
    private func rebuild() { guard width > 0 else { return }; let n = WaveDrawing(style: w.wave).count(width); cols = wave?.columns(n) ?? Array(repeating: .silent, count: n) }
}

/// A still picture of a waveform, for lists, stems and comparisons.
struct WaveThumb: View {
    let wave: Waveform?
    var range: ClosedRange<Double> = 0...1
    var progress = 0.0
    @Environment(\.world) private var w
    var body: some View {
        Canvas { c, s in
            let d = WaveDrawing(style: w.wave); guard let wave else { return }
            d.draw(c, wave.columns(d.count(s.width), in: range), in: CGRect(origin: .zero, size: s), played: s.width * progress)
        }.accessibilityHidden(true)
    }
}
