import StarThemes
import SwiftUI

/// Small repeating pictures, drawn once per kind.
@MainActor
enum TextureTile {
    private static var made: [Texture: Image] = [:]
    static func image(_ t: Texture) -> Image? {
        guard t != .none else { return nil }
        if let i = made[t] { return i }
        let n = 96.0
        let u = UIGraphicsImageRenderer(size: CGSize(width: n, height: n), format: { let f = UIGraphicsImageRendererFormat(); f.opaque = false; f.scale = 2; return f }()).image { c in
            let g = c.cgContext; var d = Dice(UInt64(t.rawValue.utf8.reduce(7) { $0 &* 31 &+ UInt64($1) }))
            func ink(_ w: Double, _ a: Double) { g.setFillColor(gray: w, alpha: a) }
            func dot(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { g.fill(CGRect(x: x, y: y, width: w, height: h)) }
            switch t {
            case .none: break
            case .grain: for _ in 0..<900 { ink(d.next() < 0.5 ? 0 : 1, d(0.02, 0.11)); dot(d(0, n), d(0, n), 1, 1) }
            case .paper: for _ in 0..<260 { ink(0.25, d(0.02, 0.06)); dot(d(0, n), d(0, n), d(1, 5), 0.6) }; for _ in 0..<300 { ink(1, d(0.05, 0.16)); dot(d(0, n), d(0, n), 1, 1) }
            case .scanlines: for y in stride(from: 0, to: n, by: 3) { ink(0, 0.26); dot(0, y, n, 1) }
            case .brushed: for y in stride(from: 0, to: n, by: 0.5) { ink(d.next() < 0.5 ? 0 : 1, d(0.01, 0.09)); dot(0, y, n, 0.5) }
            case .dither: ink(0, 1); for y in stride(from: 0, to: n, by: 2) { for x in stride(from: y.truncatingRemainder(dividingBy: 4) == 0 ? 0 : 2, to: n, by: 4) { dot(x, y, 1, 1) } }
            case .linen: for i in stride(from: 0, to: n, by: 2) { ink(0.2, d(0.02, 0.07)); dot(0, i, n, 0.7); ink(1, d(0.04, 0.14)); dot(i, 0, 0.7, n) }
            case .frost:
                g.setStrokeColor(gray: 1, alpha: 0.5); g.setLineWidth(0.5)
                for _ in 0..<26 { let x = d(0, n), y = d(0, n), a = d(0, .pi), l = d(3, 12); g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + cos(a) * l, y: y + sin(a) * l)) }
                g.strokePath(); for _ in 0..<200 { ink(1, d(0.1, 0.5)); dot(d(0, n), d(0, n), 1, 1) }
            case .pinstripe: for x in stride(from: 0, to: n, by: 6) { ink(1, 0.16); dot(x, 0, 1, n) }
            case .bark: for _ in 0..<150 { ink(d.next() < 0.6 ? 0 : 0.8, d(0.03, 0.14)); dot(d(0, n), d(0, n), d(8, 44), d(0.5, 1.4)) }
            case .halftone: ink(0, 0.13); for y in 0..<12 { for x in 0..<12 { g.fillEllipse(in: CGRect(x: Double(x) * 8 + (y % 2 == 0 ? 0 : 4), y: Double(y) * 8, width: 2.6, height: 2.6)) } }
            case .carpet: for _ in 0..<2200 { ink(d.next() < 0.55 ? 0.12 : 0.95, d(0.03, 0.12)); dot(d(0, n), d(0, n), d(0.6, 2), d(0.6, 2)) }
            }
        }
        let i = Image(uiImage: u); made[t] = i; return i
    }
}

/// Paints a material in a shape: fill, texture, light and edge.
struct SurfaceView: View {
    let figure: Figure, material: Material
    /// 0 at rest, 1 fully pressed; shifts shadow and light.
    var depth = 0.0
    @Environment(\.world) private var world
    @Environment(\.accessibilityReduceTransparency) private var opaque

    init(_ f: Figure, _ m: Material, depth: Double = 0) { figure = f; material = m; self.depth = depth }

    var body: some View {
        let shape = FigureShape(figure)
        ZStack { if !Lab.off.contains("surface") {
            if let s = material.shadow, depth == 0 {
                Shade(figure: figure, color: s.color, sigma: s.radius * 0.5, x: s.x, y: s.y, hollow: material.fill.average.a < 0.98)
            } else if let s = material.shadow {
                // The shadow is cut out beneath translucent surfaces so they stay clear.
                shape.fill(s.color.color).blur(radius: s.radius * 0.5 * (1 - depth * 0.6)).offset(x: s.x * (1 - depth), y: s.y * (1 - depth))
                    .mask { Rectangle().padding(-80).overlay { if material.fill.average.a < 0.98 { shape.fill(.black).blendMode(.destinationOut) } }.compositingGroup() }
            }
            if opaque, material.fill.average.a > 0.02, material.fill.average.a < 0.99 { shape.fill(world.palette.backdrop.color) }
            else if material.blur, !Lab.off.contains("blur") { shape.fill(.ultraThinMaterial).environment(\.colorScheme, world.scheme) }
            shape.fill(material.fill.style)
            if let t = TextureTile.image(material.texture) { shape.fill(ImagePaint(image: t, scale: 0.5)) }
            gloss(shape)
            if let e = material.edge { shape.strokeBorder(e.style, lineWidth: material.edgeWidth) }
            if depth > 0 { shape.fill(.black.opacity(0.12 * depth)) } }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func gloss(_ shape: FigureShape) -> some View {
        switch material.gloss {
        case .none: EmptyView()
        case .top(let a):
            GeometryReader { g in
                // Filled where the glint and the surface overlap, which needs no mask.
                let s = g.size, top = -min(s.height * 0.09, 14), tall = min(s.height * 0.56, 90), h = max(s.height, 1)
                GlintShape(figure: figure, inset: max(1, material.edgeWidth), glint: CGRect(x: -s.width * 0.02, y: top, width: s.width * 1.04, height: tall))
                    .fill(LinearGradient(colors: [.white.opacity(a), .white.opacity(a * 0.12)], startPoint: UnitPoint(x: 0.5, y: top / h), endPoint: UnitPoint(x: 0.5, y: (top + tall) / h)))
            }
        case .half(let a):
            FigureShape(figure, inset: material.edgeWidth).fill(LinearGradient(stops: [.init(color: .white.opacity(a), location: 0), .init(color: .white.opacity(a), location: 0.5), .init(color: .white.opacity(0), location: 0.5), .init(color: .white.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom))
        case .diagonal(let a):
            shape.fill(LinearGradient(stops: [.init(color: .white.opacity(a), location: 0), .init(color: .white.opacity(a * 0.25), location: 0.38), .init(color: .clear, location: 0.385), .init(color: .clear, location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing))
        case .edge(let a):
            FigureShape(figure, inset: material.edgeWidth + 0.5).strokeBorder(LinearGradient(colors: [.white.opacity(a), .clear], startPoint: .top, endPoint: .center), lineWidth: 1.5)
        }
    }
}

/// The part of an elliptical glint that falls on a surface.
private struct GlintShape: Shape {
    let figure: Figure, inset: Double, glint: CGRect
    func path(in r: CGRect) -> Path { FigureShape(figure, inset: inset).path(in: r).intersection(Path(ellipseIn: glint)) }
}

/// A themed container with an optional title bar in the world's own style.
struct PanelView<Content: View>: View {
    var title: String?
    var glyph: Glyph?
    var padded = true
    var onClose: (() -> Void)?
    @ViewBuilder var content: Content
    @Environment(\.world) private var w

    init(_ title: String? = nil, glyph: Glyph? = nil, padded: Bool = true, onClose: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title; self.glyph = glyph; self.padded = padded; self.onClose = onClose; self.content = content()
    }

    private var inset: EdgeInsets {
        let p = w.panel.padding
        switch w.panel.figure {
        case .wave: return EdgeInsets(top: p + 4, leading: p, bottom: p - 2, trailing: p)
        case .slant(let s): return EdgeInsets(top: p - 4, leading: p + s * 0.7, bottom: p - 4, trailing: p + s * 0.7)
        default: return EdgeInsets(top: p, leading: p, bottom: p, trailing: p)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title { TitleBarView(title: title, glyph: glyph, onClose: onClose) }
            content.padding(padded ? inset : EdgeInsets()).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background { SurfaceView(w.panel.figure, w.panel.material) }
        .clipShape(clip)
        .environment(\.ground, .panel)
    }
    /// Keeps edge-to-edge rows inside the silhouette without cutting off the shadow.
    private var clip: AnyShape { padded ? AnyShape(Rectangle().inset(by: -60)) : AnyShape(Rectangle().inset(by: -60)) }
}

struct TitleBarView: View {
    let title: String
    var glyph: Glyph?
    var onClose: (() -> Void)?
    @Environment(\.world) private var w

    /// A slanted edge is furthest in at the top, where the title sits.
    private var lean: Double { if case .slant(let s) = w.panel.figure { return s * 0.7 }; return 0 }

    var body: some View {
        Group {
            switch w.panel.title {
            case .none:
                label(w.palette.panelInk.color).padding(.horizontal, w.panel.padding + lean).padding(.top, w.panel.padding)
            case .luna:
                HStack(spacing: 6) { label(.white).shadow(color: .black.opacity(0.5), radius: 1, x: 1, y: 1); Spacer(); captionButtons }
                    .padding(.horizontal, 9).padding(.vertical, 7)
                    .background(UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8).fill(LinearGradient(stops: [.init(color: RGBA(0x3c8cf5).color, location: 0), .init(color: RGBA(0x0a5be8).color, location: 0.15), .init(color: RGBA(0x0650d8).color, location: 0.8), .init(color: RGBA(0x0340b8).color, location: 1)], startPoint: .top, endPoint: .bottom)))
            case .aero:
                HStack(spacing: 6) { label(RGBA(0x0a2440).color).shadow(color: .white, radius: 5).shadow(color: .white, radius: 3); Spacer(); captionButtons }
                    .padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 6)
                    .background(LinearGradient(colors: [RGBA(0xd9efff).color, RGBA(0xa5cfee).color], startPoint: .top, endPoint: .bottom).clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)))
            case .system:
                ZStack {
                    VStack(spacing: 2) { ForEach(0..<6, id: \.self) { _ in Rectangle().fill(.black).frame(height: 1) } }.padding(.horizontal, 3)
                    HStack { closeBox; Spacer() }.padding(.leading, 9)
                    label(.black).padding(.horizontal, 7).background(.white)
                }.frame(minHeight: 24).overlay(alignment: .bottom) { Rectangle().fill(.black).frame(height: 1.5) }.padding(1.5)
            case .tape:
                label(w.palette.panelInk.color).padding(.horizontal, 16).padding(.vertical, 6)
                    .background(w.palette.accent.alpha(0.2).color).rotationEffect(.degrees(w.id == .analogDreams ? 0 : -1.5)).padding(.leading, 12).padding(.top, 10)
            case .engraved:
                HStack(spacing: 10) { rule; label(w.palette.panelInk.color).fixedSize(horizontal: false, vertical: true).layoutPriority(1); rule }.padding(.horizontal, w.panel.padding + 4).padding(.top, w.panel.padding)
            case .led:
                HStack(spacing: 8) { Circle().fill(RGBA(0x3cf0c8).color).frame(width: 7, height: 7).shadow(color: RGBA(0x3cf0c8).color, radius: 4); label(w.palette.panelInk.color); Spacer(); HStack(spacing: 3) { ForEach(0..<4, id: \.self) { _ in Capsule().fill(w.palette.line.color).frame(width: 3, height: 10) } } }
                    .padding(.horizontal, w.panel.padding + 2).padding(.top, 12)
            case .label:
                label(.white).padding(.horizontal, 9).padding(.vertical, 4).background(RoundedRectangle(cornerRadius: 3).fill(RGBA(0x22282c).color)).padding(.leading, w.panel.padding).padding(.top, w.panel.padding)
            case .ribbon:
                label(w.palette.accentInk.color).padding(.leading, 18).padding(.trailing, 26).padding(.vertical, 7)
                    .background(RibbonShape().fill(w.palette.accent.color)).padding(.leading, -7).padding(.top, 12)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }

    private func label(_ c: Color) -> some View {
        HStack(spacing: 7) { if let glyph { Icon(glyph, size: 15) }; Text(title).voice(.heading).lineLimit(1).minimumScaleFactor(0.7) }.foregroundStyle(c)
    }
    private var rule: some View { Rectangle().fill(w.palette.line.color).frame(height: 1) }
    private var closeBox: some View { Button { onClose?() } label: { Rectangle().fill(.white).frame(width: 12, height: 12).border(.black, width: 1.5).padding(2).background(.white) }.buttonStyle(.plain).disabled(onClose == nil).accessibilityHidden(onClose == nil).accessibilityLabel("Close") }
    private var captionButtons: some View {
        HStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { i in box(RGBA(w.id == .bliss ? 0x3a76e8 : 0xcfe6f7).color, i == 0 ? "minus" : "square", w.id == .bliss ? .white : RGBA(0x24506f).color) }.accessibilityHidden(true)
            Button { onClose?() } label: { box(RGBA(0xd9482b).color, "xmark", .white) }.buttonStyle(.plain).disabled(onClose == nil).accessibilityHidden(onClose == nil).accessibilityLabel("Close")
        }
    }
    private func box(_ c: Color, _ s: String, _ i: Color) -> some View {
        Image(systemName: s).font(.system(size: 9, weight: .black)).foregroundStyle(i).frame(width: 20, height: 18).background(RoundedRectangle(cornerRadius: 3).fill(c.gradient)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.75), lineWidth: 1))
    }
}

private struct RibbonShape: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: .init(x: r.minX, y: r.minY)); p.addLine(to: .init(x: r.maxX, y: r.minY)); p.addLine(to: .init(x: r.maxX - 11, y: r.midY)); p.addLine(to: .init(x: r.maxX, y: r.maxY)); p.addLine(to: .init(x: r.minX, y: r.maxY)); p.closeSubpath()
        }
    }
}
