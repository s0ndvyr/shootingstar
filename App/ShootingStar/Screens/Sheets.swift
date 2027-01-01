import PhotosUI
import StarDSP
import StarLibrary
import StarThemes
import SwiftUI

/// Every sheet sits in the world it was opened from.
struct SheetView: View {
    let sheet: Sheet
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { ZStack { SceneBackdrop(); w.veil.color }.ignoresSafeArea() }
            .presentationDetents(half ? [.medium, .large] : [.large]).presentationDragIndicator(.visible).preferredColorScheme(w.scheme).tint(w.palette.accent.color)
    }
    private var half: Bool { switch sheet { case .sleep, .create, .rename: true; default: false } }
    @ViewBuilder private var content: some View {
        switch sheet {
        case .edit(let ids): EditSheet(ids: ids)
        case .addTo(let ids): if ids.isEmpty { PickSongsSheet() } else { AddToSheet(ids: ids) }
        case .create(let k, let parent, let t): NameSheet(kind: k, parent: parent, tracks: t)
        case .rename(let id): NameSheet(existing: id)
        case .smart(let id): SmartSheet(id: id)
        case .notes(let id): NotesSheet(id: id)
        case .versions(let id): VersionsSheet(id: id)
        case .export(let id): SheetPage("Export") { if let t = app.library.snapshot.track(id) { ExportForm(track: t) } }
        case .compare(let ids): CompareSheet(ids: ids)
        case .moveFolder(let id): MoveSheet(id: id)
        case .queue: VStack(spacing: 0) { SheetHead("Queue").padding(.horizontal, 18); QueueSheet() }
        case .sleep: SleepSheet()
        case .info(let id): InfoSheet(id: id)
        case .presets: PresetsSheet()
        case .arrange(let id): ArrangeSheet(id: id)
        }
    }
}
/// The world's colours without its moving parts.
private struct SceneBackdrop: View { @Environment(\.world) private var w; var body: some View { ScenePostcard(world: w) } }

struct SheetHead: View {
    let title: String
    var done: (String, () -> Void)?
    @Environment(\.dismiss) private var dismiss
    init(_ t: String, done: (String, () -> Void)? = nil) { title = t; self.done = done }
    var body: some View {
        HStack { Text(title).voice(.title, size: 26).inked().lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader); Spacer(); if let done { TextButton("Cancel") { dismiss() }; TextButton(done.0, role: .primary, action: done.1).accessibilityIdentifier("sheet-done") } else { TextButton("Done", role: .primary) { dismiss() }.accessibilityIdentifier("sheet-done") } }.padding(.top, 22).padding(.bottom, 6)
    }
}
struct SheetPage<C: View>: View {
    let title: String, done: (String, () -> Void)?
    @ViewBuilder var content: C
    init(_ t: String, done: (String, () -> Void)? = nil, @ViewBuilder content: () -> C) { title = t; self.done = done; self.content = content() }
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 14) { SheetHead(title, done: done); content }.padding(.horizontal, 18).padding(.bottom, 30) }.scrollDismissesKeyboard(.interactively) }
}

// MARK: Details

private struct EditSheet: View {
    let ids: [UUID]
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    private struct Form: Equatable { var title = "", artist = "", album = "", albumArtist = "", genre = "", year = "", track = "", disc = "", bpm = "", key = "", version = "" }
    @State private var form = Form()
    @State private var original = Form()
    @State private var art: Data??
    @State private var photo: PhotosPickerItem?
    @State private var bad: String?

    var body: some View {
        let tracks = ids.compactMap(app.library.snapshot.track), one = tracks.count == 1
        SheetPage(one ? "Edit Details" : "Edit \(tracks.count) Songs", done: ("Save", save)) {
            if !one { Text("Only the fields you change are applied to every song.").voice(.caption).inked(.soft) }
            HStack(spacing: 16) {
                ArtPreview(data: art, name: tracks.first?.artwork, seed: tracks.first?.title ?? "").frame(width: 104, height: 104)
                VStack(alignment: .leading, spacing: 8) { ArtPicker(photo: $photo) { art = .some($0) }; if art != nil || tracks.contains(where: { $0.artwork != nil }) { TextButton("Remove Cover", .trash) { art = .some(nil) } } }
            }
            if let bad { Text(bad).voice(.label).inked(.accent) }
            PanelView { VStack(spacing: 10) {
                if one { field("Title", \.title) }; field("Artist", \.artist); field("Album", \.album); field("Album artist", \.albumArtist); field("Genre", \.genre)
                HStack { field("Year", \.year, .numberPad); if one { field("Track", \.track, .numberPad) }; field("Disc", \.disc, .numberPad) }
                HStack { field("Tempo (BPM)", \.bpm, .decimalPad); field("Key", \.key) }
                if one { field("Version label", \.version) }
            } }
            Text("Details are stored in your library. The audio file itself is never rewritten.").voice(.caption).inked(.soft)
        }
        .onAppear { load(tracks) }
    }
    private func field(_ t: String, _ k: WritableKeyPath<Form, String>, _ kb: UIKeyboardType = .default) -> some View { VStack(alignment: .leading, spacing: 3) { Text(t).voice(.caption).inked(.soft); ThemedField(original[keyPath: k].isEmpty && ids.count > 1 ? "Mixed or empty" : t, Binding(get: { form[keyPath: k] }, set: { form[keyPath: k] = $0 }), keyboard: kb) } }
    private func load(_ t: [Track]) {
        func same(_ f: (Track) -> String) -> String { let s = Set(t.map(f)); return s.count == 1 ? s.first! : "" }
        original = Form(title: same(\.title), artist: same(\.artist), album: same(\.album), albumArtist: same(\.albumArtist), genre: same(\.genre), year: same { $0.year.map(String.init) ?? "" }, track: same { $0.trackNumber.map(String.init) ?? "" }, disc: same { $0.discNumber.map(String.init) ?? "" }, bpm: same { $0.bpm.map { String(format: "%g", ($0 * 100).rounded() / 100) } ?? "" }, key: same { $0.key ?? "" }, version: same(\.versionLabel))
        form = original
    }
    private func save() {
        let f = form, o = original, ids = ids
        func number(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")) }
        if f.title != o.title, f.title.trimmingCharacters(in: .whitespaces).isEmpty { bad = "A song needs a title."; return }
        for (n, v, r) in [("Year", f.year, 0...9999.0), ("Track", f.track, 0...9999), ("Disc", f.disc, 0...999), ("Tempo", f.bpm, 20...400)] where !v.isEmpty { guard let x = number(v), r.contains(x) else { bad = "\(n) must be a number\(n == "Tempo" ? " between 20 and 400" : "")."; return } }
        let bpm = number(f.bpm), year = number(f.year).map { Int($0) }, track = number(f.track).map { Int($0) }, disc = number(f.disc).map { Int($0) }
        if let art { app.library.setArtwork(art, tracks: ids) }
        if f != o {
            app.library.change { _ = try await $0.update(ids) { t in
                if f.title != o.title { t.title = f.title }; if f.artist != o.artist { t.artist = f.artist }; if f.album != o.album { t.album = f.album }; if f.albumArtist != o.albumArtist { t.albumArtist = f.albumArtist }; if f.genre != o.genre { t.genre = f.genre }
                if f.year != o.year { t.year = year }; if f.track != o.track { t.trackNumber = track }; if f.disc != o.disc { t.discNumber = disc }; if f.bpm != o.bpm { t.bpm = bpm }; if f.key != o.key { t.key = f.key.isEmpty ? nil : f.key }; if f.version != o.version { t.versionLabel = f.version }
            } }
        }
        dismiss()
    }
}

private struct ArtPreview: View {
    let data: Data??, name: String?, seed: String
    var glyph = Glyph.song
    var body: some View { if case .some(.some(let d)) = data, let i = UIImage(data: d) { Image(uiImage: i).resizable().scaledToFill().frame(width: 104, height: 104).clipShape(RoundedRectangle(cornerRadius: 8)) } else { ArtworkView(name: data == nil ? name : nil, seed: seed, glyph: glyph) } }
}
/// A picture from Photos or Files. Photos needs no library permission this way.
private struct ArtPicker: View {
    @Binding var photo: PhotosPickerItem?
    let done: (Data) -> Void
    @State private var files = false
    @Environment(AppModel.self) private var app
    var body: some View {
        HStack { PhotosPicker(selection: $photo, matching: .images) { Text("Photos…").voice(.label).inked(.accent).frame(minHeight: 44).padding(.horizontal, 6) }; Button { files = true } label: { Text("Files…").voice(.label).inked(.accent).frame(minHeight: 44).padding(.horizontal, 6) } }
            .onChange(of: photo) { guard let p = photo else { return }; Task { if let d = try? await p.loadTransferable(type: Data.self), UIImage(data: d) != nil { done(d) } else { app.say("That picture can’t be opened") } } }
            .fileImporter(isPresented: $files, allowedContentTypes: [.image]) { r in
                guard case .success(let u) = r else { return }
                let s = u.startAccessingSecurityScopedResource(); defer { if s { u.stopAccessingSecurityScopedResource() } }
                if let d = try? Data(contentsOf: u), UIImage(data: d) != nil { done(d) } else { app.say("That picture can’t be opened") }
            }
    }
}

// MARK: Folders, playlists and projects

private struct NameSheet: View {
    var kind = ContainerKind.playlist, parent: UUID?, tracks: [UUID] = [], existing: UUID?
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var details = ""
    @State private var art: Data??
    @State private var photo: PhotosPickerItem?
    @FocusState private var focused: Bool
    var body: some View {
        let c = existing.flatMap(app.library.snapshot.container), k = c?.kind ?? kind
        SheetPage(c == nil ? "New \(k.title)" : "Edit \(k.title)", done: (c == nil ? "Create" : "Save", save)) {
            HStack(spacing: 16) { ArtPreview(data: art, name: c?.artwork, seed: name.isEmpty ? k.title : name, glyph: k.glyph).frame(width: 104, height: 104); ArtPicker(photo: $photo) { art = .some($0) } }
            ThemedField("Name", $name).focused($focused).accessibilityIdentifier("name-field"); ThemedField("Description (optional)", $details, multiline: true)
            if !tracks.isEmpty { Text("\(Format.count(tracks.count, "song")) will be added.").voice(.caption).inked(.soft) }
        }.onAppear { name = c?.name ?? ""; details = c?.details ?? ""; focused = c == nil }
    }
    private func save() {
        let n = name, d = details.trimmingCharacters(in: .whitespacesAndNewlines), a = art, k = kind, p = parent, t = tracks, e = existing, lib = app.library
        dismiss()
        Task {
            var id = e
            if let e { await lib.perform { if var c = try await $0.snapshot().container(e) { let v = n.trimmingCharacters(in: .whitespaces); if !v.isEmpty { c.name = v }; c.details = d; try await $0.save(c) } } } else {
                id = await lib.create(k, n, in: p, with: t)
                if !d.isEmpty, let id { await lib.perform { if var c = try await $0.snapshot().container(id) { c.details = d; try await $0.save(c) } } }
            }
            if let a, let id { lib.setArtwork(a, container: id) }
        }
    }
}

private struct AddToSheet: View {
    let ids: [UUID]
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let s = app.library.snapshot
        SheetPage("Add \(Format.count(ids.count, "Song"))") {
            ForEach([ContainerKind.playlist, .project, .collection, .folder], id: \.self) { k in
                let c = s.containers.filter { $0.kind == k }
                PanelView(k == .folder ? "Move to folder" : k.title + "s", glyph: k.glyph) {
                    VStack(spacing: 0) {
                        ForEach(c) { x in LinkRow(k == .folder ? s.path(to: x.id).map(\.name).joined(separator: " › ") : x.name, k.glyph) { add(x) } }
                        LinkRow("New \(k.title)…", .add) { app.sheet = .create(k, parent: nil, tracks: ids) }
                    }
                }
            }
        }
    }
    private func add(_ c: Container) {
        let ids = ids, folder = c.kind == .folder
        app.library.change { if folder { try await $0.moveToFolder(ids, folder: c.id) } else { try await $0.add(ids, to: c.id) } }
        app.say(folder ? "Moved to \(c.name)" : "Added to \(c.name)"); dismiss()
    }
}

/// Choosing songs for a list that is already open.
private struct PickSongsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var chosen: Set<UUID>? = []
    var body: some View {
        let c = app.pickTarget.flatMap(app.library.snapshot.container), all = text.isEmpty ? TrackSort(.title).apply(to: app.library.snapshot.songs) : app.library.snapshot.search(text)
        SheetPage("Add to \(c?.name ?? "List")", done: ("Add \(chosen?.count ?? 0)", { if let c { let ids = app.library.snapshot.songs.map(\.id).filter { chosen!.contains($0) }; if !ids.isEmpty { app.library.change { try await $0.add(ids, to: c.id) } } }; dismiss() })) {
            ThemedField("Search songs", $text); TrackList(all, selection: $chosen)
        }
    }
}

private struct MoveSheet: View {
    let id: UUID
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let s = app.library.snapshot
        // A folder can't go inside itself or anything it contains.
        let places = s.containers.filter { f in f.kind == .folder && !s.path(to: f.id).contains { $0.id == id } }
        SheetPage("Move “\(s.container(id)?.name ?? "")”") {
            PanelView { VStack(spacing: 0) { LinkRow("Library (top level)", .library) { move(nil) }; ForEach(places) { f in LinkRow(s.path(to: f.id).map(\.name).joined(separator: " › "), .folder) { move(f.id) } } } }
        }
    }
    private func move(_ to: UUID?) { let id = id; app.library.change { try await $0.moveContainer(id, to: to) }; dismiss() }
}

private struct ArrangeSheet: View {
    let id: UUID
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @Environment(\.dismiss) private var dismiss
    @State private var order: [Track] = []
    var body: some View {
        VStack(spacing: 0) {
            SheetHead("Rearrange", done: ("Save", { let o = order.map(\.id), id = id; app.library.change { try await $0.reorder(id, o) }; dismiss() })).padding(.horizontal, 18)
            List { ForEach(order) { t in HStack { ArtworkView(name: t.artwork, seed: t.title, look: .row).frame(width: 36, height: 36); Text(t.title).voice(.body).inked().lineLimit(1) }.listRowBackground(w.panel.material.fill.average.alpha(0.55).color) }.onMove { order.move(fromOffsets: $0, toOffset: $1) } }
                .listStyle(.plain).scrollContentBackground(.hidden).environment(\.editMode, .constant(.active))
        }.onAppear { if let c = app.library.snapshot.container(id) { order = app.library.snapshot.contents(of: c) } }
    }
}

// MARK: Smart collections

extension SmartQuery.Field { var title: String { switch self { case .title: "Title"; case .artist: "Artist"; case .album: "Album"; case .genre: "Genre"; case .format: "Format"; case .key: "Key"; case .source: "Kind"; case .year: "Year"; case .bpm: "Tempo"; case .duration: "Length (seconds)"; case .playCount: "Plays"; case .sampleRate: "Sample rate"; case .bitDepth: "Bit depth"; case .addedAt: "Date added"; case .modifiedAt: "Date changed"; case .lastPlayedAt: "Last played"; case .isFavorite: "Favorite"; case .hasArtwork: "Has a cover"; case .hasBPM: "Has a tempo"; case .hasOwnSound: "Has its own sound" } } }
extension SmartQuery.Operator { var title: String { switch self { case .contains: "contains"; case .equals: "is"; case .notEquals: "is not"; case .beginsWith: "begins with"; case .greaterThan: "is more than"; case .lessThan: "is less than"; case .inLastDays: "in the last (days)"; case .notInLastDays: "not in the last (days)"; case .isTrue: "yes"; case .isFalse: "no" } } }

private struct SmartSheet: View {
    let id: UUID?
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var q = SmartQuery(rules: [.init(.genre, .contains)])
    @State private var limited = false
    var body: some View {
        let n = q.run(on: app.library.snapshot.songs).count
        SheetPage(id == nil ? "New Smart Collection" : "Edit Rules", done: ("Save", save)) {
            ThemedField("Name", $name)
            Chips([true, false], selection: $q.matchAll) { $0 ? "Match every rule" : "Match any rule" }
            ForEach($q.rules) { $r in
                PanelView { VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Menu { ForEach(SmartQuery.Field.allCases, id: \.self) { f in Button(f.title) { r.field = f; if !f.operators.contains(r.op) { r.op = f.operators[0] } } } } label: { pick(r.field.title) }
                        if r.field.kind != .flag || true { Menu { ForEach(r.field.operators, id: \.self) { o in Button(o.title) { r.op = o } } } label: { pick(r.op.title) } }
                        Spacer(minLength: 0); BareButton(.close, "Remove rule", size: 14) { q.rules.removeAll { $0.id == r.id } }
                    }
                    switch r.field.kind {
                    case .text: if r.field == .source { Chips(["imported", "recording", "render"], selection: $r.text) { $0 == "render" ? "Edited" : $0.capitalized } } else { ThemedField("Text", $r.text) }
                    case .number, .date: ThemedField("Number", Binding(get: { r.number == 0 ? "" : String(format: "%g", r.number) }, set: { r.number = Double($0.replacingOccurrences(of: ",", with: ".")) ?? 0 }), keyboard: .decimalPad)
                    case .flag: EmptyView()
                    }
                } }
            }
            TextButton("Add Rule", .add, wide: true) { q.rules.append(.init(.artist, .contains)) }
            PanelView("Order", glyph: .sort) { VStack(alignment: .leading, spacing: 8) {
                HStack { Menu { ForEach(TrackSort.Key.allCases, id: \.self) { k in Button(k.title) { q.sort.key = k } } } label: { pick("By \(q.sort.key.title)") }; TextButton(q.sort.ascending ? "Ascending" : "Descending") { q.sort.ascending.toggle() } }
                WorldToggle("Limit the number of songs", on: $limited); if limited { WorldSlider("Songs", Binding(get: { Double(q.limit ?? 50) }, set: { q.limit = Int($0) }), in: 5...500, reset: 50, log: true, step: 1, format: { "\(Int($0))" }) }
            } }.onChange(of: limited) { q.limit = limited ? q.limit ?? 50 : nil }
            Text("\(Format.count(n, "song")) match now.").voice(.label).inked()
        }.onAppear { if let c = id.flatMap(app.library.snapshot.container) { name = c.name; q = c.query ?? q; limited = q.limit != nil } }
    }
    private func pick(_ t: String) -> some View { HStack(spacing: 4) { Text(t).voice(.label).lineLimit(1); Image(systemName: "chevron.down").font(.caption2) }.inked(.accent).frame(minHeight: 44) }
    private func save() {
        let q = q, n = name, id = id, lib = app.library
        Task { if let id { await lib.perform { if var c = try await $0.snapshot().container(id) { if !n.isEmpty { c.name = n }; c.query = q; try await $0.save(c) } } } else { await lib.create(.smart, n, query: q) } }
        dismiss()
    }
}

// MARK: Song extras

extension NoteKind { var title: String { switch self { case .note: "Note"; case .mix: "Mix"; case .idea: "Idea"; case .memory: "Memory"; case .feedback: "Feedback"; case .reminder: "Reminder" } } }

private struct NotesSheet: View {
    let id: UUID
    @Environment(AppModel.self) private var app
    @State private var notes: [TrackNote] = []
    @State private var text = ""
    @State private var kind = NoteKind.note
    @State private var stamped = false
    @State private var editing: TrackNote?
    var body: some View {
        let t = app.library.snapshot.track(id), here = app.player.current?.id == id
        SheetPage("Notes") {
            if let t { Text("\(t.title) · \(t.displayArtist)").voice(.body).inked(.soft) }
            PanelView(editing == nil ? "New note" : "Edit note", glyph: .notes) { VStack(alignment: .leading, spacing: 10) {
                Chips(NoteKind.allCases, selection: $kind) { $0.title }; ThemedField("Write something", $text, multiline: true)
                if here, editing == nil { WorldToggle("Pin to this moment", Format.time(app.player.clock), on: $stamped) }
                HStack { if editing != nil { TextButton("Cancel", wide: true) { editing = nil; text = "" } }; TextButton("Save Note", .check, role: .primary, wide: true) { save(here) }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            } }
            ForEach(notes) { n in PanelView { VStack(alignment: .leading, spacing: 6) {
                HStack { Text(n.kind.title).voice(.label).inked(.accent); if let s = n.time { TextButton(Format.time(s), .play) { if let t, !here { app.player.play([t]) }; app.player.seek(s) }.accessibilityLabel("Play from \(Format.spoken(s))") }; Spacer(); BareButton(.edit, "Edit note", size: 15) { editing = n; text = n.text; kind = n.kind }; BareButton(.trash, "Delete note", size: 15) { let i = n.id; Task { await app.library.perform { try await $0.deleteNote(i) }; await load() } } }
                Text(n.text).voice(.body).inked().textSelection(.enabled); Text(n.createdAt, format: .dateTime.day().month().year().hour().minute()).voice(.caption).inked(.soft)
            } } }
        }.task { await load() }
    }
    private func load() async { notes = (try? await app.library.store.notes(for: id)) ?? [] }
    private func save(_ here: Bool) {
        var n = editing ?? TrackNote(trackID: id, kind: kind, text: text, time: here && stamped ? app.player.position : nil); n.text = text.trimmingCharacters(in: .whitespacesAndNewlines); n.kind = kind
        let x = n; text = ""; editing = nil; Task { await app.library.perform { try await $0.save(x) }; await load() }
    }
}

private struct VersionsSheet: View {
    let id: UUID
    @Environment(AppModel.self) private var app
    @State private var picking = false
    var body: some View {
        let s = app.library.snapshot, t = s.track(id), v = t.map(s.versions) ?? []
        SheetPage("Versions") {
            Text("The main version is the one shown in your library.").voice(.caption).inked(.soft)
            ForEach(v) { x in PanelView { HStack(spacing: 12) {
                BareButton(app.player.current?.id == x.id && app.player.isPlaying ? .pause : .play, "Play") { if app.player.current?.id == x.id { app.player.toggle() } else { app.player.play([x]) } }
                VStack(alignment: .leading, spacing: 2) { Text(x.versionLabel.isEmpty ? (x.source == .render ? "Edit" : "Original") : x.versionLabel).voice(.label).inked(); Text("\(Format.precise(x.duration)) · \(x.format.uppercased()) · \(x.addedAt.formatted(date: .abbreviated, time: .shortened))").voice(.caption).inked(.soft) }
                Spacer(minLength: 0)
                if x.isPrimaryVersion { Text("Main").voice(.caption).inked(.accent) }
                Menu { if !x.isPrimaryVersion { Button("Make Main Version", systemImage: "star") { app.library.change { try await $0.makePrimary(x.id) } } }; Button("Edit Details", systemImage: "pencil") { app.sheet = .edit([x.id]) }; if v.count > 1 { Button("Separate from Group", systemImage: "square.on.square.dashed") { app.library.change { try await $0.unlink(x.id) } } }; Button("Move to Trash", systemImage: "trash", role: .destructive) { app.library.trash([x.id]) } } label: { Icon(.more, size: 15).inked().frame(width: 44, height: 44) }.accessibilityLabel("Version actions")
            } } }
            if v.count > 1 { TextButton("Compare by Ear", .compare, role: .primary, wide: true) { app.sheet = .compare(v.prefix(4).map(\.id)) } }
            TextButton("Link Another Song…", .add, wide: true) { picking.toggle() }
            if picking { LinkPicker(id: id) { picking = false } }
        }
    }
}
private struct LinkPicker: View {
    let id: UUID, done: () -> Void
    @Environment(AppModel.self) private var app
    @State private var text = ""
    @State private var chosen: Set<UUID>? = []
    var body: some View {
        ThemedField("Search songs", $text)
        if let c = chosen, !c.isEmpty { TextButton("Link \(c.count)", .check, role: .primary, wide: true) { let ids = [id] + Array(c); app.library.change { try await $0.link(ids) }; done() } }
        TrackList((text.isEmpty ? app.library.shelves.added : app.library.snapshot.search(text, limit: 40)).filter { $0.id != id }, selection: $chosen)
    }
}

private struct InfoSheet: View {
    let id: UUID
    @Environment(AppModel.self) private var app
    var body: some View {
        SheetPage("File Info") { if let t = app.library.snapshot.track(id) { PanelView(t.title, glyph: .info) { VStack(spacing: 10) {
            row("Format", t.format.uppercased()); row("Sample rate", String(format: "%g kHz", t.sampleRate / 1000)); if let b = t.bitDepth { row("Bit depth", "\(b)-bit") }; row("Channels", t.channels == 1 ? "Mono" : "Stereo"); row("Length", Format.precise(t.duration)); row("Size", Format.bytes(t.fileSize))
            row("Average bit rate", t.duration > 0 ? "\(Int(Double(t.fileSize) * 8 / t.duration / 1000)) kbps" : "–"); row("Tempo", t.bpm.map { String(format: "%.1f BPM", $0) } ?? "Unknown"); row("Key", t.key ?? "Unknown"); row("Added", t.addedAt.formatted(date: .abbreviated, time: .shortened)); row("Plays", "\(t.playCount)"); row("Fingerprint", String(t.contentHash.prefix(12)))
        } } } }
    }
    private func row(_ a: String, _ b: String) -> some View { HStack { Text(a).voice(.body).inked(.soft); Spacer(); Text(b).voice(.numeral).inked().textSelection(.enabled) }.accessibilityElement(children: .combine) }
}

// MARK: Listening

private struct SleepSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var custom = 60.0
    var body: some View {
        SheetPage("Sleep Timer") {
            if case .at(let d) = app.player.sleep { HStack { Text("Fades out in").voice(.body).inked(); Text(d, style: .timer).voice(.numeral).inked(.accent) } }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) { ForEach([5.0, 10, 15, 30, 45, 60], id: \.self) { m in TextButton("\(Int(m)) min", wide: true) { set(.at(Date().addingTimeInterval(m * 60))) } } }
            TextButton("End of this song", active: app.player.sleep == .endOfSong, wide: true) { set(.endOfSong) }
            PanelView { VStack { WorldSlider("Custom", $custom, in: 1...240, reset: 60, log: true, step: 1, format: { "\(Int($0)) min" }); TextButton("Start", role: .primary, wide: true) { set(.at(Date().addingTimeInterval(custom * 60))) } } }
            if app.player.sleep != .off { TextButton("Turn Off", wide: true) { set(.off) } }
        }
    }
    private func set(_ s: Player.SleepTimer) { app.player.setSleep(s); dismiss() }
}

private struct PresetsSheet: View {
    @Environment(AppModel.self) private var app
    @State private var name = ""
    @State private var whole = false
    var body: some View {
        let d = app.player.sound
        SheetPage("Presets") {
            PanelView("Save this sound", glyph: .add) { VStack(spacing: 10) { ThemedField("Preset name", $name); Chips([false, true], selection: $whole) { $0 ? "Whole sound" : "Equalizer only" }; TextButton("Save", .check, role: .primary, wide: true) { save(d.profile) }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) } }
            let mine = app.library.presets
            if !mine.isEmpty { PanelView("Yours", glyph: .preset) { VStack(spacing: 0) { ForEach(mine) { p in HStack { LinkRow(p.name, p.kind == "eq" ? .eq : .effects) { if let s = try? JSONDecoder().decode(SoundProfile.self, from: p.payload) { SoundPreset.apply(s, .init(rawValue: p.kind) ?? .sound, to: d); app.say(p.name) } }; BareButton(.trash, "Delete \(p.name)", size: 15) { app.library.change { try await $0.deletePreset(p.id) } } } } } } }
            list("Equalizer", .equalizer, d); list("Sounds", .sound, d)
            TextButton("Start from Silence: Reset Everything", .undo, wide: true) { d.edit { $0 = SoundProfile() } }
        }
    }
    private func list(_ t: String, _ k: SoundPreset.Kind, _ d: SoundDesk) -> some View {
        PanelView(t, glyph: k == .equalizer ? .eq : .effects) { VStack(spacing: 0) { ForEach(SoundPreset.builtIn.filter { $0.kind == k }) { p in Button { Haptics.tap(); p.apply(to: d); app.say(p.name) } label: { HStack { VStack(alignment: .leading, spacing: 1) { Text(p.name).voice(.label).inked(); Text(p.detail).voice(.caption).inked(.soft) }; Spacer() }.frame(minHeight: 52).contentShape(Rectangle()) }.buttonStyle(.plain) } } }
    }
    private func save(_ p: SoundProfile) { guard let data = try? JSONEncoder().encode(p) else { return }; let x = Preset(kind: whole ? "sound" : "eq", name: name.trimmingCharacters(in: .whitespaces), payload: data); app.library.change { try await $0.save(x) }; name = ""; app.say("Preset saved") }
}

/// Switches between takes at the same moment, at matched loudness.
private struct CompareSheet: View {
    let ids: [UUID]
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @State private var matched = true
    @State private var ready = false
    var body: some View {
        let p = app.player, tracks = ids.compactMap(app.library.snapshot.track)
        SheetPage("Compare", done: nil) {
            if !ready { HStack { ProgressView(); Text("Measuring loudness…").voice(.body).inked(.soft) } } else if let c = p.comparison {
                Text("All takes run together. Tap one to hear it at the same moment.").voice(.caption).inked(.soft)
                ForEach(Array(c.tracks.enumerated()), id: \.element.id) { i, t in
                    Button { Haptics.tick(); p.listen(to: i) } label: {
                        PanelView { VStack(alignment: .leading, spacing: 7) {
                            HStack { Text(["A", "B", "C", "D"][i % 4]).voice(.title).inked(c.active == i ? .accent : .soft); VStack(alignment: .leading) { Text(t.versionLabel.isEmpty ? t.title : "\(t.title) · \(t.versionLabel)").voice(.label).inked().lineLimit(1); Text("\(t.format.uppercased()) · \(Format.precise(t.duration)) · \(c.trims[i] == 0 ? "as is" : Format.db(c.trims[i]))").voice(.caption).inked(.soft) }; Spacer(); if c.active == i { Icon(.sound, size: 17).inked(.accent) } }
                            WaveLoader(url: app.library.url(t)) { WaveThumb(wave: $0, progress: t.duration > 0 ? min(1, p.clock / t.duration) : 0) }.frame(height: 40)
                        }.opacity(c.active == i ? 1 : 0.72) }
                    }.buttonStyle(.plain).accessibilityLabel("Take \(["A", "B", "C", "D"][i % 4]), \(t.title)").accessibilityAddTraits(c.active == i ? [.isButton, .isSelected] : .isButton)
                }
                HStack(spacing: 20) { GlyphButton(p.isPlaying ? .pause : .play, p.isPlaying ? "Pause" : "Play", role: .primary, size: 64) { p.toggle() }; WorldSlider("Position", Binding(get: { p.clock }, set: { p.seek($0) }), in: 0...max(p.duration, 0.1), format: Format.time) }
                WorldToggle("Match loudness", "Louder usually sounds better. This makes it fair.", on: $matched)
            } else { EmptyState(.compare, "Nothing to compare", "Choose two to four songs.") }
        }
        .task(id: matched) { await start(tracks) }.onDisappear { p.endComparison() }
    }
    private func start(_ t: [Track]) async {
        guard t.count > 1 else { ready = true; return }
        var level: [Double] = []
        for x in t { let wave = try? await app.analysis.waveform(for: app.library.url(x)); let c = wave?.columns(600) ?? []; level.append(c.isEmpty ? 0 : 10 * log10(max(1e-9, c.reduce(0.0) { $0 + Double($1.rms * $1.rms) } / Double(c.count)))) }
        guard !Task.isCancelled else { return }
        // Only ever turn down, so matching can't clip.
        let low = level.min() ?? 0, was = app.player.comparison?.active ?? 0
        app.player.compare(t, trims: matched ? level.map { low - $0 } : t.map { _ in 0 }); app.player.listen(to: was); ready = true
    }
}

// MARK: Import

struct ImportSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let i = app.importer, added = i.items.count { if case .done = $0.state { true } else { false } }
        SheetPage(i.running ? "Importing" : "Import Finished") {
            PanelView { VStack(alignment: .leading, spacing: 10) {
                if i.running { ProgressBar(value: i.progress); Text("\(i.finished) of \(i.items.count)").voice(.numeral).inked(.soft); TextButton("Stop", wide: true) { i.cancel() } } else {
                    Text("\(Format.count(added, "song")) added").voice(.heading).inked()
                    if !i.duplicates.isEmpty { Text("\(Format.count(i.duplicates.count, "file")) already in your library").voice(.body).inked(.soft) }
                    if !i.failures.isEmpty { Text("\(Format.count(i.failures.count, "file")) could not be added").voice(.body).inked(.accent) }
                    if i.items.isEmpty { Text("No audio files were found there.").voice(.body).inked(.soft) }
                }
            } }
            LazyVStack(spacing: 0) { ForEach(Array(i.items.enumerated()), id: \.element.id) { n, x in HStack(spacing: 11) {
                switch x.state { case .waiting: Icon(.song, size: 15).inked(.soft).frame(width: 24); case .working: ProgressView().frame(width: 24); case .done: Icon(.check, size: 15).inked(.accent).frame(width: 24); case .duplicate: Icon(.duplicate, size: 15).inked(.soft).frame(width: 24); case .failed: Icon(.close, size: 14).inked(.accent).frame(width: 24) }
                VStack(alignment: .leading, spacing: 1) { Text(x.name).voice(.body).inked().lineLimit(1); if case .failed(let e) = x.state { Text(e).voice(.caption).inked(.accent) } else if case .duplicate = x.state { Text("Already in your library").voice(.caption).inked(.soft) } }; Spacer()
            }.frame(minHeight: 48).accessibilityElement(children: .combine).modifier(RowSurface(index: n, count: i.items.count)) } }
            Text("Plays MP3, AAC, Apple Lossless, WAV, AIFF, FLAC and CAF. Files are copied exactly as they are.").voice(.caption).inked(.soft)
        }.background { SceneBackdrop().ignoresSafeArea() }.presentationDetents([.medium, .large]).preferredColorScheme(app.world.scheme)
    }
}
