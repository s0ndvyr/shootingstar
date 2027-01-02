import StarThemes
import SwiftUI

/// The three styles of the app. The 24 worlds are one step further in.
struct AppearanceScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        Page("Themes", subtitle: "Three looks for the whole app") {
            ForEach(World.styles(accent: app.settings.accent), id: \.id) { x in
                StyleCard(style: x, chosen: x.id == w.id) { Haptics.thud(); app.enter(x.id) }
                if x.id == .vivid { AccentPicker() }
            }
            LinkRow("Theme Worlds", .worlds, detail: w.id.isStyle ? "24" : w.name) { app.open(.worlds) }.modifier(RowSurface(index: 0, count: 1)).accessibilityIdentifier("open-worlds")
            PanelView("Make it yours", glyph: .settings) { LookSettings() }
        }
    }
}

private struct StyleCard: View {
    let style: World, chosen: Bool, choose: () -> Void
    @Environment(\.world) private var w
    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 10) {
                StyleMock(style: style).frame(height: 196).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(chosen ? w.palette.accent.color : w.palette.line.color, lineWidth: chosen ? 3 : 1) }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) { Text(style.name).voice(.heading).inked(); Text(style.tagline).voice(.caption).inked(.soft) }.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    ZStack { Circle().strokeBorder(w.soft(.scene), lineWidth: 1.5); if chosen { Circle().fill(w.palette.accent.color); Icon(.check, size: 11).foregroundStyle(w.palette.accentInk.color) } }.frame(width: 26, height: 26)
                }
            }.contentShape(Rectangle())
        }
        .buttonStyle(CardPress()).accessibilityElement(children: .ignore).accessibilityLabel(style.name).accessibilityHint(style.tagline).accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("world-\(style.id.rawValue)")
    }
}

/// The app in small, built from the style's own parts.
private struct StyleMock: View {
    let style: World
    var body: some View {
        let s = style
        ZStack {
            ScenePostcard(world: s)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Text("Library").font(s.type.display.font(22)).tracking(s.type.display.tracking).foregroundStyle(s.palette.ink.color); Spacer()
                    Text("Songs").font(s.type.body.font(12)).foregroundStyle(s.nav.selected.ink.color).padding(.horizontal, 11).padding(.vertical, 6).background { SurfaceView(s.nav.selected.figure.forText, s.nav.selected.material) }
                }
                HStack(spacing: 11) { ForEach(["Night Bus", "Tidal", "Hours", "Ferris"], id: \.self) { GeneratedCover(seed: $0, glyph: .song, big: false).frame(width: 66, height: 66).clipShape(FigureShape(small(s.frame.figure))) }; Spacer(minLength: 0) }
                HStack(spacing: 12) {
                    Icon(.play, size: 14).foregroundStyle(s.primary.ink.color).frame(width: 38, height: 38).background { SurfaceView(s.primary.figure, s.primary.material) }
                    wave.frame(height: 26)
                    Text("3:24").font(s.type.numeral.font(12)).foregroundStyle(s.palette.panelSoft.color)
                }.padding(9).background { SurfaceView(small(s.panel.figure), s.panel.material) }
            }.padding(16)
        }.environment(\.world, s)
    }
    private func small(_ f: Figure) -> Figure { if case .rounded(let r) = f { return .rounded(min(r, 14)) }; return f }
    private var wave: some View {
        Canvas { c, s in
            let r = CGRect(origin: .zero, size: s), x = s.width * 0.4
            if style.wave.kind == .track {
                c.fill(Path(roundedRect: CGRect(x: 0, y: s.height / 2 - 2, width: s.width, height: 4), cornerRadius: 2), with: .color(style.wave.rest.color))
                c.fill(Path(roundedRect: CGRect(x: 0, y: s.height / 2 - 2, width: x, height: 4), cornerRadius: 2), with: style.slider.fill.shading(in: r)); c.fill(Path(ellipseIn: CGRect(x: x - 6, y: s.height / 2 - 6, width: 12, height: 12)), with: .color(style.palette.ink.color))
            } else {
                let u = style.wave.width + style.wave.gap, n = Int(s.width / u)
                for i in 0..<n { let k = 0.25 + 0.7 * abs(sin(Double(i) * 0.37) * cos(Double(i) * 0.13)), at = Double(i) * u; c.fill(Path(roundedRect: CGRect(x: at, y: s.height * (1 - k) / 2, width: style.wave.width, height: s.height * k), cornerRadius: style.wave.width / 2), with: at < x ? style.wave.played.shading(in: r) : .color(style.wave.rest.color)) }
            }
        }
    }
}

private struct AccentPicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        let now = app.settings.accent
        HStack(spacing: 0) {
            ForEach(Accent.allCases) { a in
                Button { Haptics.tick(); app.wear(a) } label: {
                    Circle().fill(LinearGradient(colors: [a.color.color, a.partner.color], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 27, height: 27)
                        .overlay { if a == now { Circle().strokeBorder(w.palette.ink.color, lineWidth: 2).padding(-5) } }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Vivid in \(a.rawValue)").accessibilityAddTraits(a == now ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("accent-\(a.rawValue)")
            }
        }.padding(.top, -6).padding(.bottom, 4)
    }
}
