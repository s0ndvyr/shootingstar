import StarLibrary
import StarThemes
import SwiftUI

struct LibraryScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        let s = app.library.snapshot, h = app.library.shelves
        Page("Library", subtitle: s.songs.isEmpty ? nil : "\(Format.count(s.songs.count, "song")) · \(Format.long(s.songs.reduce(0) { $0 + $1.duration }))", actions: {
            GlyphButton(.search, "Search", size: 40) { app.open(.search) }
            GlyphButton(.importFile, "Import music", size: 40) { app.choosingFiles = true }.accessibilityIdentifier("import")
        }) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                tile("Songs", .song, s.songs.count, .songs); tile("Albums", .album, h.albums.count, .albums)
                tile("Singles", .song, h.singles.count, .singles); tile("Artists", .artist, h.artists.count, .artists)
                ForEach(ContainerKind.allCases, id: \.self) { k in tile(k == .smart ? "Smart" : k.title + "s", k.glyph, s.containers.count { $0.kind == k }, .containers(k)) }
                tile("Favorites", .favorite, h.favorites.count, .favorites)
            }
            VStack(spacing: w.row == .separate ? 7 : 0) {
                let rows: [(String, Glyph, Route, Int?)] = [("Recently Added", .importFile, .added, nil), ("History", .history, .history, nil), ("Recordings", .mic, .recordings, h.recordings.count), ("Listening Stats", .stats, .stats, nil), ("Duplicates", .duplicate, .duplicates, nil), ("Trash", .trash, .trash, s.trash.count), ("Storage", .storage, .storage, nil), ("Settings", .settings, .settings, nil)]
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in LinkRow(r.0, r.1, detail: r.3.map { $0 == 0 ? "" : "\($0)" } ?? "") { app.open(r.2) }.modifier(RowSurface(index: i, count: rows.count)) }
            }
        }
    }
    private func tile(_ t: String, _ g: Glyph, _ n: Int, _ r: Route) -> some View {
        Button { Haptics.tap(); app.open(r) } label: {
            HStack(spacing: 10) {
                Icon(g, size: 17).foregroundStyle(w.tile.ink.color).frame(width: 38, height: 38).background { SurfaceView(w.tile.figure, w.tile.material) }
                VStack(alignment: .leading, spacing: 0) { Text(t).voice(.label).inked().lineLimit(1).minimumScaleFactor(0.7); Text("\(n)").voice(.numeral).inked(.soft) }
                Spacer(minLength: 0)
            }.padding(10).environment(\.ground, .panel).background { SurfaceView(w.panel.figure == .leaf || w.panel.figure == .wave ? .rounded(18) : w.panel.figure, w.panel.material) }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("\(t), \(n)").accessibilityAddTraits(.isButton).accessibilityIdentifier("tile-\(t)")
    }
}

struct LinkRow: View {
    let title: String, glyph: Glyph, detail: String, action: () -> Void
    init(_ t: String, _ g: Glyph, detail: String = "", action: @escaping () -> Void) { title = t; glyph = g; self.detail = detail; self.action = action }
    var body: some View {
        Button { Haptics.tap(); action() } label: {
            HStack(spacing: 13) { Icon(glyph, size: 18).inked(.accent).frame(width: 28); Text(title).voice(.body).inked().multilineTextAlignment(.leading); Spacer(); Text(detail).voice(.numeral).inked(.soft); Icon(.back, size: 11).inked(.soft).rotationEffect(.degrees(180)) }.frame(minHeight: 52).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(detail.isEmpty ? title : "\(title), \(detail)").accessibilityAddTraits(.isButton)
    }
}

/// Quick narrowing of any song list.
struct TrackFilter: Equatable {
    var favorites = false, lossless = false, unplayed = false, withNotes = false
    var genre: String?, format: String?
    var active: Bool { self != TrackFilter() }
    func keeps(_ t: Track) -> Bool {
        (!favorites || t.isFavorite) && (!lossless || (AudioFormat(rawValue: t.format.lowercased())?.isLossless ?? false)) && (!unplayed || t.playCount == 0) && (genre == nil || t.genre == genre) && (format == nil || t.format == format)
    }
}
extension TrackSort.Key { var title: String { switch self { case .title: "Title"; case .artist: "Artist"; case .album: "Album"; case .addedAt: "Date Added"; case .lastPlayedAt: "Last Played"; case .playCount: "Plays"; case .duration: "Length"; case .bpm: "Tempo"; case .year: "Year"; case .format: "Format"; case .fileSize: "Size"; case .modifiedAt: "Changed" } } }

/// Play, shuffle, sort, filter and select, above any list of songs.
struct ListTools: View {
    let tracks: [Track]
    var sort: Binding<TrackSort>?
    var filter: Binding<TrackFilter>?
    var source: [Track] = []
    @Binding var selection: Set<UUID>?
    @Environment(AppModel.self) private var app
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                TextButton("Play", .play, role: .primary) { app.player.play(tracks) }.disabled(tracks.isEmpty)
                TextButton("Shuffle", .shuffle) { app.player.play(tracks, shuffled: true) }.disabled(tracks.isEmpty)
                TextButton("Select", .check, active: selection != nil) { selection = selection == nil ? [] : nil }.accessibilityIdentifier("select")
                if let sort {
                    Menu {
                        Picker("Sort by", selection: sort.key) { ForEach(TrackSort.Key.allCases, id: \.self) { Text($0.title).tag($0) } }
                        Picker("Order", selection: sort.ascending) { Text("Ascending").tag(true); Text("Descending").tag(false) }
                    } label: { Icon(.sort).inked().frame(width: 44, height: 44) }.accessibilityLabel("Sort").accessibilityValue(sort.wrappedValue.key.title)
                }
                if let filter {
                    Menu {
                        Toggle("Favorites", isOn: filter.favorites); Toggle("Lossless", isOn: filter.lossless); Toggle("Never Played", isOn: filter.unplayed)
                        let g = Set(source.map(\.genre)).subtracting([""]).sorted(), f = Set(source.map(\.format)).subtracting([""]).sorted()
                        if !g.isEmpty { Picker("Genre", selection: filter.genre) { Text("All Genres").tag(String?.none); ForEach(g, id: \.self) { Text($0).tag(Optional($0)) } }.pickerStyle(.menu) }
                        if f.count > 1 { Picker("Format", selection: filter.format) { Text("All Formats").tag(String?.none); ForEach(f, id: \.self) { Text($0.uppercased()).tag(Optional($0)) } }.pickerStyle(.menu) }
                        if filter.wrappedValue.active { Button("Clear Filters", role: .destructive) { filter.wrappedValue = .init() } }
                    } label: { Icon(.filter).inked(filter.wrappedValue.active ? .accent : .ink).frame(width: 44, height: 44) }.accessibilityLabel("Filter").accessibilityValue(filter.wrappedValue.active ? "On" : "Off")
                }
            }.padding(.vertical, 7)
        }.scrollIndicators(.hidden).scrollClipDisabled()
    }
}

struct TracksScreen: View {
    enum Kind { case songs, singles, favorites, added, recordings
        var title: String { switch self { case .songs: "Songs"; case .singles: "Singles"; case .favorites: "Favorites"; case .added: "Recently Added"; case .recordings: "Recordings" } }
    }
    let kind: Kind
    @Environment(AppModel.self) private var app
    @State private var sort: TrackSort?
    @State private var filter = TrackFilter()
    @State private var selection: Set<UUID>?
    @State private var shown: [Track] = []

    private var base: [Track] { let s = app.library.shelves; return switch kind { case .songs: app.library.snapshot.songs; case .singles: s.singles; case .favorites: s.favorites; case .added: s.added; case .recordings: s.recordings } }
    private var order: Binding<TrackSort> {
        Binding(get: { sort ?? (kind == .songs ? app.settings.songSort : kind == .added || kind == .recordings ? TrackSort(.addedAt, ascending: false) : TrackSort(.title)) }, set: { sort = $0; if kind == .songs { app.settings.songSort = $0 } })
    }
    private struct Key: Equatable { var n: Int, stamp: Date?, sort: TrackSort, filter: TrackFilter }

    var body: some View {
        let base = base
        Page(kind.title, subtitle: Format.count(shown.count, "song")) {
            if base.isEmpty { EmptyState(kind == .recordings ? .mic : kind == .favorites ? .favorite : .song, "Nothing here yet", { switch kind { case .favorites: "Tap the heart on a song to keep it here."; case .recordings: "Takes from the recorder appear here."; default: "Import music to get started." } }(), action: kind == .favorites ? nil : kind == .recordings ? ("Open Recorder", { app.go(.record) }) : ("Import Music", { app.choosingFiles = true })) } else {
                ListTools(tracks: shown, sort: order, filter: $filter, source: base, selection: $selection)
                SelectionBar(all: shown, selection: $selection)
                if shown.isEmpty { Text("No songs match the filter.").voice(.body).inked(.soft) }
                TrackList(shown, selection: $selection)
            }
        }
        // Sorting thousands of names takes a moment, so it happens off the main thread.
        .task(id: [AnyHashable(base.hashValue), AnyHashable(order.wrappedValue), AnyHashable("\(filter)")]) {
            let s = order.wrappedValue, f = filter
            let r = await Task.detached(priority: .userInitiated) { s.apply(to: f.active ? base.filter(f.keeps) : base) }.value
            if !Task.isCancelled { shown = r }
        }
    }
}

struct AlbumsScreen: View {
    @Environment(AppModel.self) private var app
    @State private var newest = false
    var body: some View {
        let a = app.library.shelves.albums
        Page("Albums", subtitle: Format.count(a.count, "album"), actions: { if a.count > 1 { TextButton(newest ? "Newest" : "A–Z", .sort) { newest.toggle() } } }) {
            if a.isEmpty { EmptyState(.album, "No albums yet", "Songs that share an album name are grouped here.") }
            CardGrid(cards: (newest ? a.sorted { $0.addedAt > $1.addedAt } : a).map { Card($0) })
        }
    }
}
struct ArtistsScreen: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let a = app.library.shelves.artists
        Page("Artists", subtitle: Format.count(a.count, "artist")) {
            if a.isEmpty { EmptyState(.artist, "No artists yet", "Artists come from your songs’ details.") }
            LazyVStack(spacing: 7) { ForEach(Array(a.enumerated()), id: \.element.id) { i, r in
                Button { Haptics.tap(); app.open(.artist(r.id)) } label: { HStack(spacing: 12) { ArtworkView(name: r.artwork, seed: r.name, glyph: .artist, look: .row).frame(width: 46, height: 46); Text(r.name).voice(.body).inked().lineLimit(1); Spacer(); Text("\(r.tracks.count)").voice(.numeral).inked(.soft) }.frame(minHeight: 60).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("\(r.name), \(Format.count(r.tracks.count, "song"))").accessibilityAddTraits(.isButton)
                    .modifier(RowSurface(index: i, count: a.count))
            } }
        }
    }
}

/// Cover, title and actions at the top of an album, artist or playlist.
private struct Banner: View {
    let title: String, subtitle: String, artwork: String?, glyph: Glyph
    let tracks: [Track]
    var body: some View {
        HStack(spacing: 18) {
            ArtworkView(name: artwork, seed: title, glyph: glyph).frame(width: 136, height: 136)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).voice(.heading, size: 23).inked().lineLimit(4).minimumScaleFactor(0.6); Text(subtitle).voice(.body).inked(.soft).lineLimit(2)
                Text("\(Format.count(tracks.count, "song")) · \(Format.long(tracks.reduce(0) { $0 + $1.duration }))").voice(.caption).inked(.soft)
            }
            Spacer(minLength: 0)
        }.padding(.vertical, 6).accessibilityElement(children: .combine)
    }
}

struct AlbumScreen: View {
    let id: String
    @Environment(AppModel.self) private var app
    @State private var selection: Set<UUID>?
    var body: some View {
        // An album of one still opens, so look past the shelf of full albums.
        let a = app.library.shelves.albums.first { $0.id == id } ?? app.library.snapshot.songs.lazy.compactMap { app.library.snapshot.album(containing: $0) }.first { $0.id == id }
        Page("Album", actions: { if let a { GlyphButton(.edit, "Edit album", size: 40) { app.sheet = .edit(a.tracks.map(\.id)) } } }) {
            if let a {
                Banner(title: a.title, subtitle: [a.artist, a.year.map(String.init)].compactMap { $0 }.joined(separator: " · "), artwork: a.artwork, glyph: .album, tracks: a.tracks)
                ListTools(tracks: a.tracks, selection: $selection); SelectionBar(all: a.tracks, selection: $selection)
                TrackList(a.tracks, numbered: true, showsArtist: Set(a.tracks.map(\.artist)).count > 1, selection: $selection)
            } else { EmptyState(.album, "Album not found", "Its songs may have been moved, renamed or removed.") }
        }
    }
}
struct ArtistScreen: View {
    let id: String
    @Environment(AppModel.self) private var app
    @State private var selection: Set<UUID>?
    var body: some View {
        let a = app.library.shelves.artists.first { $0.id == id }
        Page("Artist") {
            if let a {
                Banner(title: a.name, subtitle: "", artwork: a.artwork, glyph: .artist, tracks: a.tracks)
                ListTools(tracks: a.tracks, selection: $selection); SelectionBar(all: a.tracks, selection: $selection)
                let albums = app.library.shelves.albums.filter { b in b.tracks.contains { $0.artist == a.name || $0.albumArtist == a.name } }
                if !albums.isEmpty { Text("Albums").voice(.heading).inked(); CardGrid(cards: albums.map { Card($0) }); Text("Songs").voice(.heading).inked() }
                TrackList(a.tracks, showsArtist: false, selection: $selection)
            } else { EmptyState(.artist, "Artist not found", "Their songs may have been renamed or removed.") }
        }
    }
}

struct ContainersScreen: View {
    let kind: ContainerKind
    @Environment(AppModel.self) private var app
    var body: some View {
        let s = app.library.snapshot, c = s.containers.filter { $0.kind == kind && (kind != .folder || $0.parentID == nil) }
        Page(kind == .smart ? "Smart Collections" : kind.title + "s", subtitle: Format.count(c.count, kind.title.lowercased()), actions: { GlyphButton(.add, "New \(kind.title)", role: .primary, size: 44) { app.sheet = kind == .smart ? .smart(nil) : .create(kind, parent: nil, tracks: []) }.accessibilityIdentifier("new-container") }) {
            if c.isEmpty {
                EmptyState(kind.glyph, "No \(kind == .smart ? "smart collections" : kind.title.lowercased() + "s") yet", { switch kind { case .folder: "Folders hold songs and other folders, like on a desk."; case .project: "Projects keep a work in progress together: mixes, ideas and versions."; case .playlist: "Playlists keep songs in the order you choose."; case .collection: "Collections group songs without an order, for a mood or a shelf."; case .smart: "Smart collections fill themselves from rules you set." } }(), action: ("New \(kind.title)", { app.sheet = kind == .smart ? .smart(nil) : .create(kind, parent: nil, tracks: []) }))
            }
            CardGrid(cards: c.map { Card($0, s) })
            if kind == .smart {
                let have = Set(c.map(\.name)), more = SmartQuery.builtIn.filter { !have.contains($0.name) }
                if !more.isEmpty { PanelView("Ideas", glyph: .smart) { VStack(spacing: 8) { ForEach(more, id: \.name) { m in TextButton("Add \(m.name)", .add, wide: true) { Task { await app.library.create(.smart, m.name, query: m.query) } } } } } }
            }
        }
    }
}

struct ContainerScreen: View {
    let id: UUID
    @Environment(AppModel.self) private var app
    @State private var selection: Set<UUID>?
    @State private var deleting = false
    var body: some View {
        let s = app.library.snapshot
        if let c = s.container(id) {
            let tracks = s.contents(of: c), inside = s.containers.filter { $0.parentID == id }, trail = s.path(to: id).dropLast()
            Page(c.kind.title, actions: {
                if c.kind != .smart { GlyphButton(.add, "Add", size: 40) { if c.kind == .folder { app.choosingFiles = true } else { app.sheet = .addTo([]); app.pickTarget = c.id } } }
                menu(c, tracks)
            }) {
                if !trail.isEmpty {
                    ScrollView(.horizontal) { HStack(spacing: 4) { ForEach(Array(trail)) { p in Button { app.open(.container(p.id)) } label: { Text(p.name + "  ›").voice(.caption).inked(.accent).frame(minHeight: 44) }.buttonStyle(.plain) } } }.scrollIndicators(.hidden)
                }
                Banner(title: c.name, subtitle: c.details, artwork: c.artwork ?? tracks.lazy.compactMap(\.artwork).first, glyph: c.kind.glyph, tracks: tracks)
                if !inside.isEmpty { CardGrid(cards: inside.map { Card($0, s) }) }
                if tracks.isEmpty {
                    if inside.isEmpty { EmptyState(c.kind.glyph, "Empty for now", c.kind == .smart ? "No songs match its rules." : c.kind == .folder ? "Import music here, or move songs in from anywhere with “Add to…”." : "Add songs from anywhere with “Add to…”.", action: c.kind == .folder ? ("Import Here", { app.choosingFiles = true }) : c.kind == .smart ? ("Edit Rules", { app.sheet = .smart(c.id) }) : ("Choose Songs", { app.pickTarget = c.id; app.sheet = .addTo([]) })) }
                } else {
                    ListTools(tracks: tracks, selection: $selection); SelectionBar(all: tracks, container: c, selection: $selection)
                    TrackList(tracks, in: c, selection: $selection)
                }
            }
            .confirmationDialog("Delete “\(c.name)”?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete \(c.kind.title)", role: .destructive) { app.back(); app.library.change { try await $0.deleteContainer(c.id) } }
            } message: { Text(c.kind == .folder ? "Songs and folders inside move up one level. No music is deleted." : "The songs stay in your library.") }
        } else { Page("Not Found") { EmptyState(.folder, "This is gone", "It was deleted or merged.") } }
    }
    private func menu(_ c: Container, _ t: [Track]) -> some View {
        Menu {
            Button { app.sheet = .rename(c.id) } label: { Label("Edit Name and Cover", systemImage: "pencil") }
            if c.kind == .smart { Button { app.sheet = .smart(c.id) } label: { Label("Edit Rules", systemImage: "line.3.horizontal.decrease.circle") } }
            if c.kind != .smart, c.kind != .folder, t.count > 1 { Button { app.sheet = .arrange(c.id) } label: { Label("Rearrange", systemImage: "arrow.up.arrow.down") } }
            if c.kind != .smart { Button { app.sheet = .moveFolder(c.id) } label: { Label("Move to Folder…", systemImage: "folder") } }
            if c.kind == .folder { Button { app.sheet = .create(.folder, parent: c.id, tracks: []) } label: { Label("New Folder Inside", systemImage: "folder.badge.plus") }; Button { app.sheet = .create(.project, parent: c.id, tracks: []) } label: { Label("New Project Inside", systemImage: "shippingbox") } }
            if c.kind == .smart || c.kind == .folder, !t.isEmpty { Button { app.sheet = .create(.playlist, parent: nil, tracks: t.map(\.id)) } label: { Label("Save as Playlist", systemImage: "music.note.list") } }
            Divider()
            Button(role: .destructive) { deleting = true } label: { Label("Delete…", systemImage: "trash") }
        } label: { Icon(.more).inked().frame(width: 44, height: 44) }.accessibilityLabel("\(c.kind.title) actions")
    }
}

struct HistoryScreen: View {
    @Environment(AppModel.self) private var app
    @State private var events: [PlayEvent] = []
    @State private var asking = false
    var body: some View {
        let days = Dictionary(grouping: events) { Calendar.current.startOfDay(for: $0.startedAt) }.sorted { $0.key > $1.key }
        Page("History", actions: { if !events.isEmpty { TextButton("Clear") { asking = true } } }) {
            if events.isEmpty { EmptyState(.history, "No listening yet", "Songs you play show up here. History stays on this iPhone.") }
            ForEach(days, id: \.key) { d in
                Text(d.key.formatted(date: .complete, time: .omitted)).voice(.heading, size: 17).inked()
                let rows = d.value.compactMap { e in app.library.snapshot.track(e.trackID).map { (e, $0) } }
                VStack(spacing: 0) { ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    Button { app.player.play(rows.map(\.1), at: i) } label: { HStack { ArtworkView(name: r.1.artwork, seed: r.1.title, look: .row).frame(width: 38, height: 38); VStack(alignment: .leading) { Text(r.1.title).voice(.body).inked().lineLimit(1); Text("\(r.1.displayArtist) · \(Format.time(r.0.seconds)) heard").voice(.caption).inked(.soft).lineLimit(1) }; Spacer(); Text(r.0.startedAt, format: .dateTime.hour().minute()).voice(.numeral).inked(.soft) }.frame(minHeight: 54).contentShape(Rectangle()) }.buttonStyle(.plain).modifier(RowSurface(index: i, count: rows.count))
                } }
            }
        }
        .task(id: app.player.current?.id) { events = (try? await app.library.store.history()) ?? [] }
        .confirmationDialog("Clear listening history?", isPresented: $asking, titleVisibility: .visible) { Button("Clear History and Stats", role: .destructive) { app.library.change { try await $0.clearHistory() }; events = [] } } message: { Text("This also resets listening statistics. Songs are not affected.") }
    }
}

struct SearchScreen: View {
    @Environment(AppModel.self) private var app
    @State private var text = ""
    @State private var songs: [Track] = []
    @State private var selection: Set<UUID>?
    @FocusState private var focused: Bool
    var body: some View {
        let q = text.searchFolded, snap = app.library.snapshot
        Page("Search") {
            ThemedField("Songs, artists, albums, folders", $text).focused($focused).submitLabel(.search).autocorrectionDisabled().accessibilityIdentifier("search-field")
            if !q.isEmpty {
                let albums = app.library.shelves.albums.filter { $0.title.searchFolded.contains(q) }.prefix(6).map { Card($0) }, artists = app.library.shelves.artists.filter { $0.name.searchFolded.contains(q) }.prefix(6).map { Card($0) }, boxes = snap.containers.filter { $0.name.searchFolded.contains(q) }.prefix(6).map { Card($0, snap) }
                if songs.isEmpty, albums.isEmpty, artists.isEmpty, boxes.isEmpty { EmptyState(.search, "No results", "Nothing in your library matches “\(text)”.") }
                group("Artists", artists); group("Albums", albums); group("Folders and Lists", boxes)
                if !songs.isEmpty { HStack { Text("Songs").voice(.heading).inked(); Spacer(); TextButton("Select", active: selection != nil) { selection = selection == nil ? [] : nil } }; SelectionBar(all: songs, selection: $selection); TrackList(songs, selection: $selection) }
            }
        }
        .task(id: text) { try? await Task.sleep(for: .milliseconds(120)); guard !Task.isCancelled else { return }; let s = snap, t = text; let r = await Task.detached { t.isEmpty ? [] : s.search(t, limit: 200) }.value; if !Task.isCancelled { songs = r } }
        .task { try? await Task.sleep(for: .milliseconds(500)); focused = true }
    }
    @ViewBuilder private func group(_ t: String, _ c: [Card]) -> some View {
        if !c.isEmpty { Text(t).voice(.heading).inked(); ScrollView(.horizontal) { LazyHStack(alignment: .top, spacing: 14) { ForEach(c) { CardView(card: $0, width: 112) } }.padding(.vertical, 6) }.scrollIndicators(.hidden).scrollClipDisabled() }
    }
}

struct DuplicatesScreen: View {
    @Environment(AppModel.self) private var app
    @State private var groups: [DuplicateGroup]?
    var body: some View {
        Page("Duplicates", subtitle: groups.map { Format.count($0.count, "group") }) {
            if let groups {
                if groups.isEmpty { EmptyState(.check, "No duplicates", "Every song in your library is different.") }
                ForEach(groups) { g in
                    PanelView(g.reason == .identicalAudio ? "Same file" : "Same song", glyph: .duplicate) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(g.reason == .identicalAudio ? "These files are identical, byte for byte." : "Same title, artist and nearly the same length. They may be different masters.").voice(.caption).inked(.soft)
                            ForEach(g.tracks) { t in
                                HStack(alignment: .top, spacing: 10) {
                                    BareButton(app.player.current?.id == t.id && app.player.isPlaying ? .pause : .play, "Play \(t.title)") { if app.player.current?.id == t.id { app.player.toggle() } else { app.player.play([t]) } }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(t.title).voice(.label).inked(); Text("\(t.displayArtist)\(t.album.isEmpty ? "" : " · \(t.album)")").voice(.caption).inked(.soft)
                                        Text("\(t.format.uppercased()) · \(String(format: "%g", t.sampleRate / 1000)) kHz\(t.bitDepth.map { " · \($0)-bit" } ?? "") · \(Format.bytes(t.fileSize)) · \(Format.precise(t.duration))").voice(.numeral).inked(.soft)
                                        Text("Added \(t.addedAt.formatted(date: .abbreviated, time: .omitted)) · \(Format.count(t.playCount, "play"))").voice(.caption).inked(.soft)
                                    }
                                    Spacer(minLength: 0); BareButton(.trash, "Move \(t.title) to Trash") { app.library.trash([t.id]) }
                                }
                            }
                            HStack { TextButton("Compare by Ear", .compare) { app.sheet = .compare(Array(g.tracks.prefix(4)).map(\.id)) }; if g.reason == .sameSong { TextButton("Keep as Versions") { let ids = g.tracks.map(\.id); app.library.change { try await $0.link(ids) } } } }
                        }
                    }
                }
            } else { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
        }.task(id: app.library.snapshot.songs.count) { let s = app.library.snapshot; groups = await Task.detached { s.duplicates() }.value }
    }
}

struct TrashScreen: View {
    @Environment(AppModel.self) private var app
    @State private var selection: Set<UUID>? = []
    @State private var asking = false
    var body: some View {
        let t = app.library.snapshot.trash, chosen = t.filter { selection?.contains($0.id) ?? false }, scope = chosen.isEmpty ? t : chosen
        Page("Trash", subtitle: t.isEmpty ? nil : "\(Format.count(t.count, "song")) · \(Format.bytes(t.reduce(0) { $0 + $1.fileSize }))") {
            if t.isEmpty { EmptyState(.trash, "Trash is empty", "Removed songs wait here for 30 days before they are deleted for good.") } else {
                Text("Songs are deleted for good 30 days after they arrive here.").voice(.caption).inked(.soft)
                HStack { TextButton(chosen.isEmpty ? "Restore All" : "Restore \(chosen.count)", .undo, role: .primary, wide: true) { app.library.restore(scope.map(\.id)); selection = [] }; TextButton(chosen.isEmpty ? "Delete All…" : "Delete \(chosen.count)…", .trash, wide: true) { asking = true } }
                TrackList(t, selection: $selection)
            }
        }
        .confirmationDialog("Delete \(Format.count(scope.count, "song")) for good?", isPresented: $asking, titleVisibility: .visible) { Button("Delete", role: .destructive) { let ids = scope.map(\.id); selection = []; Task { await app.library.erase(ids) } } } message: { Text("The audio files are removed from this iPhone. This can’t be undone.") }
    }
}
