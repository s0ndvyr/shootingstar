import StarLibrary
import StarThemes
import SwiftUI

/// Songs in the world's list style, with selection, context actions and lazy rows for libraries of any size.
struct TrackList: View {
    let tracks: [Track]
    /// Called with the order on screen; nil plays the list from the tapped song.
    var numbered = false
    var container: Container?
    var showsArtist = true
    @Binding var selection: Set<UUID>?
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w

    init(_ t: [Track], numbered: Bool = false, in c: Container? = nil, showsArtist: Bool = true, selection: Binding<Set<UUID>?> = .constant(nil)) { tracks = t; self.numbered = numbered; container = c; self.showsArtist = showsArtist; _selection = selection }

    var body: some View {
        LazyVStack(spacing: w.row == .separate ? 7 : 0) {
            ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                TrackRow(track: t, number: numbered ? (t.trackNumber ?? i + 1) : nil, showsArtist: showsArtist, selected: selection.map { $0.contains(t.id) }, container: container) {
                    if selection != nil { if selection!.remove(t.id) == nil { selection!.insert(t.id) }; Haptics.tick() } else if app.player.current?.id == t.id { app.player.toggle() } else { app.player.play(tracks, at: i) }
                }
                .modifier(RowSurface(index: i, count: tracks.count))
            }
        }
    }
}

extension RowStyle {
    /// Rows that lie on the page itself, without a surface of their own.
    var bare: Bool { self == .open || self == .inset || self == .compact }
}

/// Background, rules and spacing for a row in each list style.
struct RowSurface: ViewModifier {
    let index: Int, count: Int
    @Environment(\.world) private var w
    func body(content: Content) -> some View {
        let first = index == 0, last = index == count - 1
        switch w.row {
        case .open: content.overlay(alignment: .bottom) { if !last { Rectangle().fill(w.palette.ink.alpha(0.12).color).frame(height: 0.5) } }
        case .inset: content.overlay(alignment: .bottom) { if !last { Rectangle().fill(w.palette.line.color).frame(height: 0.7).padding(.leading, 57) } }
        case .compact: content
        case .separate:
            content.padding(.horizontal, 10).environment(\.ground, .panel).background {
                let f: Figure = { switch w.panel.figure { case .chamfer: .chamfer(9); case .leaf: .leaf; case .wave, .rounded: .rounded(15); default: w.panel.figure } }()
                FigureShape(f).fill(w.panel.material.fill.style).overlay { if let e = w.panel.material.edge { FigureShape(f).strokeBorder(e.style, lineWidth: min(w.panel.material.edgeWidth, 2)) } }
            }
        default:
            let r = { if case .rounded(let r) = w.panel.figure { return min(r, 20) }; return 0.0 }()
            let shape = UnevenRoundedRectangle(topLeadingRadius: first ? r : 0, bottomLeadingRadius: last ? r : 0, bottomTrailingRadius: last ? r : 0, topTrailingRadius: first ? r : 0)
            content.padding(.horizontal, 12).environment(\.ground, .panel)
                .background { shape.fill(w.panel.material.fill.average.color); if w.row == .striped, index % 2 == 1 { shape.fill(w.palette.accent.alpha(0.09).color) } }
                .overlay(alignment: .bottom) { if !last, w.row != .striped { if w.row == .ruled { Rectangle().fill(w.palette.line.color).frame(height: 1) } else { Rectangle().fill(w.palette.line.color).frame(height: 1).padding(.leading, 62) } } }
                .overlay { if w.row == .ruled || w.id == .spatialGlass { EdgeLines(first: first, last: last).stroke(w.palette.line.color, lineWidth: w.id == .macintosh ? 3 : 1) } }
        }
    }
}
private struct EdgeLines: Shape {
    let first: Bool, last: Bool
    func path(in r: CGRect) -> Path { Path { p in p.move(to: .init(x: r.minX, y: r.maxY)); p.addLine(to: .init(x: r.minX, y: r.minY)); if first { p.addLine(to: .init(x: r.maxX, y: r.minY)) } else { p.move(to: .init(x: r.maxX, y: r.minY)) }; p.addLine(to: .init(x: r.maxX, y: r.maxY)); if last { p.addLine(to: .init(x: r.minX, y: r.maxY)) } } }
}

struct TrackRow: View {
    let track: Track
    var number: Int?
    var showsArtist = true
    var selected: Bool?
    var container: Container?
    let tap: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w

    var body: some View {
        let playing = app.player.current?.id == track.id, gone = app.library.missing.contains(track.id)
        HStack(spacing: 11) {
            Button(action: tap) {
                HStack(spacing: 11) {
                    if let selected {
                        ZStack { Circle().strokeBorder(w.soft(w.row.bare ? .scene : .panel), lineWidth: 1.5); if selected { Circle().fill(w.palette.accent.color).padding(3); Icon(.check, size: 9).foregroundStyle(w.palette.accentInk.color) } }.frame(width: 24, height: 24)
                    }
                    if let number { Text("\(number)").voice(.numeral).inked(.soft).frame(minWidth: 22, alignment: .trailing) } else {
                        ArtworkView(name: track.artwork, seed: track.title, look: .row).frame(width: 46, height: 46).overlay { if playing { PlayingMark(active: app.player.isPlaying) } }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            if playing, number != nil { PlayingMark(active: app.player.isPlaying, small: true) }
                            Text(track.title).voice(.body).inked(playing ? .accent : .ink).lineLimit(1)
                        }
                        HStack(spacing: 5) {
                            if gone { Text("File missing").foregroundStyle(w.palette.second.color) } else {
                                if track.isFavorite { Icon(.favoriteFilled, size: 9).foregroundStyle(w.palette.accent.color) }
                                Text([showsArtist ? track.displayArtist : nil, track.versionLabel.isEmpty ? nil : track.versionLabel, track.bpm.map { "\(Int($0.rounded())) BPM" }].compactMap { $0 }.joined(separator: " · "))
                            }
                        }.voice(.caption).inked(.soft).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(Format.time(track.duration)).voice(.numeral).inked(.soft)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(track.title), \(track.displayArtist), \(Format.spoken(track.duration))\(track.isFavorite ? ", favorite" : "")\(gone ? ", file missing" : "")")
            .accessibilityAddTraits(selected == true || playing ? [.isButton, .isSelected] : .isButton)
            if selected == nil {
                Menu { TrackActions(tracks: [track], container: container) } label: { Icon(.more, size: 16).inked(.soft).frame(width: 34, height: 44).contentShape(Rectangle()) }.accessibilityLabel("Actions for \(track.title)")
            }
        }
        .frame(minHeight: 60)
        .contextMenu { if selected == nil { TrackActions(tracks: [track], container: container) } }
    }
}

/// Three moving bars, or still ones while paused.
private struct PlayingMark: View {
    let active: Bool
    var small = false
    @Environment(\.onScreen) private var onScreen
    @Environment(\.world) private var w
    @Environment(\.calm) private var calm
    var body: some View {
        ZStack {
            if !small { RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.5)) }
            TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !active || calm || !onScreen)) { t in
                let s = t.date.timeIntervalSinceReferenceDate
                HStack(alignment: .bottom, spacing: 2) { ForEach(0..<3, id: \.self) { i in Capsule().fill(small ? w.palette.accent.color : .white).frame(width: 3, height: small ? 4 + 6 * abs(sin(s * 3.1 + Double(i) * 1.3)) : 6 + 12 * abs(sin(s * 3.1 + Double(i) * 1.3))) } }.frame(height: small ? 10 : 18, alignment: .bottom)
            }
        }.frame(width: small ? 14 : 46, height: small ? 12 : 46).accessibilityHidden(true)
    }
}

/// What can be done with songs, anywhere they appear.
struct TrackActions: View {
    let tracks: [Track]
    var container: Container?
    @Environment(AppModel.self) private var app
    var body: some View {
        let ids = tracks.map(\.id), one = tracks.count == 1 ? tracks.first : nil
        Button { app.player.playNext(tracks); app.say("Playing next") } label: { Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") }
        Button { app.player.append(tracks); app.say("Added to queue") } label: { Label("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward") }
        Button { app.library.toggleFavorite(ids) } label: { Label(tracks.allSatisfy(\.isFavorite) ? "Remove Favorite" : "Favorite", systemImage: "heart") }
        Divider()
        Button { app.sheet = .addTo(ids) } label: { Label("Add to…", systemImage: "plus.rectangle.on.folder") }
        Button { app.sheet = .edit(ids) } label: { Label(one == nil ? "Edit \(tracks.count) Songs" : "Edit Details", systemImage: "pencil") }
        if let one {
            if !one.album.isEmpty, let a = app.library.snapshot.album(containing: one) { Button { app.open(.album(a.id), in: .library) } label: { Label("Go to Album", systemImage: "square.stack") } }
            if !one.artist.isEmpty { Button { app.open(.artist(one.artist.searchFolded), in: .library) } label: { Label("Go to Artist", systemImage: "person") } }
            Button { app.sheet = .notes(one.id) } label: { Label("Notes", systemImage: "note.text") }
            Button { app.sheet = .versions(one.id) } label: { Label("Versions", systemImage: "square.on.square") }
            Button { app.sheet = .info(one.id) } label: { Label("File Info", systemImage: "info.circle") }
            Divider()
            Button { app.sheet = .export(one.id) } label: { Label("Export…", systemImage: "arrow.up.doc") }
            Button { app.shareOriginal(one) } label: { Label("Share Original", systemImage: "square.and.arrow.up") }
        } else {
            Button { app.library.change { try await $0.link(ids) } } label: { Label("Link as Versions", systemImage: "square.on.square") }
            if tracks.count <= 4 { Button { app.sheet = .compare(ids) } label: { Label("Compare", systemImage: "rectangle.split.2x1") } }
        }
        Divider()
        if let container, container.kind != .smart, container.kind != .folder { Button(role: .destructive) { app.library.change { try await $0.remove(ids, from: container.id) } } label: { Label("Remove from \(container.kind.title)", systemImage: "minus.circle") } }
        if let container, container.kind == .folder { Button { app.library.change { try await $0.moveToFolder(ids, folder: container.parentID) } } label: { Label("Move Out of Folder", systemImage: "arrow.up.folder") } }
        Button(role: .destructive) { app.library.trash(ids); app.say("\(Format.count(ids.count, "song")) moved to Trash") } label: { Label("Move to Trash", systemImage: "trash") }
    }
}

/// The bar shown while selecting several songs.
struct SelectionBar: View {
    let all: [Track]
    var container: Container?
    @Binding var selection: Set<UUID>?
    @Environment(AppModel.self) private var app
    var body: some View {
        if let s = selection {
            let chosen = all.filter { s.contains($0.id) }
            PanelView {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("\(chosen.count) selected").voice(.heading).inked(); Spacer(); TextButton(chosen.count == all.count ? "None" : "All") { selection = chosen.count == all.count ? [] : Set(all.map(\.id)) }; TextButton("Done", role: .primary) { selection = nil } }
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            TextButton("Play", .play) { app.player.play(chosen); selection = nil }
                            TextButton("Add to…", .add) { app.sheet = .addTo(chosen.map(\.id)) }
                            TextButton("Edit", .edit) { app.sheet = .edit(chosen.map(\.id)) }
                            TextButton("Trash", .trash) { app.library.trash(chosen.map(\.id)); selection = [] }
                            Menu { TrackActions(tracks: chosen, container: container) } label: { Icon(.more).inked().frame(width: 44, height: 44) }.accessibilityLabel("More actions")
                        }.padding(.vertical, 6)
                    }.scrollIndicators(.hidden).disabled(chosen.isEmpty)
                }
            }
        }
    }
}

/// An album, playlist, folder or song as a card.
struct Card: Identifiable, Hashable {
    enum Target: Hashable { case route(Route), play([Track], Int) }
    var id: String
    var title: String
    var subtitle: String
    var artwork: String?
    var glyph: Glyph
    var target: Target

    init(_ a: Album) { id = "a" + a.id; title = a.title; subtitle = a.artist; artwork = a.artwork; glyph = .album; target = .route(.album(a.id)) }
    init(_ a: Artist) { id = "r" + a.id; title = a.name; subtitle = Format.count(a.tracks.count, "song"); artwork = a.artwork; glyph = .artist; target = .route(.artist(a.id)) }
    init(_ t: Track, in list: [Track], _ i: Int) { id = "t" + t.id.uuidString; title = t.title; subtitle = t.displayArtist; artwork = t.artwork; glyph = t.source == .recording ? .mic : .song; target = .play(list, i) }
    @MainActor init(_ c: Container, _ s: LibrarySnapshot) {
        id = "c" + c.id.uuidString; title = c.name; glyph = c.kind.glyph; target = .route(.container(c.id))
        let n = c.kind == .folder ? s.deepCount(of: c.id) : s.contents(of: c).count
        subtitle = Format.count(n, "song"); artwork = c.artwork ?? (c.kind == .folder ? nil : s.contents(of: c).lazy.compactMap(\.artwork).first)
    }
}
extension ContainerKind { var glyph: Glyph { switch self { case .folder: .folder; case .project: .project; case .playlist: .playlist; case .collection: .collection; case .smart: .smart } } }

struct CardView: View {
    let card: Card
    var width: Double?
    var index = 0
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w

    var body: some View {
        Button {
            Haptics.tap()
            switch card.target { case .route(let r): app.open(r); case .play(let l, let i): app.player.play(l, at: i) }
        } label: { layout }
        .buttonStyle(CardPress()).frame(width: width.map { CGFloat($0) })
        .accessibilityElement(children: .ignore).accessibilityLabel("\(card.title), \(card.subtitle)").accessibilityAddTraits(.isButton)
        .contextMenu { if case .play(let l, let i) = card.target { TrackActions(tracks: [l[i]]) } }
    }

    private var art: some View { ArtworkView(name: card.artwork, seed: card.title, glyph: card.glyph, index: index) }
    private func words(_ a: HorizontalAlignment = .leading) -> some View {
        VStack(alignment: a, spacing: 1) { Text(card.title).voice(.label).inked().lineLimit(1); Text(card.subtitle).voice(.caption).inked(.soft).lineLimit(1) }.frame(maxWidth: .infinity, alignment: a == .leading ? .leading : .center)
    }

    @ViewBuilder private var layout: some View {
        switch w.card {
        case .cover: VStack(spacing: 8) { art.padding(.bottom, w.frame.reflection ? 4 : 2); words() }
        case .bare: VStack(spacing: 8) { art; words(.center).multilineTextAlignment(.center) }
        case .panel:
            VStack(spacing: 7) { art; words(w.id == .rococo || w.id == .kawaii ? .center : .leading) }.padding(w.panel.figure == .plaque(20) ? 13 : 9).environment(\.ground, .panel).background { SurfaceView(w.panel.figure, w.panel.material) }
        case .captioned:
            VStack(spacing: 5) { art; Text(card.title).voice(.caption).foregroundStyle(w.palette.panelInk.color).lineLimit(1).padding(.horizontal, 5).padding(.vertical, 2).background(w.panel.material.fill.average.color); if w.id != .macintosh { Text(card.subtitle).voice(.caption, size: 11).inked(.soft).lineLimit(1) } }
        case .window:
            VStack(spacing: 0) { HStack { Text(card.title).voice(.caption).lineLimit(1); Spacer(minLength: 2); Circle().fill(RGBA(0xd9482b).color).frame(width: 8, height: 8) }.foregroundStyle(w.palette.panelInk.color).padding(.horizontal, 9).padding(.vertical, 6); art.padding(.horizontal, 8).padding(.bottom, 8) }.background { SurfaceView(.rounded(8), w.panel.material) }
        case .spine:
            HStack(spacing: 10) {
                art.frame(width: 62, height: 62)
                VStack(alignment: .leading, spacing: 2) { Text(card.title).voice(.label).inked().lineLimit(2); Text(card.subtitle).voice(.caption).inked(.soft).lineLimit(1) }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }.padding(9).environment(\.ground, .panel).background { SurfaceView({ if case .rounded(let r) = w.panel.figure { return .rounded(min(r, 12)) }; return w.panel.figure }(), w.panel.material) }
        }
    }
}
struct CardPress: ButtonStyle {
    @Environment(\.calm) private var calm
    @Environment(\.world) private var w
    func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed && !calm ? 0.95 : 1).opacity(c.isPressed && w.button.press == .dim ? 0.7 : 1).animation(.spring(duration: 0.3, bounce: w.motion.bounce + 0.1), value: c.isPressed) }
}

/// Cards in as many columns as fit.
struct CardGrid: View {
    let cards: [Card]
    @Environment(\.world) private var w
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let wide = type.isAccessibilitySize || w.card == .spine
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: wide ? 1 : 2), spacing: 18) { ForEach(Array(cards.enumerated()), id: \.element.id) { i, c in CardView(card: c, index: i) } }
    }
}

/// An honest empty state with a way forward.
struct EmptyState: View {
    let glyph: Glyph, title: String, text: String
    var action: (String, () -> Void)?
    init(_ g: Glyph, _ t: String, _ x: String, action: (String, () -> Void)? = nil) { glyph = g; title = t; text = x; self.action = action }
    var body: some View {
        PanelView {
            VStack(spacing: 12) {
                Icon(glyph, size: 38).inked(.accent).padding(.top, 8)
                Text(title).voice(.heading).inked(); Text(text).voice(.body).inked(.soft)
                if let action { TextButton(action.0, role: .primary, action: action.1).padding(.top, 4) }
            }.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 14)
        }
    }
}

struct ThemedField: View {
    let prompt: String
    @Binding var text: String
    var multiline = false
    var keyboard = UIKeyboardType.default
    @Environment(\.world) private var w
    init(_ p: String, _ t: Binding<String>, multiline: Bool = false, keyboard: UIKeyboardType = .default) { prompt = p; _text = t; self.multiline = multiline; self.keyboard = keyboard }
    var body: some View {
        TextField("", text: $text, prompt: Text(prompt).foregroundStyle(w.palette.panelSoft.alpha(0.8).color), axis: multiline ? .vertical : .horizontal).voice(.body).textCase(nil).foregroundStyle(w.palette.panelInk.color).keyboardType(keyboard).lineLimit(multiline ? 3...8 : 1...1)
            .padding(.horizontal, 13).padding(.vertical, 11).frame(minHeight: 44)
            .background { FigureShape(w.panel.figure.forText == .leaf ? .rounded(12) : { if case .rounded(let r) = w.panel.figure { return .rounded(min(r, 14)) }; return w.panel.figure.forText }()).fill(w.panel.material.fill.average.over(w.palette.backdrop).mix(w.dark ? .white : .black, 0.06).color).overlay { FigureShape(w.panel.figure.forText == .leaf ? .rounded(12) : .rounded({ if case .rounded(let r) = w.panel.figure { return min(r, 14) }; return 0 }())).strokeBorder(w.palette.line.color, lineWidth: 1) } }
            .accessibilityLabel(prompt)
    }
}
