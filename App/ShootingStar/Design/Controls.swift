import StarThemes
import SwiftUI

@MainActor
enum Haptics {
    static var enabled = true
    private static let soft = UIImpactFeedbackGenerator(style: .soft), firm = UIImpactFeedbackGenerator(style: .rigid), pick = UISelectionFeedbackGenerator()
    static func tap() { if enabled { soft.impactOccurred(intensity: 0.7) } }
    static func thud() { if enabled { firm.impactOccurred() } }
    static func tick() { if enabled { pick.selectionChanged() } }
}

/// Press behaviour in the world's own manner.
struct WorldButtonStyle: ButtonStyle {
    let control: Control
    var size: CGSize
    @Environment(\.calm) private var calm
    @Environment(\.isEnabled) private var on

    func makeBody(configuration c: Configuration) -> some View {
        let p = c.isPressed, d = p ? 1.0 : 0, press = control.press
        c.label
            .foregroundStyle(press == .invert && p ? control.material.fill.average.color : control.ink.color)
            .frame(width: size.width, height: size.height)
            .background {
                ZStack {
                    SurfaceView(control.figure, control.material, depth: press == .sink || press == .dim ? d : 0)
                    if press == .invert, p { FigureShape(control.figure).fill(control.ink.color) }
                    if press == .ripple, p { FigureShape(control.figure).stroke(control.ink.color.opacity(0.35), lineWidth: 2).scaleEffect(1.25) }
                }
            }
            .modifier(Glow(color: press == .glow ? control.material.fill.average.color : nil, on: p))
            .offset(y: press == .sink && p ? min(control.material.shadow?.y ?? 2, 5) : 0)
            .scaleEffect(calm ? 1 : press == .squash && p ? 0.88 : press == .ripple && p ? 0.94 : 1)
            .rotationEffect(.degrees(!calm && press == .tilt && p ? -7 : 0))
            .opacity(on ? 1 : 0.4)
            .animation(calm ? nil : p ? .easeOut(duration: 0.07) : .spring(duration: 0.4, bounce: press == .squash ? 0.55 : 0.3), value: p)
            .contentShape(Rectangle())
    }
}

/// Light around a pressed button, in worlds whose buttons glow. Elsewhere not even an empty shadow is set up.
private struct Glow: ViewModifier {
    let color: Color?, on: Bool
    func body(content: Content) -> some View { if let color { content.shadow(color: on ? color : .clear, radius: 14) } else { content } }
}

enum Role { case normal, primary, tile }

/// A glyph button. `label` is what VoiceOver says.
struct GlyphButton: View {
    let glyph: Glyph, label: String
    var role = Role.normal, size = 46.0, active = false
    let action: () -> Void
    @Environment(\.world) private var w
    init(_ g: Glyph, _ label: String, role: Role = .normal, size: Double = 46, active: Bool = false, action: @escaping () -> Void) { glyph = g; self.label = label; self.role = role; self.size = size; self.active = active; self.action = action }
    var body: some View {
        let c = active ? w.nav.selected : role == .primary ? w.primary : role == .tile ? w.tile : w.button
        Button { Haptics.tap(); action() } label: { Icon(glyph, size: size * 0.38) }
            .buttonStyle(WorldButtonStyle(control: c, size: CGSize(width: size, height: size)))
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel(label).accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Just the glyph, for dense places. Keeps a full-size touch target.
struct BareButton: View {
    let glyph: Glyph, label: String
    var size = 18.0, active = false
    let action: () -> Void
    init(_ g: Glyph, _ label: String, size: Double = 18, active: Bool = false, action: @escaping () -> Void) { glyph = g; self.label = label; self.size = size; self.active = active; self.action = action }
    var body: some View {
        Button { Haptics.tap(); action() } label: { Icon(glyph, size: size).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain).inked(active ? .accent : .ink).accessibilityLabel(label).accessibilityAddTraits(active ? .isSelected : [])
    }
}

extension Figure {
    /// The nearest silhouette that can hold a line of text.
    var forText: Figure {
        switch self {
        case .rect, .rounded, .capsule, .notched, .plaque, .ticket, .chamfer: self
        case .slant(let d): .slant(min(d, 10))
        case .hexagon, .octagon, .diamond, .shard, .star: .chamfer(12)
        case .leaf: .leaf
        default: .capsule
        }
    }
}

struct TextButton: View {
    let title: String
    var glyph: Glyph?
    var role = Role.normal, active = false, wide = false
    let action: () -> Void
    @Environment(\.world) private var w
    init(_ t: String, _ g: Glyph? = nil, role: Role = .normal, active: Bool = false, wide: Bool = false, action: @escaping () -> Void) { title = t; glyph = g; self.role = role; self.active = active; self.wide = wide; self.action = action }
    var body: some View {
        Button { Haptics.tap(); action() } label: { HStack(spacing: 7) { if let glyph { Icon(glyph, size: 15) }; Text(title).voice(.label).lineLimit(1).fixedSize(horizontal: title.count < 4, vertical: false) }.frame(maxWidth: wide ? .infinity : nil) }
            .buttonStyle(TextControlStyle(control: active ? w.nav.selected : role == .primary ? w.primary : role == .tile ? w.tile : w.button))
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct TextControlStyle: ButtonStyle {
    let control: Control
    @Environment(\.isEnabled) private var on
    @Environment(\.calm) private var calm
    func makeBody(configuration c: Configuration) -> some View {
        let p = c.isPressed, f = control.figure.forText
        c.label.foregroundStyle(control.press == .invert && p ? control.material.fill.average.color : control.ink.color)
            .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 44)
            .background { ZStack { SurfaceView(f, control.material, depth: p ? 0.8 : 0); if control.press == .invert, p { FigureShape(f).fill(control.ink.color) } } }
            .scaleEffect(p && !calm && control.press != .sink ? 0.96 : 1).offset(y: p && control.press == .sink ? 2 : 0)
            .opacity(on ? 1 : 0.4).animation(calm ? nil : .spring(duration: 0.25), value: p)
    }
}

/// Horizontal choice between a few options.
struct Chips<T: Hashable>: View {
    let options: [T], title: (T) -> String
    @Binding var selection: T
    @Environment(\.ground) private var ground
    init(_ o: [T], selection: Binding<T>, title: @escaping (T) -> String) { options = o; _selection = selection; self.title = title }
    var body: some View {
        ScrollViewReader { s in
            ScrollView(.horizontal) {
                HStack(spacing: 8) { ForEach(options, id: \.self) { o in TextButton(title(o), active: o == selection) { selection = o }.id(o) } }.padding(.horizontal, 2).padding(.vertical, 6)
            }.scrollIndicators(.hidden).scrollClipDisabled(ground == .scene).onAppear { s.scrollTo(selection) }
        }
    }
}

struct WorldToggle: View {
    let title: String
    var detail: String?
    @Binding var on: Bool
    @Environment(\.world) private var w
    init(_ t: String, _ d: String? = nil, on: Binding<Bool>) { title = t; detail = d; _on = on }
    var body: some View {
        Button { Haptics.tick(); on.toggle() } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) { Text(title).voice(.body).inked(); if let detail { Text(detail).voice(.caption).inked(.soft) } }.multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                ZStack(alignment: on ? .trailing : .leading) {
                    SurfaceView(w.slider.trackFigure == .wave ? .capsule : w.slider.trackFigure, Material(on ? w.slider.fill : w.slider.track.fill, edge: w.slider.track.edge ?? .solid(w.palette.line), 1)).frame(width: 50, height: 26)
                    SurfaceView(w.slider.thumb, w.slider.thumbMaterial).frame(width: min(w.slider.thumbSize, 26), height: 26).padding(.horizontal, 1)
                }.animation(.spring(duration: 0.3), value: on)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(on ? "On" : "Off").accessibilityAddTraits(.isToggle)
    }
}

/// The world's slider. Double-tap returns to the default; a slow drag away from the track is finer.
struct WorldSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var reset: Double?
    var centre: Double?
    /// Maps the value logarithmically, for frequencies and times.
    var log = false
    var step: Double?
    var format: (Double) -> String
    var showsText = true
    var editing: (Bool) -> Void
    @Environment(\.world) private var w
    @State private var start: Double?
    @State private var lastX = 0.0

    init(_ label: String, _ v: Binding<Double>, in r: ClosedRange<Double>, reset: Double? = nil, centre: Double? = nil, log: Bool = false, step: Double? = nil, showsText: Bool = true,
         format: @escaping (Double) -> String = { String(format: "%.0f%%", $0 * 100) }, editing: @escaping (Bool) -> Void = { _ in }) {
        self.label = label; _value = v; range = r; self.reset = reset; self.centre = centre; self.log = log; self.step = step; self.format = format; self.showsText = showsText; self.editing = editing
    }

    private func unit(_ v: Double) -> Double {
        let x = min(max(v, range.lowerBound), range.upperBound)
        return log ? Foundation.log(x / range.lowerBound) / Foundation.log(range.upperBound / range.lowerBound) : (x - range.lowerBound) / (range.upperBound - range.lowerBound)
    }
    private func real(_ u: Double) -> Double {
        let u = min(max(u, 0), 1)
        var v = log ? range.lowerBound * pow(range.upperBound / range.lowerBound, u) : range.lowerBound + u * (range.upperBound - range.lowerBound)
        if let step { v = (v / step).rounded() * step }
        if let c = centre, abs(unit(v) - unit(c)) < 0.012 { v = c }
        return v
    }

    var body: some View {
        let s = w.slider, h = max(44, s.thumbSize)
        VStack(alignment: .leading, spacing: 0) {
            if showsText { HStack { Text(label).voice(.label).inked(); Spacer(); Text(format(value)).voice(.numeral).inked(.soft) } }
            GeometryReader { g in
                let t = s.thumbSize, span = max(g.size.width - t, 1), x = unit(value) * span, zero = centre.map { unit($0) * span } ?? 0
                ZStack(alignment: .leading) {
                    SurfaceView(s.trackFigure, s.track).frame(height: s.trackHeight).padding(.horizontal, t / 2 - s.trackHeight / 2)
                    if s.segments > 0 { segments(span, zero, x).padding(.horizontal, t / 2) } else {
                        FigureShape(s.trackFigure == .wave ? .capsule : s.trackFigure).fill(s.fill.style).frame(width: max(abs(x - zero), s.trackHeight * 0.5), height: max(1.5, s.trackHeight - s.track.edgeWidth * (s.track.edge == nil ? 0 : 2))).offset(x: t / 2 + min(x, zero))
                    }
                    SurfaceView(s.thumb, s.thumbMaterial).frame(width: t, height: t).scaleEffect(start == nil ? 1 : 1.12).offset(x: x)
                }
                .frame(maxHeight: .infinity).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                    if start == nil {
                        editing(true); start = unit(value)
                        // A touch on the track jumps there; a touch on the thumb grabs it where it is.
                        if abs(d.startLocation.x - (x + t / 2)) > t { start = (d.startLocation.x - t / 2) / span }
                        lastX = d.location.x
                    }
                    let fine = abs(d.translation.height) > 60 ? 0.25 : 1
                    start! += (d.location.x - lastX) / span * fine; lastX = d.location.x
                    let v = real(start!)
                    if v != value { if v == centre || v == range.lowerBound || v == range.upperBound { Haptics.tick() }; value = v }
                }.onEnded { _ in start = nil; editing(false) })
                .simultaneousGesture(TapGesture(count: 2).onEnded { if let reset { Haptics.thud(); value = reset; editing(false) } })
            }.frame(height: h)
        }
        .animation(.easeOut(duration: 0.1), value: start == nil)
        .accessibilityElement().accessibilityLabel(label).accessibilityValue(format(value)).accessibilityIdentifier("slider-\(label)")
        .accessibilityAdjustableAction { d in editing(true); value = real(unit(value) + (d == .increment ? 0.05 : -0.05)); editing(false) }
        .accessibilityAction(named: "Reset") { if let reset { value = reset } }
    }

    private func segments(_ span: Double, _ zero: Double, _ x: Double) -> some View {
        Canvas { c, s in
            let n = w.slider.segments, u = s.width / Double(n), a = min(zero, x), b = max(zero, x)
            for i in 0..<n {
                let m = (Double(i) + 0.5) * u
                let r = CGRect(x: Double(i) * u + 1, y: 0, width: u - 2, height: s.height)
                c.fill(Path(r), with: m >= a && m <= b ? w.slider.fill.shading(in: CGRect(origin: .zero, size: s)) : .color(w.palette.line.color.opacity(0.5)))
            }
        }.frame(height: max(3, w.slider.trackHeight - 5)).allowsHitTesting(false)
    }
}
