import StarLibrary
import StarThemes
import SwiftUI

struct HomeShelf: Identifiable { var id: String { title }; var title: String; var glyph: Glyph; var cards: [Card]; var route: Route; var section = Section.library }

/// One set of music, thirteen ways of laying it out. Each world picks the arrangement that suits its space.
struct HomeScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @State private var turn = 0.0
    @State private var turnStart = 0.0

    private var shelves: [HomeShelf] {
        let s = app.library.shelves, snap = app.library.snapshot
        func songs(_ t: [Track], _ n: Int = 14) -> [Card] { let l = Array(t.prefix(n)); return l.indices.map { Card(l[$0], in: l, $0) } }
        func boxes(_ k: ContainerKind) -> [Card] { snap.containers.filter { $0.kind == k && $0.parentID == nil }.prefix(12).map { Card($0, snap) } }
        return [
            HomeShelf(title: "Recently Added", glyph: .importFile, cards: songs(s.added), route: .added),
            HomeShelf(title: "Recently Played", glyph: .history, cards: songs(s.played), route: .history),
            HomeShelf(title: "Albums", glyph: .album, cards: s.albums.sorted { $0.addedAt > $1.addedAt }.prefix(12).map { Card($0) }, route: .albums),
            HomeShelf(title: "Favorites", glyph: .favorite, cards: songs(s.favorites), route: .favorites),
            HomeShelf(title: "Projects", glyph: .project, cards: boxes(.project), route: .containers(.project)),
            HomeShelf(title: "Playlists", glyph: .playlist, cards: boxes(.playlist), route: .containers(.playlist)),
            HomeShelf(title: "Folders", glyph: .folder, cards: boxes(.folder), route: .containers(.folder)),
            HomeShelf(title: "Recordings", glyph: .mic, cards: songs(s.recordings), route: .recordings),
        ].filter { !$0.cards.isEmpty }
    }

    var body: some View {
        Page(greeting, subtitle: app.library.snapshot.songs.isEmpty ? nil : Format.count(app.library.snapshot.songs.count, "song"), actions: {
            GlyphButton(.search, "Search", size: 40) { app.open(.search) }
            Menu {
                Button { app.chooseFiles() } label: { Label("Import Music", systemImage: "square.and.arrow.down") }
                Button { app.chooseFiles(folders: true) } label: { Label("Import Folder", systemImage: "folder.badge.plus") }
                Button { app.go(.record) } label: { Label("New Recording", systemImage: "mic") }
                Button { app.sheet = .create(.playlist, parent: nil, tracks: []) } label: { Label("New Playlist", systemImage: "music.note.list") }
                Button { app.sheet = .create(.project, parent: nil, tracks: []) } label: { Label("New Project", systemImage: "shippingbox") }
                Divider()
                Button { app.open(.stats) } label: { Label("Listening Stats", systemImage: "chart.bar") }
                Button { app.open(.settings) } label: { Label("Settings", systemImage: "gearshape") }
            } label: { Icon(.more, size: 16).foregroundStyle(w.button.ink.color).frame(width: 40, height: 40).background { SurfaceView(w.button.figure, w.button.material) }.frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("More").accessibilityIdentifier("home-more")
        }) {
            if !app.library.loaded { ProgressView().frame(maxWidth: .infinity, minHeight: 200) } else if app.library.snapshot.songs.isEmpty {
                EmptyState(.importFile, "Your music goes here", "Import songs, albums or whole folders from Files. Everything is copied to this iPhone and stays private.", action: ("Import Music", { app.chooseFiles() }))
                EmptyState(.mic, "Or make some", "Record an idea and it lands in your library.", action: ("Open Recorder", { app.go(.record) }))
            } else { layout(shelves) }
        }
    }

    private var greeting: String {
        switch w.id {
        case .macintosh: return "Shooting Star"
        case .liminal: return "You’re still here"
        case .surrealism: return "Not a Library"
        default:
            let h = Calendar.current.component(.hour, from: Date())
            return h < 5 ? "Up Late" : h < 12 ? "Good Morning" : h < 18 ? "Good Afternoon" : "Good Evening"
        }
    }

    @ViewBuilder private func layout(_ s: [HomeShelf]) -> some View {
        switch w.home {
        case .shelves: ForEach(s) { shelf($0, width: 138) }
        case .windows: windows(s)
        case .bento: bento(s)
        case .gallery: gallery(s)
        case .journal: journal(s)
        case .orbit: orbit(s)
        case .ledger: ledger(s)
        case .scatter: scatter(s)
        case .console: console(s)
        case .terrace: terrace(s)
        case .desk: desk(s)
        case .showcase: showcase(s)
        case .tiles: tiles(s)
        }
    }

    private func open(_ s: HomeShelf) { app.open(s.route) }
    private func heading(_ s: HomeShelf) -> some View {
        Button { Haptics.tap(); open(s) } label: { HStack(spacing: 8) { Icon(s.glyph, size: 17).inked(.accent); Text(s.title).voice(.heading).inked(); Icon(.back, size: 11).inked(.soft).rotationEffect(.degrees(180)); Spacer() }.frame(minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(s.title).accessibilityHint("Shows all").accessibilityAddTraits(.isHeader)
    }
    private func strip(_ cards: [Card], width: Double) -> some View {
        ScrollView(.horizontal) { LazyHStack(alignment: .top, spacing: 16) { ForEach(Array(cards.enumerated()), id: \.element.id) { i, c in CardView(card: c, width: width, index: i) } }.padding(.vertical, 8).padding(.horizontal, 2) }.scrollIndicators(.hidden).scrollClipDisabled()
    }
    private func shelf(_ s: HomeShelf, width: Double) -> some View { VStack(alignment: .leading, spacing: 2) { heading(s); strip(s.cards, width: w.card == .spine ? width * 1.6 : width) } }

    // Overlapping windows, each a real place.
    private func windows(_ s: [HomeShelf]) -> some View {
        LazyVStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                desktop("Songs", .song) { app.open(.songs) }; desktop("Albums", .album) { app.open(.albums) }; desktop("Folders", .folder) { app.open(.containers(.folder)) }; desktop("Import", .importFile) { app.chooseFiles() }
            }
            ForEach(Array(s.enumerated()), id: \.element.id) { i, h in
                PanelView(h.title, glyph: h.glyph) {
                    VStack(spacing: 10) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) { ForEach(Array(h.cards.prefix(i == 0 ? 6 : 3).enumerated()), id: \.element.id) { n, c in CardView(card: c, index: n) } }
                        TextButton("Open \(h.title)", wide: true) { open(h) }
                    }
                }.padding(.leading, i % 2 == 0 ? 0 : 16).padding(.trailing, i % 2 == 0 ? 16 : 0).padding(.top, i == 0 ? 0 : -6)
            }
        }
    }
    private func desktop(_ t: String, _ g: Glyph, _ f: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); f() } label: { VStack(spacing: 5) { Icon(g, size: 22).foregroundStyle(w.tile.ink.color).frame(width: 48, height: 48).background { SurfaceView(w.tile.figure, w.tile.material) }; Text(t).voice(.caption).foregroundStyle(.white).shadow(color: .black.opacity(0.9), radius: 2, y: 1).shadow(color: RGBA(0x0a2f7a, 0.8).color, radius: 3) } }.buttonStyle(.plain).accessibilityLabel(t)
    }

    private func bento(_ s: [HomeShelf]) -> some View {
        LazyVStack(spacing: 14) {
            if let first = s.first, let hero = first.cards.first {
                HStack(alignment: .top, spacing: 14) {
                    PanelView { VStack(alignment: .leading, spacing: 8) { Text("New").voice(.caption).inked(.accent); CardView(card: hero) } }.frame(maxWidth: .infinity)
                    VStack(spacing: 14) { stat("\(app.library.snapshot.songs.count)", "Songs", .song, .songs); stat("\(app.library.shelves.albums.count)", "Albums", .album, .albums); stat("\(app.library.shelves.favorites.count)", "Favorites", .favorite, .favorites) }.frame(width: 118)
                }
            }
            ForEach(Array(s.enumerated()), id: \.element.id) { i, h in
                if i % 3 == 2 {
                    PanelView { VStack(alignment: .leading, spacing: 4) { heading(h); LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) { ForEach(h.cards.prefix(8)) { c in compact(c) } } } }
                } else { PanelView { VStack(alignment: .leading, spacing: 0) { heading(h); strip(h.cards, width: i % 3 == 0 ? 104 : 140) } }.clipShape(Rectangle().inset(by: -20)) }
            }
        }
    }
    private func stat(_ n: String, _ t: String, _ g: Glyph, _ r: Route) -> some View {
        Button { Haptics.tap(); app.open(r) } label: { PanelView { HStack { VStack(alignment: .leading, spacing: 0) { Text(n).voice(.title).inked().lineLimit(1).minimumScaleFactor(0.5); Text(t).voice(.caption).inked(.soft) }; Spacer(minLength: 0); Icon(g, size: 15).inked(.accent) } } }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("\(n) \(t)").accessibilityAddTraits(.isButton)
    }
    private func compact(_ c: Card) -> some View {
        Button { Haptics.tap(); act(c) } label: { ArtworkView(name: c.artwork, seed: c.title, glyph: c.glyph, look: .row) }.buttonStyle(.plain).accessibilityLabel("\(c.title), \(c.subtitle)")
    }
    private func act(_ c: Card) { switch c.target { case .route(let r): app.open(r); case .play(let l, let i): app.player.play(l, at: i) } }

    // One work at a time, with a label beside it.
    private func gallery(_ s: [HomeShelf]) -> some View {
        LazyVStack(alignment: .leading, spacing: 30) {
            ForEach(Array(s.enumerated()), id: \.element.id) { i, h in
                VStack(alignment: .leading, spacing: 6) {
                    heading(h)
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 20) {
                            ForEach(Array(h.cards.enumerated()), id: \.element.id) { n, c in
                                Button { Haptics.tap(); act(c) } label: {
                                    VStack(spacing: 14) {
                                        ArtworkView(name: c.artwork, seed: c.title, glyph: c.glyph, index: n).frame(width: i == 0 ? 240 : 168)
                                        VStack(spacing: 2) { Text(c.title).voice(i == 0 ? .heading : .label).inked().lineLimit(1); Text(c.subtitle).voice(.caption).inked(.soft).lineLimit(1) }.frame(width: i == 0 ? 220 : 160)
                                    }
                                }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("\(c.title), \(c.subtitle)").accessibilityAddTraits(.isButton)
                            }
                        }.scrollTargetLayout().padding(.vertical, 14).padding(.horizontal, w.id == .liminal ? 30 : 12)
                    }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).scrollClipDisabled()
                }
            }
        }
    }

    // Entries with pictures pasted left and right.
    private func journal(_ s: [HomeShelf]) -> some View {
        LazyVStack(alignment: .leading, spacing: 20) {
            ForEach(s) { h in
                PanelView(h.title, glyph: h.glyph) {
                    VStack(spacing: 14) {
                        ForEach(Array(h.cards.prefix(4).enumerated()), id: \.element.id) { i, c in
                            Button { Haptics.tap(); act(c) } label: {
                                HStack(spacing: 15) {
                                    if i % 2 == 0 { ArtworkView(name: c.artwork, seed: c.title, glyph: c.glyph, index: i).frame(width: i == 0 ? 118 : 74) }
                                    VStack(alignment: i % 2 == 0 ? .leading : .trailing, spacing: 3) { Text(c.title).voice(i == 0 ? .title : .heading).inked().lineLimit(2); Text(c.subtitle).voice(.body).inked(.soft).lineLimit(1) }.multilineTextAlignment(i % 2 == 0 ? .leading : .trailing).frame(maxWidth: .infinity, alignment: i % 2 == 0 ? .leading : .trailing)
                                    if i % 2 == 1 { ArtworkView(name: c.artwork, seed: c.title, glyph: c.glyph, index: i).frame(width: 74) }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                        if h.cards.count > 4 { TextButton("Turn the page", wide: true) { open(h) } }
                    }
                }
            }
        }
    }

    // Albums circle what is playing. Drag to spin the system.
    private func orbit(_ s: [HomeShelf]) -> some View {
        let bodies = Array((s.first { $0.title == "Albums" }?.cards ?? []).prefix(5) + (s.first?.cards ?? []).prefix(7)), inner = Array(bodies.prefix(4)), outer = Array(bodies.dropFirst(4).prefix(7))
        return VStack(alignment: .leading, spacing: 18) {
            GeometryReader { g in
                let m = CGPoint(x: g.size.width / 2, y: g.size.height / 2), R = g.size.width * 0.44
                ZStack {
                    ForEach([0.58, 1.0], id: \.self) { k in Circle().stroke(w.palette.second.alpha(0.35).color, style: StrokeStyle(lineWidth: 1, dash: [2, 6])).frame(width: 2 * R * k, height: 2 * R * k).position(m) }
                    let now = app.player.current
                    Button { if now != nil { app.withWorldAnimation { app.playerShown = true } } else { app.player.play(app.library.shelves.added) } } label: { ArtworkView(name: now?.artwork, seed: now?.title ?? "Sun", glyph: .play).frame(width: R * 0.66) }.buttonStyle(.plain).position(m).accessibilityLabel(now.map { "Now playing \($0.title)" } ?? "Play recently added")
                    ring(inner, R * 0.58, 52, m, turn * 1.5); ring(outer, R, 46, m, turn)
                }
            }
            .aspectRatio(1, contentMode: .fit).contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { turn = turnStart + ($0.translation.width - $0.translation.height * 0.3) / 150 }.onEnded { d in withAnimation(.spring(duration: 1.6, bounce: 0.1)) { turn = turnStart + d.predictedEndTranslation.width / 150 }; turnStart = turn })
            ForEach(s) { shelf($0, width: 118) }
        }
    }
    private func ring(_ c: [Card], _ r: Double, _ size: Double, _ m: CGPoint, _ t: Double) -> some View {
        ForEach(Array(c.enumerated()), id: \.element.id) { i, c2 in
            let a = Double(i) / Double(max(c.count, 1)) * 2 * .pi + t
            Button { Haptics.tap(); act(c2) } label: { ArtworkView(name: c2.artwork, seed: c2.title, glyph: c2.glyph, look: .row).frame(width: size, height: size).shadow(color: w.palette.second.alpha(0.7).color, radius: 9) }.buttonStyle(.plain).position(x: m.x + cos(a) * r, y: m.y + sin(a) * r).accessibilityLabel("\(c2.title), \(c2.subtitle)")
        }
    }

    // A table of contents.
    private func ledger(_ s: [HomeShelf]) -> some View {
        LazyVStack(alignment: .leading, spacing: 16) {
            ForEach(s) { h in
                PanelView(h.title, glyph: h.glyph, padded: false) {
                    VStack(spacing: 0) {
                        ForEach(Array(h.cards.prefix(5).enumerated()), id: \.element.id) { i, c in
                            Button { Haptics.tap(); act(c) } label: {
                                HStack(spacing: 10) {
                                    Text(String(format: "%02d", i + 1)).voice(.numeral).inked(.soft)
                                    ArtworkView(name: c.artwork, seed: c.title, glyph: c.glyph, look: .row).frame(width: 30, height: 30)
                                    Text(c.title).voice(.label).inked().lineLimit(1).layoutPriority(1)
                                    Line().stroke(w.soft(.panel).opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [1.5, 4])).frame(height: 1.5).frame(minWidth: 12)
                                    Text(c.subtitle).voice(.caption).inked(.soft).lineLimit(1)
                                }.padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                        Button { Haptics.tap(); open(h) } label: { HStack { Spacer(); Text("All \(h.title)…").voice(.label).inked(.accent) }.padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                    }.padding(.vertical, 4)
                }
            }
        }
    }

    // Nothing lines up, on purpose.
    private func scatter(_ s: [HomeShelf]) -> some View {
        LazyVStack(alignment: .leading, spacing: 26) {
            ForEach(Array(s.enumerated()), id: \.element.id) { k, h in
                heading(h).padding(.leading, [0.0, 42, 14, 70][k % 4])
                let big = Array(h.cards.prefix(4)), rest = Array(h.cards.dropFirst(4))
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 26) { ForEach(Array(big.enumerated()).filter { $0.offset % 2 == 0 }, id: \.element.id) { i, c in piece(c, i + k, 0.96) } }.frame(maxWidth: .infinity)
                    VStack(spacing: 20) { ForEach(Array(big.enumerated()).filter { $0.offset % 2 == 1 }, id: \.element.id) { i, c in piece(c, i + k, 0.8) } }.frame(maxWidth: .infinity).padding(.top, 46)
                }
                if !rest.isEmpty { strip(rest, width: 96).rotationEffect(.degrees(w.id == .surrealism ? (k % 2 == 0 ? -2.5 : 2) : 0)) }
            }
        }
    }
    private func piece(_ c: Card, _ i: Int, _ scale: Double) -> some View {
        let wild = w.id == .surrealism, a = [-4.0, 3, 2, -2.5, 5][i % 5] * (wild ? 1.7 : 0.7)
        return CardView(card: c, index: i).padding(.horizontal, (1 - scale) * 60).rotationEffect(.degrees(a)).offset(x: [0.0, 7, -6, 4, -3][i % 5])
    }

    // Instruments and big keys.
    private func console(_ s: [HomeShelf]) -> some View {
        LazyVStack(alignment: .leading, spacing: 16) {
            PanelView("System", glyph: .sound) {
                VStack(spacing: 12) {
                    HStack(spacing: 8) { readout(app.library.snapshot.songs.count, "Songs"); readout(app.library.shelves.albums.count, "Albums"); readout(app.library.shelves.artists.count, "Artists") }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                        key("Songs", .song) { app.open(.songs) }; key("Shuffle", .shuffle) { app.player.play(app.library.snapshot.songs, shuffled: true) }; key("Folders", .folder) { app.open(.containers(.folder)) }; key("Import", .importFile) { app.chooseFiles() }
                    }
                }
            }
            ForEach(Array(s.enumerated()), id: \.element.id) { i, h in
                if i == 0, w.id == .retroTech {
                    PanelView(h.title, glyph: h.glyph) { VStack(alignment: .leading, spacing: 6) { strip(h.cards, width: 106).padding(10).clipShape(RoundedRectangle(cornerRadius: 12)).background(RGBA(0x0f2a2e).color, in: RoundedRectangle(cornerRadius: 12)).environment(\.ground, .scene).environment(\.world, lit); TextButton("All", wide: true) { open(h) } } }.clipShape(Rectangle().inset(by: -12))
                } else { shelf(h, width: 128) }
            }
        }
    }
    /// The same world with light lettering, for its dark screens.
    private var lit: World { w.lettered(ink: RGBA(0xd8fff0), accent: RGBA(0xb8ff5e)) }
    private func readout(_ n: Int, _ t: String) -> some View {
        VStack(spacing: 0) { Text(String(format: "%04d", n)).voice(.numeral, size: 24).foregroundStyle(RGBA(w.id == .retroTech ? 0xb8ff5e : 0x7df4ff).color).lineLimit(1).minimumScaleFactor(0.6); Text(t).voice(.caption, size: 10).foregroundStyle(RGBA(0xc9e4ea).color) }
            .frame(maxWidth: .infinity).padding(.vertical, 8).background { FigureShape(.chamfer(7)).fill(RGBA(0x0c1c26).color).overlay { FigureShape(.chamfer(7)).strokeBorder(.white.opacity(0.5), lineWidth: 1) } }.accessibilityElement(children: .ignore).accessibilityLabel("\(n) \(t)")
    }
    private func key(_ t: String, _ g: Glyph, _ f: @escaping () -> Void) -> some View { VStack(spacing: 6) { GlyphButton(g, t, size: 56, action: f); Text(t).voice(.caption, size: 11).inked(.soft).lineLimit(1).minimumScaleFactor(0.7).accessibilityHidden(true) } }

    // MARK: The three styles

    /// A heading that is only words.
    private func words(_ s: HomeShelf, _ v: Voice = .heading) -> some View {
        Button { Haptics.tap(); open(s) } label: { HStack(spacing: 7) { Text(s.title).voice(v, size: v == .title ? 23 : nil).inked(); Icon(.back, size: 12).inked(.soft).rotationEffect(.degrees(180)); Spacer() }.frame(minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(s.title).accessibilityHint("Shows all").accessibilityAddTraits(.isHeader)
    }
    private func rows(_ h: HomeShelf, _ n: Int) -> some View {
        VStack(spacing: 0) {
            if case .play(let l, _)? = h.cards.first?.target {
                let show = Array(l.prefix(n))
                ForEach(Array(show.enumerated()), id: \.element.id) { i, t in
                    TrackRow(track: t) { if app.player.current?.id == t.id { app.player.toggle() } else { app.player.play(l, at: i) } }.modifier(RowSurface(index: i, count: show.count))
                }
            }
        }
    }
    /// The cards after the first shelves, without those shown as rows.
    private static func songs(_ h: HomeShelf) -> Bool { if case .play? = h.cards.first?.target { return true }; return false }

    // A work table: what to do, what came in last, and the rest in small.
    private func desk(_ s: [HomeShelf]) -> some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) { tool("Import", .importFile) { app.chooseFiles() }; tool("Record", .mic) { app.go(.record) }; tool("Sound", .eq) { app.studioTab = .sound; app.go(.studio) }; tool("Shuffle", .shuffle) { app.player.play(app.library.snapshot.songs, shuffled: true) } }
            ForEach(Array(s.enumerated()), id: \.element.id) { i, h in
                VStack(alignment: .leading, spacing: 2) { words(h); if i == 0, Self.songs(h) { rows(h, 5) } else { strip(h.cards, width: 112) } }
            }
        }
    }
    private func tool(_ t: String, _ g: Glyph, _ f: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); f() } label: { VStack(spacing: 7) { Icon(g, size: 17).foregroundStyle(w.tile.ink.color); Text(t).voice(.caption).foregroundStyle(w.tile.ink.color).lineLimit(1).minimumScaleFactor(0.7) }.frame(maxWidth: .infinity, minHeight: 62).background { SurfaceView(w.panel.figure, w.panel.material) }.contentShape(Rectangle()) }
            .buttonStyle(CardPress()).accessibilityLabel(t)
    }

    // The newest covers as large as they go, then songs in columns, then shelves.
    private func showcase(_ s: [HomeShelf]) -> some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            ForEach(Array(s.enumerated()), id: \.element.id) { i, h in
                VStack(alignment: .leading, spacing: 4) { words(h, .title); if i == 0 { billboard(h) } else if i == 1, Self.songs(h) { columns(h) } else { strip(h.cards, width: 158) } }
            }
        }
    }
    private func billboard(_ h: HomeShelf) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 16) {
                ForEach(h.cards) { c in
                    Button { Haptics.tap(); act(c) } label: {
                        ArtworkView(name: c.artwork, seed: c.title, glyph: c.glyph).frame(width: 292, height: 292).overlay(alignment: .bottomLeading) {
                            VStack(alignment: .leading, spacing: 2) { Text(c.title).voice(.title).lineLimit(1); Text(c.subtitle).voice(.label).opacity(0.85).lineLimit(1) }.foregroundStyle(.white).padding(18).padding(.top, 50).frame(maxWidth: .infinity, alignment: .leading)
                                .background(LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)).clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 16, bottomTrailingRadius: 16, style: .continuous))
                        }
                    }.buttonStyle(CardPress()).accessibilityElement(children: .ignore).accessibilityLabel("\(c.title), \(c.subtitle)").accessibilityAddTraits(.isButton)
                }
            }.scrollTargetLayout().padding(.bottom, 22)
        }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).scrollClipDisabled()
    }
    private func columns(_ h: HomeShelf) -> some View {
        ScrollView(.horizontal) {
            LazyHGrid(rows: Array(repeating: GridItem(.fixed(62), spacing: 0), count: min(3, h.cards.count)), spacing: 18) {
                ForEach(h.cards) { c in
                    Button { Haptics.tap(); act(c) } label: {
                        HStack(spacing: 12) { ArtworkView(name: c.artwork, seed: c.title, glyph: c.glyph, look: .row).frame(width: 50, height: 50); VStack(alignment: .leading, spacing: 2) { Text(c.title).voice(.body).inked().lineLimit(1); Text(c.subtitle).voice(.caption).inked(.soft).lineLimit(1) }; Spacer(minLength: 0); Icon(.play, size: 12).inked(.accent) }
                            .frame(width: 290, height: 61).overlay(alignment: .bottom) { Rectangle().fill(w.palette.line.color).frame(height: 0.7).padding(.leading, 62) }.contentShape(Rectangle())
                    }.buttonStyle(CardPress()).accessibilityElement(children: .ignore).accessibilityLabel("\(c.title), \(c.subtitle)").accessibilityAddTraits(.isButton)
                }
            }.scrollTargetLayout()
        }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).scrollClipDisabled()
    }

    // Eight places to jump to, then songs to go on with, then shelves.
    private func tiles(_ s: [HomeShelf]) -> some View {
        let places = s.filter { !Self.songs($0) }.flatMap(\.cards)
        return LazyVStack(alignment: .leading, spacing: 20) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                tile("Favorites", nil) { app.open(.favorites) }
                ForEach(places.prefix(7)) { c in tile(c.title, c) { act(c) } }
            }
            ForEach(Array(s.enumerated()), id: \.element.id) { i, h in
                VStack(alignment: .leading, spacing: 2) { words(h, .title); if i == 1, Self.songs(h) { rows(h, 4) } else { strip(h.cards, width: 138) } }
            }
        }
    }
    private func tile(_ t: String, _ c: Card?, _ f: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); f() } label: {
            HStack(spacing: 10) {
                if let c { ArtworkView(name: c.artwork, seed: c.title, glyph: c.glyph, look: .row).frame(width: 54, height: 54) } else { Icon(.favoriteFilled, size: 20).foregroundStyle(w.palette.accentInk.color).frame(width: 54, height: 54).background(LinearGradient(colors: [w.palette.accent.color, w.palette.accent.mix(.white, 0.45).color], startPoint: .topLeading, endPoint: .bottomTrailing)) }
                Text(t).voice(.label, size: 13).fontWeight(.bold).inked().lineLimit(2).multilineTextAlignment(.leading); Spacer(minLength: 4)
            }.environment(\.ground, .panel).background(w.panel.material.fill.style).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(CardPress()).accessibilityElement(children: .ignore).accessibilityLabel(t).accessibilityAddTraits(.isButton)
    }

    // Shelves step down the hillside.
    private func terrace(_ s: [HomeShelf]) -> some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            ForEach(Array(s.enumerated()), id: \.element.id) { i, h in
                let step = Double(i % 4) * 15
                VStack(alignment: .leading, spacing: 0) {
                    heading(h)
                    strip(h.cards, width: [158, 128, 112, 100][i % 4])
                }.padding(.leading, step)
                .background(alignment: .bottom) { UnevenRoundedRectangle(topLeadingRadius: w.id == .frostbite ? 0 : 60, topTrailingRadius: w.id == .frostbite ? 0 : 12).fill(LinearGradient(colors: [w.panel.material.fill.average.alpha(0.55).color, w.panel.material.fill.average.alpha(0.1).color], startPoint: .top, endPoint: .bottom)).frame(height: 86).padding(.leading, step - 14).padding(.trailing, -16) }
            }
        }
    }
}
struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
