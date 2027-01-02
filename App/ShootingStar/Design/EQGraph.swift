import StarDSP
import StarThemes
import SwiftUI

/// Where a frequency and a level are on the graph. Everything drawn on it uses this one.
private enum Scale {
    static let span = 18.0
    static func x(_ f: Double, _ width: Double) -> Double { width * log(f / 20) / log(1000) }
    static func y(_ dB: Double, _ h: Double) -> Double { h / 2 - dB / span * h / 2 }
    static func frequency(_ x: Double, _ width: Double) -> Double { (20 * pow(1000, x / max(width, 1))).clamped(to: EqualizerSettings.frequencyRange) }
}

extension EqualizerSettings {
    /// The bands shown as points, in the modes that have them.
    var points: WritableKeyPath<EqualizerSettings, [EqualizerBand]>? { switch mode { case .parametric: \.sections; case .bands: \.bands; case .simple: nil } }
}

/// The equalizer's true response, over the sound that is playing. The curve is computed from the same coefficients the
/// filters run on, and lies flat when they are not running.
struct EQGraph: View {
    let desk: SoundDesk
    let player: Player
    @Binding var selected: Int?
    var spectrum = true
    @Environment(\.world) private var w
    @Environment(\.calm) private var calm
    @State private var dragging: Int?
    @State private var begin: EqualizerBand?
    @State private var pinch: Double?

    var body: some View {
        let eq = desk.profile.equalizer, path = eq.points, pts = path.map { eq[keyPath: $0] } ?? [], runs = eq.enabled && !desk.profile.bypassed
        let rate = player.engine.effect.chain.sampleRate, curve = EqualizerCurve(path == nil ? eq.activeBands : pts, on: runs, sampleRate: rate)
        GeometryReader { g in
            let s = g.size
            ZStack {
                GridLayer(world: w).equatable()
                if spectrum { SpectrumLayer(player: player) }
                CurveLayer(curve: curve, selected: path == nil ? nil : selected, runs: runs, world: w)
                if let path { ForEach(pts) { b in handle(b, s, path, curve, eq.mode == .bands) } }
            }
            // Only the points take a touch. Anywhere else, a swipe scrolls the page.
            .contentShape(Points(at: pts.map { at($0, s) }))
            .gesture(drag(s, path))
            .contentShape(Rectangle())
            .simultaneousGesture(MagnifyGesture().onChanged { m in
                guard let i = selected, let path, pts.indices.contains(i) else { return }
                if pinch == nil { pinch = pts[i].q }
                desk.edit { $0.equalizer[keyPath: path][i].q = (pinch! / m.magnification).clamped(to: EqualizerSettings.qRange) }
            }.onEnded { _ in pinch = nil })
        }
        .accessibilityElement(children: path == nil ? .ignore : .contain)
        .accessibilityLabel("Equalizer curve").accessibilityValue(describe(curve, runs)).accessibilityIdentifier("eq-graph")
    }

    private func describe(_ c: EqualizerCurve, _ runs: Bool) -> String {
        guard runs else { return "Off" }
        let v = c.gains(at: [60, 1000, 10_000])
        return v.allSatisfy { abs($0) < 0.05 } && c.values.indices.allSatisfy { $0 % 4 != 1 || abs(c.values[$0]) < 0.05 } ? "Flat" : zip(["Bass", "Middle", "Treble"], v).map { "\($0) \(Format.db($1))" }.joined(separator: ", ")
    }

    private struct Points: Shape {
        let at: [CGPoint]
        func path(in r: CGRect) -> Path { var p = Path(); for c in at { p.addEllipse(in: CGRect(x: c.x - 30, y: c.y - 30, width: 60, height: 60)) }; return p }
    }

    private func at(_ b: EqualizerBand, _ s: CGSize) -> CGPoint { CGPoint(x: Scale.x(b.frequency, s.width), y: Scale.y(b.kind.usesGain ? b.gainDB : 0, s.height)) }

    private func drag(_ s: CGSize, _ path: WritableKeyPath<EqualizerSettings, [EqualizerBand]>?) -> some Gesture {
        DragGesture(minimumDistance: 0).onChanged { d in
            guard let path else { return }
            if dragging == nil {
                func far(_ b: EqualizerBand) -> Double { let p = at(b, s); return hypot(p.x - d.startLocation.x, p.y - d.startLocation.y) }
                guard let near = desk.profile.equalizer[keyPath: path].min(by: { far($0) < far($1) }), far(near) < 46 else { return }
                dragging = near.id; begin = near
                if selected != near.id { Haptics.tick(); withAnimation(calm ? nil : .snappy(duration: 0.25)) { selected = near.id } }
            }
            guard let i = dragging, let b = begin, hypot(d.translation.width, d.translation.height) > 3 else { return }
            var flat = false
            desk.edit {
                $0.equalizer[keyPath: path][i].enabled = true
                $0.equalizer[keyPath: path][i].frequency = Scale.frequency(Scale.x(b.frequency, s.width) + d.translation.width, s.width)
                if b.kind.usesGain {
                    var v = (b.gainDB - d.translation.height / (s.height / 2) * Scale.span).clamped(to: EqualizerSettings.gainRange)
                    if abs(v) < 0.25 { v = 0; flat = $0.equalizer[keyPath: path][i].gainDB != 0 }
                    $0.equalizer[keyPath: path][i].gainDB = v
                }
            }
            if flat { Haptics.tick() }
        }.onEnded { _ in dragging = nil; begin = nil }
    }

    @ViewBuilder private func handle(_ b: EqualizerBand, _ s: CGSize, _ path: WritableKeyPath<EqualizerSettings, [EqualizerBand]>, _ curve: EqualizerCurve, _ numbered: Bool) -> some View {
        let on = selected == b.id, k = numbered ? w.eq.handleSize : max(w.eq.handleSize, 24), p = at(b, s), ink: Color = w.eq.handleMaterial.fill.average.luminance > 0.35 ? .black : .white
        if on, b.enabled, b.kind.usesGain {
            // A shelf has half its gain at its own frequency, so its point stands off the line. This ties the two together.
            let y = Scale.y(curve.gainDB(at: b.frequency), s.height)
            Path { $0.move(to: p); $0.addLine(to: CGPoint(x: p.x, y: y)) }.stroke(w.palette.panelInk.color.opacity(0.5), lineWidth: 1)
            Circle().fill(w.palette.panelInk.color).frame(width: 7, height: 7).position(x: p.x, y: y)
        }
        ZStack {
            FigureShape(w.eq.handle).stroke(w.palette.panelInk.color, lineWidth: 2).frame(width: k + 10, height: k + 10).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.7)
            if b.enabled { SurfaceView(w.eq.handle, w.eq.handleMaterial).frame(width: k, height: k) } else {
                FigureShape(w.eq.handle).fill(w.panel.material.fill.average.color).frame(width: k, height: k)
                FigureShape(w.eq.handle).stroke(w.palette.panelSoft.color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])).frame(width: k, height: k)
            }
            let c = b.enabled ? ink : w.palette.panelSoft.color
            if numbered { Text("\(b.id + 1)").font(.system(size: 10, weight: .bold)).foregroundStyle(c) } else { FilterGlyph(kind: b.kind).stroke(c, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)).frame(width: k * 0.54, height: k * 0.36) }
        }
        .position(p).allowsHitTesting(false)
        .accessibilityElement().accessibilityLabel(numbered ? "Band \(b.id + 1), \(b.kind.title)" : b.kind.title)
        .accessibilityValue((b.enabled ? "" : "Off, ") + "\(Format.hz(b.frequency)), \(Format.db(b.gainDB))").accessibilityIdentifier("eq-point-\(b.id)")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityAdjustableAction { d in selected = b.id; desk.edit { $0.equalizer[keyPath: path][b.id].gainDB = (b.gainDB + (d == .increment ? 1 : -1)).clamped(to: EqualizerSettings.gainRange) } }
        .accessibilityAction(named: "Select") { selected = b.id }
    }
}

/// A small drawing of what a filter does.
struct FilterGlyph: Shape {
    let kind: FilterKind
    func path(in r: CGRect) -> Path {
        var p = Path(); func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        switch kind {
        case .lowShelf: p.move(to: pt(0, 0)); p.addLine(to: pt(0.2, 0)); p.addCurve(to: pt(0.8, 1), control1: pt(0.5, 0), control2: pt(0.5, 1)); p.addLine(to: pt(1, 1))
        case .highShelf: p.move(to: pt(0, 1)); p.addLine(to: pt(0.2, 1)); p.addCurve(to: pt(0.8, 0), control1: pt(0.5, 1), control2: pt(0.5, 0)); p.addLine(to: pt(1, 0))
        case .bell, .bandPass: p.move(to: pt(0, 1)); p.addCurve(to: pt(0.5, 0), control1: pt(0.32, 1), control2: pt(0.3, 0)); p.addCurve(to: pt(1, 1), control1: pt(0.7, 0), control2: pt(0.68, 1))
        case .notch: p.move(to: pt(0, 0)); p.addCurve(to: pt(0.5, 1), control1: pt(0.4, 0), control2: pt(0.45, 1)); p.addCurve(to: pt(1, 0), control1: pt(0.55, 1), control2: pt(0.6, 0))
        case .lowPass: p.move(to: pt(0, 0)); p.addLine(to: pt(0.45, 0)); p.addQuadCurve(to: pt(1, 1), control: pt(0.8, 0))
        case .highPass: p.move(to: pt(0, 1)); p.addQuadCurve(to: pt(0.55, 0), control: pt(0.2, 0)); p.addLine(to: pt(1, 0))
        }
        return p
    }
}

/// Lines and numbers. They change only with the world, so a drag or the spectrum never draws them again.
private struct GridLayer: View, Equatable {
    let world: World
    private var w: World { world }
    nonisolated static func == (a: GridLayer, b: GridLayer) -> Bool { a.world === b.world }
    var body: some View { Canvas { c, s in draw(c, s) }.allowsHitTesting(false).accessibilityHidden(true) }

    func draw(_ c: GraphicsContext, _ s: CGSize) {
        let line = w.palette.line.color, ink = w.palette.panelSoft.color, fs = [50.0, 100, 200, 500, 1000, 2000, 5000, 10_000], dbs = [-12.0, -6, 0, 6, 12]
        switch w.eq.grid {
        case .none: break
        case .lines, .scope:
            for f in fs { c.fill(Path(CGRect(x: Scale.x(f, s.width), y: 0, width: 1, height: s.height)), with: .color(line)) }
            for d in dbs { c.fill(Path(CGRect(x: 0, y: Scale.y(d, s.height), width: s.width, height: 1)), with: .color(line)) }
            if w.eq.grid == .scope { for i in 0..<50 { let u = s.width * Double(i) / 50; c.fill(Path(CGRect(x: u, y: s.height / 2 - 2.5, width: 1, height: 5)), with: .color(line)) } }
        case .dots: for f in fs { for d in stride(from: -15.0, through: 15, by: 3) { c.fill(Path(ellipseIn: CGRect(x: Scale.x(f, s.width) - 1, y: Scale.y(d, s.height) - 1, width: 2, height: 2)), with: .color(ink.opacity(0.5))) } }
        case .cross: for f in fs { for d in dbs { let p = CGPoint(x: Scale.x(f, s.width), y: Scale.y(d, s.height)); c.fill(Path(CGRect(x: p.x - 4, y: p.y - 0.5, width: 8, height: 1)), with: .color(ink.opacity(0.5))); c.fill(Path(CGRect(x: p.x - 0.5, y: p.y - 4, width: 1, height: 8)), with: .color(ink.opacity(0.5))) } }
        case .staff: for i in -2...2 { c.fill(Path(CGRect(x: 0, y: s.height / 2 + Double(i) * s.height / 7, width: s.width, height: 1)), with: .color(line)) }
        case .rings: for i in 1...5 { let r = s.height * 0.16 * Double(i); c.stroke(Path(ellipseIn: CGRect(x: s.width / 2 - r * 1.6, y: s.height / 2 - r * 0.6, width: r * 3.2, height: r * 1.2)), with: .color(line), lineWidth: 1) }
        }
        c.fill(Path(CGRect(x: 0, y: s.height / 2 - 0.5, width: s.width, height: 1)), with: .color(ink.opacity(0.6)))
        for (f, t) in [(50.0, "50"), (200, "200"), (1000, "1k"), (5000, "5k")] { c.draw(Text(t).font(w.type.numeral.font(10)).foregroundStyle(ink), at: CGPoint(x: Scale.x(f, s.width), y: s.height - 8)) }
        for d in [12.0, -12] { c.draw(Text(d > 0 ? "+12" : "−12").font(w.type.numeral.font(10)).foregroundStyle(ink), at: CGPoint(x: 14, y: Scale.y(d, s.height))) }
    }
}

/// The sound that is playing, after the equalizer and effects. Drawn apart from the curve, in the quiet text colour, so the
/// two cannot be taken for one another.
private struct SpectrumLayer: View {
    let player: Player
    @Environment(\.world) private var w
    @Environment(\.calm) private var calm
    @Environment(\.onScreen) private var onScreen
    @Environment(\.scenePhase) private var phase
    @State private var feed = Feed()

    @MainActor final class Feed {
        let trace = SpectrumTrace(points: 120)
        private var last = 0.0
        func step(_ p: Player, _ t: Double) { guard t != last else { return }; trace.update(from: p.engine.effect.chain, dt: last == 0 ? 1.0 / 30 : min(t - last, 0.1)); last = t }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: calm ? 1.0 / 10 : 1.0 / 30, paused: !player.isPlaying || !onScreen || phase != .active)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { c, s in
                feed.step(player, t)
                let n = feed.trace.levels.count
                // Music falls by about 3 dB each octave. Raised by as much, an even mix looks even.
                let p = feed.trace.levels.enumerated().map { i, v in
                    let dB = Double(v) + 3 * log2(SpectrumTrace.frequency(i, of: n) / 1000)
                    return CGPoint(x: s.width * Double(i) / Double(n - 1), y: s.height * (1 - ((dB + 78) / 72).clamped(to: 0...1) * 0.94))
                }
                var line = Path(); line.move(to: p[0])
                for i in 1..<n { line.addQuadCurve(to: CGPoint(x: (p[i - 1].x + p[i].x) / 2, y: (p[i - 1].y + p[i].y) / 2), control: p[i - 1]) }
                line.addLine(to: p[n - 1])
                var area = line; area.addLine(to: CGPoint(x: s.width, y: s.height)); area.addLine(to: CGPoint(x: 0, y: s.height)); area.closeSubpath()
                let ink = w.palette.panelSoft.color
                c.fill(area, with: .linearGradient(Gradient(colors: [ink.opacity(0.34), ink.opacity(0.1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)))
                c.stroke(line, with: .color(ink.opacity(0.5)), lineWidth: 1)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Numbers that SwiftUI can glide between.
struct Steps: VectorArithmetic {
    var v: [Double]
    static var zero: Steps { Steps(v: []) }
    private static func join(_ a: Steps, _ b: Steps, _ f: (Double, Double) -> Double) -> Steps {
        if a.v.isEmpty { return Steps(v: b.v.map { f(0, $0) }) }; if b.v.isEmpty { return Steps(v: a.v.map { f($0, 0) }) }
        return Steps(v: zip(a.v, b.v).map(f))
    }
    static func + (a: Steps, b: Steps) -> Steps { join(a, b, +) }
    static func - (a: Steps, b: Steps) -> Steps { join(a, b, -) }
    mutating func scale(by k: Double) { for i in v.indices { v[i] *= k } }
    var magnitudeSquared: Double { v.reduce(0) { $0 + $1 * $1 } }
}

/// The response. Under a finger it follows at once; a reset, a switch or an undo makes it glide.
private struct CurveLayer: View, Animatable {
    var curve: EqualizerCurve
    let selected: Int?, runs: Bool, world: World
    private static let fs = (0..<200).map { 20 * pow(1000, Double($0) / 199) }

    nonisolated var animatableData: Steps {
        get { Steps(v: curve.values) }
        // Another mode has another number of bands. There is no way between the two, so the new curve simply appears.
        set { if newValue.v.count == curve.values.count { curve.values = newValue.v } }
    }

    private func line(_ c: EqualizerCurve, _ s: CGSize) -> Path {
        var p = Path(); p.addLines(zip(Self.fs, c.gains(at: Self.fs)).map { CGPoint(x: Scale.x($0, s.width), y: Scale.y($1, s.height)) }); return p
    }

    var body: some View {
        let w = world
        Canvas { c, s in
            let l = line(curve, s), rect = CGRect(origin: .zero, size: s)
            var area = l; area.addLine(to: CGPoint(x: s.width, y: s.height / 2)); area.addLine(to: CGPoint(x: 0, y: s.height / 2)); area.closeSubpath()
            c.fill(area, with: .color(w.eq.fill.color))
            if let i = selected, curve.kinds.indices.contains(i), curve.values[i * 4 + 3] > 0 { c.stroke(line(curve.only(i), s), with: .color(w.palette.panelInk.color.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
            let st = StrokeStyle(lineWidth: w.eq.width, lineCap: w.id == .macintosh ? .butt : .round, lineJoin: .round)
            if w.eq.glow, runs { var g = c; g.addFilter(.blur(radius: 6)); g.stroke(l, with: w.eq.line.shading(in: rect), style: st) }
            c.stroke(l, with: runs ? w.eq.line.shading(in: rect) : .color(w.palette.panelSoft.alpha(0.6).color), style: st)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension FilterKind {
    var title: String { switch self { case .bell: "Bell"; case .lowShelf: "Low shelf"; case .highShelf: "High shelf"; case .lowPass: "Low pass"; case .highPass: "High pass"; case .bandPass: "Band pass"; case .notch: "Notch" } }
}
