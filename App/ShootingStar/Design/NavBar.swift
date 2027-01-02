import StarThemes
import SwiftUI

/// The world's way of getting around. Same five destinations everywhere, never the same object twice.
struct NavBar: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @Environment(\.calm) private var calm
    @State private var menu: String?
    @Namespace private var space

    var body: some View {
        switch w.nav.special {
        case .menuBar: menuBar
        case .startMenu: taskbar
        case .none: switch w.nav.place { case .leading: words; case .trailing: column; default: row }
        }
    }

    // MARK: Rows

    private var row: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(Section.allCases.enumerated()), id: \.element) { i, s in
                item(s).offset(y: lift(i)).frame(maxWidth: .infinity)
            }
        }
        .padding(w.nav.bar?.padding ?? 4)
        .padding(.top, w.nav.bar?.figure == .wave ? 6 : 0)
        .background {
            if let b = w.nav.bar {
                if w.nav.place == .docked { SurfaceView(b.figure, b.material).padding(.horizontal, b.figure == .wave || b.figure == .rect ? -2 : 6).ignoresSafeArea(edges: b.figure == .wave || b.figure == .rect ? .bottom : []) } else { SurfaceView(b.figure, b.material) }
            }
            if case .orbit = w.nav.arrange { OrbitLine() }
        }
        .padding(.horizontal, w.nav.place == .floating ? 18 : 0)
        .padding(.bottom, w.nav.place == .floating ? 4 : 0)
    }

    private func lift(_ i: Int) -> Double {
        let u = Double(i) - 2
        return switch w.nav.arrange { case .row: 0; case .arc(let a): abs(u) * abs(u) / 4 * a - a * 0.3; case .stagger(let a): i % 2 == 0 ? -a * 0.5 : a * 0.35; case .orbit: u * u * 5.5 - 8 }
    }

    private func item(_ s: Section) -> some View {
        let on = app.section == s, size = w.nav.size, label = w.nav.labels == .always || (w.nav.labels == .selected && on)
        return Button { Haptics.tap(); app.go(s) } label: {
            if w.nav.labels == .only {
                Text(s.title).voice(.label, size: 13).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: size)
                    .foregroundStyle((on ? w.nav.selected.ink : w.nav.item?.ink ?? w.palette.panelInk).color)
                    .background { face(on).padding(.horizontal, 2).offset(y: on && w.nav.selected.press == .sink ? 2 : 0) }
            } else {
                VStack(spacing: 3) {
                    let mark: RGBA? = w.nav.mark == .surface ? nil : on ? (w.nav.mark == .accent ? w.palette.accent : w.palette.ink) : w.palette.panelSoft
                    Icon(s.glyph, size: size * (mark == nil ? 0.4 : 0.54)).foregroundStyle((mark ?? (on ? w.nav.selected.ink : w.nav.item?.ink ?? barInk)).color)
                        .frame(width: size, height: mark == nil ? size : size * 0.72).background { if mark == nil { face(on) } }
                    if label { Text(s.title).voice(.caption, size: 11).fontWeight(mark != nil && on ? .bold : nil).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle((mark ?? (w.nav.bar == nil ? w.palette.ink : barInk)).color) }
                }
            }
        }
        .buttonStyle(NavPress(press: w.nav.selected.press)).accessibilityLabel(s.title).accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton).accessibilityIdentifier("nav-\(s.rawValue)")
    }
    /// Icon colour on the bar itself, chosen for contrast.
    private var barInk: RGBA {
        guard let b = w.nav.bar else { return w.palette.ink }
        let bg = b.material.fill.average.over(w.palette.backdrop)
        return [w.palette.panelInk, w.palette.ink, .white, .black].first { $0.contrast(with: bg) >= 4.5 } ?? w.palette.ink
    }
    @ViewBuilder private func face(_ on: Bool) -> some View {
        if on { SurfaceView(w.nav.selected.figure, w.nav.selected.material).matchedGeometryEffect(id: "sel", in: space, isSource: true) } else if let i = w.nav.item { SurfaceView(i.figure, i.material) }
    }

    // MARK: Words down the side

    private var words: some View {
        VStack(spacing: 0) {
            ForEach(Section.allCases) { s in
                let on = app.section == s
                Button { Haptics.tap(); app.go(s) } label: {
                    Text(s.title).voice(.label, size: 14).fixedSize().foregroundStyle((on ? w.nav.selected.ink : w.palette.ink).color).padding(.horizontal, 12).padding(.vertical, 6)
                        .background { if on { Rectangle().fill(w.nav.selected.material.fill.style).matchedGeometryEffect(id: "sel", in: space) } }
                        .rotationEffect(.degrees(-90)).frame(width: 44, height: 96)
                }.buttonStyle(.plain).accessibilityLabel(s.title).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("nav-\(s.rawValue)")
            }
        }.frame(maxHeight: .infinity).overlay(alignment: .trailing) { Rectangle().fill(w.palette.line.color).frame(width: 1) }
    }

    // MARK: Sculptures

    private var column: some View {
        let shapes: [Figure] = [.oval, .arch, .shard, .slant(12), .hexagon], widths = [50.0, 42, 52, 56, 46], heights = [42.0, 58, 50, 40, 52]
        return VStack(spacing: 15) {
            ForEach(Array(Section.allCases.enumerated()), id: \.element) { i, s in
                let on = app.section == s, c = on ? w.nav.selected : w.nav.item ?? w.button
                Button { Haptics.tap(); app.go(s) } label: {
                    VStack(spacing: 2) {
                        Icon(s.glyph, size: 20).foregroundStyle(c.ink.color).frame(width: widths[i], height: heights[i]).background { SurfaceView(on ? c.figure : shapes[i], c.material) }
                            .rotationEffect(.degrees([-6, 3, -3, 7, -5][i])).scaleEffect(on ? 1.18 : 1)
                        if on { Text(s.title).voice(.caption, size: 10).foregroundStyle(w.palette.ink.color) }
                    }
                }.buttonStyle(NavPress(press: .tilt)).offset(x: i % 2 == 0 ? 2 : -7).accessibilityLabel(s.title).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("nav-\(s.rawValue)")
            }
        }.padding(.trailing, 6).frame(width: 66).frame(maxHeight: .infinity)
    }

    // MARK: Desktop worlds

    private var taskbar: some View {
        let xp = w.id == .bliss
        return HStack(spacing: 4) {
            Button { Haptics.tap(); withAnimation(w.animation(calm: calm)) { menu = menu == nil ? "start" : nil } } label: {
                if xp {
                    HStack(spacing: 5) { Flag(size: 17); Text("start").font(.custom("Trebuchet MS", size: 20).italic().bold()).shadow(color: .black.opacity(0.6), radius: 1, x: 1, y: 1) }.foregroundStyle(.white).padding(.leading, 9).padding(.trailing, 15).frame(height: w.nav.size)
                        .background(UnevenRoundedRectangle(bottomTrailingRadius: 12, topTrailingRadius: 12).fill(LinearGradient(colors: [RGBA(0x62b94e).color, RGBA(0x379a2c).color, RGBA(0x2b7f20).color], startPoint: .top, endPoint: .bottom)))
                } else {
                    ZStack { Circle().fill(RadialGradient(colors: [RGBA(0xd8f4ff).color, RGBA(0x3b93d6).color, RGBA(0x0b3a73).color], center: UnitPoint(x: 0.4, y: 0.25), startRadius: 0, endRadius: 26)); Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1); Flag(size: 20) }.frame(width: 46, height: 46).padding(.leading, 4)
                }
            }.buttonStyle(.plain).accessibilityLabel("Start menu").accessibilityIdentifier("nav-start")
            ForEach(Section.allCases) { s in
                let on = app.section == s, c = on ? w.nav.selected : w.nav.item ?? w.nav.selected
                Button { Haptics.tap(); menu = nil; app.go(s) } label: {
                    HStack(spacing: 4) { Icon(s.glyph, size: xp ? 15 : 20); if on, xp { Text(s.title).voice(.caption, size: 11).lineLimit(1).minimumScaleFactor(0.6) } }.foregroundStyle(c.ink.color).frame(maxWidth: .infinity).frame(height: w.nav.size - (xp ? 8 : 4)).background { SurfaceView(c.figure, c.material) }
                }.buttonStyle(.plain).accessibilityLabel(s.title).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("nav-\(s.rawValue)")
            }
            TimelineView(.everyMinute) { t in
                Text(t.date, format: .dateTime.hour().minute()).voice(.caption, size: 11).foregroundStyle(.white).lineLimit(1).fixedSize().padding(.horizontal, 7).frame(height: w.nav.size)
                    .background { if xp { LinearGradient(colors: [RGBA(0x19b9f0).color, RGBA(0x0e8fe0).color], startPoint: .top, endPoint: .bottom) } }
            }.accessibilityHidden(true)
        }
        .frame(height: w.nav.size + (xp ? 0 : 6))
        .background { if let b = w.nav.bar { SurfaceView(b.figure, b.material).ignoresSafeArea(edges: .bottom) } }
        .background { catcher }
        .overlay(alignment: .bottomLeading) { if menu != nil { StartMenu { withAnimation { menu = nil } }.offset(y: -w.nav.size - 6).transition(.move(edge: .bottom).combined(with: .opacity)) } }
    }

    private var menuBar: some View {
        HStack(spacing: 0) {
            ForEach(["✦", "File", "View", "Sound", "Special"], id: \.self) { m in
                Button { Haptics.tap(); menu = menu == m ? nil : m } label: {
                    Text(m).voice(.label, size: 15).fixedSize().padding(.horizontal, 11).frame(height: w.nav.size).foregroundStyle(menu == m ? .white : .black).background(menu == m ? .black : .clear)
                }.buttonStyle(.plain).frame(minHeight: 44).accessibilityLabel(m == "✦" ? "Shooting Star menu" : "\(m) menu").accessibilityIdentifier("menu-\(m)")
                .overlay(alignment: .topLeading) { if menu == m { dropdown(m).offset(y: 37) } }
                .zIndex(menu == m ? 2 : 0)
            }
            Spacer()
            Text(app.section.title).voice(.label, size: 13).foregroundStyle(.black).padding(.trailing, 10)
        }
        .frame(height: 44).background { Color.white.ignoresSafeArea(edges: .top) }.background { catcher }.overlay(alignment: .bottom) { Rectangle().fill(.black).frame(height: 1.5) }
        .zIndex(10)
    }

    /// While a menu is open, a tap anywhere else closes it.
    @ViewBuilder private var catcher: some View {
        if menu != nil { Color.black.opacity(0.001).frame(width: 2000, height: 3000).onTapGesture { withAnimation(w.animation(calm: calm)) { menu = nil } }.accessibilityLabel("Close menu").accessibilityAddTraits(.isButton) }
    }

    private func dropdown(_ m: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            switch m {
            case "✦": line("About Shooting Star…") { app.open(.about, in: .home) }; rule; line("Themes") { app.go(.worlds) }; line("Settings…") { app.open(.settings, in: .home) }
            case "File": line("Import…") { app.chooseFiles() }; line("Import Folder…") { app.chooseFiles(folders: true) }; line("New Playlist…") { app.sheet = .create(.playlist, parent: nil, tracks: []) }; line("New Folder…") { app.sheet = .create(.folder, parent: nil, tracks: []) }; line("New Project…") { app.sheet = .create(.project, parent: nil, tracks: []) }; rule; line("Find…") { app.open(.search, in: .library) }
            case "View": ForEach(Section.allCases) { s in line(s.title, checked: s == app.section) { app.go(s) } }
            case "Sound": ForEach(StudioTab.allCases) { t in line(t.title) { app.studioTab = t; app.go(.studio) } }
            default: line("Listening Stats") { app.open(.stats, in: .library) }; line("Find Duplicates") { app.open(.duplicates, in: .library) }; line("Storage") { app.open(.storage, in: .library) }; rule; line("Empty Trash…") { app.open(.trash, in: .library) }
            }
        }
        .frame(width: 210).padding(.vertical, 3).background(.white).border(.black, width: 1.5).background(Color.black.offset(x: 2, y: 2))
    }
    private func line(_ t: String, checked: Bool = false, _ f: @escaping () -> Void) -> some View {
        Button { menu = nil; f() } label: { HStack { Text(checked ? "✓" : " ").frame(width: 14); Text(t); Spacer() }.voice(.label, size: 15).padding(.horizontal, 8).frame(height: 40).contentShape(Rectangle()) }
            .buttonStyle(InvertRow()).accessibilityLabel(t).accessibilityAddTraits(checked ? .isSelected : []).accessibilityIdentifier("nav-\(t.lowercased())")
    }
    private var rule: some View { Rectangle().fill(.black.opacity(0.5)).frame(height: 1).padding(.vertical, 3) }
}

struct InvertRow: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.foregroundStyle(c.isPressed ? .white : .black).background(c.isPressed ? .black : .white) } }

private struct NavPress: ButtonStyle {
    let press: Press
    @Environment(\.calm) private var calm
    func makeBody(configuration c: Configuration) -> some View {
        let p = c.isPressed && !calm
        c.label.scaleEffect(p && press != .sink && press != .dim ? 0.88 : 1).offset(y: p && press == .sink ? 3 : 0).rotationEffect(.degrees(p && press == .tilt ? -8 : 0)).opacity(c.isPressed && press == .dim ? 0.6 : 1)
            .contentShape(Rectangle()).animation(.spring(duration: 0.3, bounce: 0.4), value: c.isPressed)
    }
}

/// A dotted path the planets sit on.
private struct OrbitLine: View {
    @Environment(\.world) private var w
    var body: some View {
        Canvas { c, s in
            var p = Path(); p.move(to: CGPoint(x: 0, y: s.height * 0.5)); p.addQuadCurve(to: CGPoint(x: s.width, y: s.height * 0.5), control: CGPoint(x: s.width / 2, y: -s.height * 0.05))
            c.stroke(p, with: .color(w.palette.second.alpha(0.5).color), style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
        }.allowsHitTesting(false)
    }
}

/// Four coloured panes of our own: a little kite, not anybody's logo.
private struct Flag: View {
    let size: Double
    var body: some View {
        Canvas { c, s in
            for (i, h) in [UInt32(0xf2654a), 0x7cc142, 0x4ea6ee, 0xffc83d].enumerated() {
                var g = c; g.translateBy(x: s.width / 2, y: s.height / 2); g.rotate(by: .degrees(Double(i) * 90 + 45)); g.fill(Path(Figure.leaf.path(x: 1, y: 1, w: s.width * 0.42, h: s.height * 0.42)), with: .color(RGBA(h).color))
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

private struct StartMenu: View {
    let close: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        let xp = w.id == .bliss
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Group { if let t = app.player.current { ArtworkView(name: t.artwork, seed: t.title, look: .row) } else { GeneratedCover(seed: "star", glyph: .song, big: false) } }.frame(width: 44, height: 44)
                VStack(alignment: .leading) { Text(app.player.current?.title ?? "Shooting Star").voice(.heading).lineLimit(1); Text(app.player.current?.displayArtist ?? Format.count(app.library.snapshot.songs.count, "song")).voice(.caption).lineLimit(1) }
                Spacer()
            }.foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 2, x: 1, y: 1).padding(10).background(LinearGradient(colors: xp ? [RGBA(0x1868ce).color, RGBA(0x3f8cf3).color, RGBA(0x1b55c4).color] : [RGBA(0x2f6ca8, 0.9).color, RGBA(0x123e6e, 0.95).color], startPoint: .top, endPoint: .bottom))
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) { link("Import Music", .importFile) { app.chooseFiles() }; link("Equalizer", .eq) { app.studioTab = .sound; app.go(.studio) }; link("Record", .mic) { app.go(.record) }; link("Worlds", .worlds) { app.go(.worlds) }; link("Search", .search) { app.open(.search, in: .library) } }.frame(maxWidth: .infinity).background(.white)
                VStack(spacing: 0) { link("My Songs", .song) { app.open(.songs, in: .library) }; link("My Albums", .album) { app.open(.albums, in: .library) }; link("My Folders", .folder) { app.open(.containers(.folder), in: .library) }; link("Playlists", .playlist) { app.open(.containers(.playlist), in: .library) }; link("Settings", .settings) { app.open(.settings, in: .home) } }.frame(maxWidth: .infinity).background(RGBA(xp ? 0xd3e5fa : 0xdcebf8).color)
            }
        }
        .frame(width: 318).clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)).overlay(UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8).strokeBorder(RGBA(xp ? 0x0a3fc0 : 0x9fd0f2).color, lineWidth: 2)).shadow(color: .black.opacity(0.4), radius: 10, x: 3, y: 3)
    }
    private func link(_ t: String, _ g: Glyph, _ f: @escaping () -> Void) -> some View {
        Button { close(); f() } label: { HStack(spacing: 9) { Icon(g, size: 17).foregroundStyle(w.palette.accent.color).frame(width: 24); Text(t).voice(.label, size: 13).foregroundStyle(.black).lineLimit(1).minimumScaleFactor(0.7); Spacer() }.padding(.horizontal, 9).frame(height: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}
