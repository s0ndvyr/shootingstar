import StarDSP
import StarThemes
import SwiftUI

/// The equalizer's true response. The curve is computed from the same coefficients the filters run on.
struct EQGraph: View {
    let desk: SoundDesk
    let sampleRate: Double
    @Binding var selected: Int?
    @Environment(\.world) private var w
    @State private var dragging: Int?
    @State private var begin: EqualizerBand?
    @State private var pinch: Double?
    private let span = 18.0

    private func x(_ f: Double, _ width: Double) -> Double { width * log(f / 20) / log(1000) }
    private func y(_ dB: Double, _ h: Double) -> Double { h / 2 - dB / span * h / 2 }

    var body: some View {
        let eq = desk.profile.equalizer
        GeometryReader { g in
            let s = g.size
            ZStack {
                Canvas { c, s in grid(c, s); curve(c, s, eq) }
                if eq.advanced {
                    ForEach(eq.bands) { b in handle(b, s) }
                }
            }
            .contentShape(Rectangle())
            .gesture(drag(s, eq))
            .simultaneousGesture(MagnifyGesture().onChanged { m in
                guard let i = selected, desk.profile.equalizer.advanced else { return }
                if pinch == nil { pinch = desk.profile.equalizer.bands[i].q }
                desk.edit { $0.equalizer.bands[i].q = (pinch! / m.magnification).clamped(to: EqualizerSettings.qRange) }
            }.onEnded { _ in pinch = nil })
        }
        .accessibilityElement(children: eq.advanced ? .contain : .ignore)
        .accessibilityLabel("Equalizer curve").accessibilityValue(describe(eq))
    }

    private func describe(_ e: EqualizerSettings) -> String {
        guard e.enabled, !e.isFlat else { return "Flat" }
        let r = EqualizerResponse(e, sampleRate: sampleRate)
        return [("Bass", 60.0), ("Middle", 1000), ("Treble", 10_000)].map { "\($0.0) \(Format.db(r.gainDB(at: $0.1)))" }.joined(separator: ", ")
    }

    private func drag(_ s: CGSize, _ eq: EqualizerSettings) -> some Gesture {
        DragGesture(minimumDistance: 0).onChanged { d in
            guard eq.advanced else { return }
            if dragging == nil {
                let near = eq.bands.min { a, b in dist(a, d.startLocation, s) < dist(b, d.startLocation, s) }
                guard let near, dist(near, d.startLocation, s) < 46 else { return }
                dragging = near.id; begin = near; if selected != near.id { Haptics.tick() }; selected = near.id
            }
            guard let i = dragging, let b = begin, hypot(d.translation.width, d.translation.height) > 3 else { return }
            desk.edit {
                $0.equalizer.bands[i].enabled = true
                $0.equalizer.bands[i].frequency = (20 * pow(1000, (x(b.frequency, s.width) + d.translation.width) / s.width)).clamped(to: EqualizerSettings.frequencyRange)
                if b.kind.usesGain {
                    var v = (b.gainDB - d.translation.height / (s.height / 2) * span).clamped(to: EqualizerSettings.gainRange)
                    if abs(v) < 0.25 { v = 0 }
                    $0.equalizer.bands[i].gainDB = v
                }
            }
        }.onEnded { _ in dragging = nil; begin = nil }
    }
    private func dist(_ b: EqualizerBand, _ p: CGPoint, _ s: CGSize) -> Double { hypot(x(b.frequency, s.width) - p.x, y(b.kind.usesGain ? b.gainDB : 0, s.height) - p.y) }

    private func handle(_ b: EqualizerBand, _ s: CGSize) -> some View {
        let on = selected == b.id, k = w.eq.handleSize
        return ZStack {
            if on { FigureShape(w.eq.handle).stroke(w.palette.panelInk.color, lineWidth: 2).frame(width: k + 10, height: k + 10) }
            SurfaceView(w.eq.handle, w.eq.handleMaterial).frame(width: k, height: k)
            Text("\(b.id + 1)").font(.system(size: 10, weight: .bold)).foregroundStyle(w.eq.handleMaterial.fill.average.luminance > 0.35 ? .black : .white)
        }
        .opacity(b.enabled ? 1 : 0.35)
        .position(x: x(b.frequency, s.width), y: y(b.kind.usesGain ? b.gainDB : 0, s.height))
        .allowsHitTesting(false)
        .accessibilityElement().accessibilityLabel("Band \(b.id + 1), \(b.kind.title)").accessibilityValue("\(Format.hz(b.frequency)), \(Format.db(b.gainDB))")
        .accessibilityAdjustableAction { d in selected = b.id; desk.edit { $0.equalizer.bands[b.id].gainDB = (b.gainDB + (d == .increment ? 1 : -1)).clamped(to: EqualizerSettings.gainRange) } }
        .accessibilityAction(named: "Select") { selected = b.id }
    }

    private func grid(_ c: GraphicsContext, _ s: CGSize) {
        let line = w.palette.line.color, ink = w.palette.panelSoft.color, fs = [50.0, 100, 200, 500, 1000, 2000, 5000, 10_000], dbs = [-12.0, -6, 0, 6, 12]
        switch w.eq.grid {
        case .none: break
        case .lines, .scope:
            for f in fs { c.fill(Path(CGRect(x: x(f, s.width), y: 0, width: 1, height: s.height)), with: .color(line)) }
            for d in dbs { c.fill(Path(CGRect(x: 0, y: y(d, s.height), width: s.width, height: 1)), with: .color(line)) }
            if w.eq.grid == .scope { for i in 0..<50 { let u = s.width * Double(i) / 50; c.fill(Path(CGRect(x: u, y: s.height / 2 - 2.5, width: 1, height: 5)), with: .color(line)) } }
        case .dots: for f in fs { for d in stride(from: -15.0, through: 15, by: 3) { c.fill(Path(ellipseIn: CGRect(x: x(f, s.width) - 1, y: y(d, s.height) - 1, width: 2, height: 2)), with: .color(ink.opacity(0.5))) } }
        case .cross: for f in fs { for d in dbs { let p = CGPoint(x: x(f, s.width), y: y(d, s.height)); c.fill(Path(CGRect(x: p.x - 4, y: p.y - 0.5, width: 8, height: 1)), with: .color(ink.opacity(0.5))); c.fill(Path(CGRect(x: p.x - 0.5, y: p.y - 4, width: 1, height: 8)), with: .color(ink.opacity(0.5))) } }
        case .staff: for i in -2...2 { c.fill(Path(CGRect(x: 0, y: s.height / 2 + Double(i) * s.height / 7, width: s.width, height: 1)), with: .color(line)) }
        case .rings: for i in 1...5 { let r = s.height * 0.16 * Double(i); c.stroke(Path(ellipseIn: CGRect(x: s.width / 2 - r * 1.6, y: s.height / 2 - r * 0.6, width: r * 3.2, height: r * 1.2)), with: .color(line), lineWidth: 1) }
        }
        c.fill(Path(CGRect(x: 0, y: s.height / 2 - 0.5, width: s.width, height: 1)), with: .color(ink.opacity(0.6)))
        for (f, t) in [(50.0, "50"), (200, "200"), (1000, "1k"), (5000, "5k")] { c.draw(Text(t).font(w.type.numeral.font(10)).foregroundStyle(ink), at: CGPoint(x: x(f, s.width), y: s.height - 8)) }
        for d in [12.0, -12] { c.draw(Text(d > 0 ? "+12" : "−12").font(w.type.numeral.font(10)).foregroundStyle(ink), at: CGPoint(x: 14, y: y(d, s.height))) }
    }

    private func curve(_ c: GraphicsContext, _ s: CGSize, _ eq: EqualizerSettings) {
        let r = EqualizerResponse(eq, sampleRate: sampleRate), pts = r.curve(points: 220).map { CGPoint(x: x($0.frequency, s.width), y: y($0.gainDB, s.height)) }, rect = CGRect(origin: .zero, size: s)
        var line = Path(); line.addLines(pts)
        var area = line; area.addLine(to: CGPoint(x: s.width, y: s.height / 2)); area.addLine(to: CGPoint(x: 0, y: s.height / 2)); area.closeSubpath()
        c.fill(area, with: .color(w.eq.fill.color))
        if eq.advanced, let i = selected, eq.bands.indices.contains(i), eq.bands[i].enabled {
            var one = eq; for j in one.bands.indices where j != i { one.bands[j].enabled = false }
            var p = Path(); p.addLines(EqualizerResponse(one, sampleRate: sampleRate).curve(points: 160).map { CGPoint(x: x($0.frequency, s.width), y: y($0.gainDB, s.height)) })
            c.stroke(p, with: .color(w.palette.panelSoft.color), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        let st = StrokeStyle(lineWidth: w.eq.width, lineCap: w.id == .macintosh ? .butt : .round, lineJoin: .round)
        if w.eq.glow { var g = c; g.addFilter(.blur(radius: 6)); g.stroke(line, with: w.eq.line.shading(in: rect), style: st) }
        c.stroke(line, with: eq.enabled ? w.eq.line.shading(in: rect) : .color(w.palette.panelSoft.alpha(0.5).color), style: st)
    }
}

extension FilterKind {
    var title: String { switch self { case .bell: "Bell"; case .lowShelf: "Low shelf"; case .highShelf: "High shelf"; case .lowPass: "Low pass"; case .highPass: "High pass"; case .bandPass: "Band pass"; case .notch: "Notch" } }
}
