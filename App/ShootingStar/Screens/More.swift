import StarDSP
import StarLibrary
import StarThemes
import SwiftUI

// MARK: Record

struct RecordScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @State private var discarding = false
    var body: some View {
        @Bindable var r = app.recorder
        let live = r.phase == .recording || r.phase == .paused
        Page("Record", subtitle: r.phase == .recording ? "Recording" : r.phase == .paused ? "Paused" : "24-bit, uncompressed") {
            PanelView("Microphone", glyph: .mic) {
                VStack(spacing: 16) {
                    Text(Format.precise(r.elapsed)).voice(.clock).inked().lineLimit(1).minimumScaleFactor(0.5).accessibilityLabel("Length").accessibilityValue(Format.spoken(r.elapsed))
                    LiveWave(history: r.history, on: r.phase == .recording).frame(height: 96)
                    GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(w.palette.line.color); Capsule().fill(w.slider.fill.style).frame(width: g.size.width * Double(r.level)); Capsule().fill((r.peak > 0.98 ? RGBA(0xe5383b) : w.palette.second).color).frame(width: 3).offset(x: max(0, g.size.width * Double(r.peak) - 3)) } }.frame(height: 9).accessibilityElement().accessibilityLabel("Input level").accessibilityValue("\(Int(r.level * 100)) percent")
                    HStack(spacing: 26) {
                        if live {
                            GlyphButton(.trash, "Discard recording", size: 52) { discarding = true }
                            GlyphButton(r.phase == .recording ? .pause : .record, r.phase == .recording ? "Pause recording" : "Resume recording", role: .primary, size: 84) { Haptics.thud(); r.phase == .recording ? r.pause() : r.resume() }
                            GlyphButton(.check, "Save recording", size: 52) { Task { if let id = await r.finish() { app.say("Saved to your library"); if let t = app.library.snapshot.track(id) { app.player.append([t]) } } } }
                        } else {
                            GlyphButton(.record, "Start recording", role: .primary, size: 92) { Haptics.thud(); app.player.pause(); Task { await r.start() } }.disabled(r.phase == .saving).accessibilityIdentifier("record-start")
                        }
                    }.padding(.vertical, 6)
                }.frame(maxWidth: .infinity)
            }
            if r.denied { EmptyState(.mic, "Microphone access is off", "Allow it in Settings to record.", action: ("Open Settings", { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } })) }
            if !live {
                PanelView("Next take", glyph: .edit) {
                    VStack(alignment: .leading, spacing: 10) {
                        ThemedField("Name (optional)", $r.name)
                        Menu { Button("Library") { r.folder = nil }; ForEach(app.library.snapshot.containers.filter { $0.kind == .folder }) { f in Button(app.library.snapshot.path(to: f.id).map(\.name).joined(separator: " › ")) { r.folder = f.id } } } label: { HStack { Icon(.folder, size: 16).inked(.accent); Text("Save in \(r.folder.flatMap { app.library.snapshot.container($0)?.name } ?? "Library")").voice(.body).inked(); Spacer() }.frame(minHeight: 44).contentShape(Rectangle()) }
                    }
                }
            }
            let takes = app.library.shelves.recordings
            if !takes.isEmpty { HStack { Text("Takes").voice(.heading).inked(); Spacer(); TextButton("All") { app.open(.recordings, in: .library) } }; TrackList(Array(takes.prefix(6)), showsArtist: false) }
        }
        .confirmationDialog("Discard this take?", isPresented: $discarding, titleVisibility: .visible) { Button("Discard", role: .destructive) { Task { await app.recorder.discard() } } }
    }
}
private struct LiveWave: View {
    let history: [Float], on: Bool
    @Environment(\.world) private var w
    var body: some View {
        Canvas { c, s in
            let step = 4.0, n = Int(s.width / step), h = history.suffix(n)
            for (i, v) in h.enumerated() { let x = s.width - Double(h.count - i) * step, a = max(2, Double(v) * s.height); c.fill(Path(roundedRect: CGRect(x: x, y: (s.height - a) / 2, width: 2.6, height: a), cornerRadius: w.wave.kind == .blocks ? 0 : 1.3), with: .color((on ? w.palette.accent : w.palette.panelSoft).color)) }
            c.fill(Path(CGRect(x: 0, y: s.height / 2 - 0.5, width: s.width, height: 1)), with: .color(w.palette.line.color))
        }.accessibilityHidden(true)
    }
}

// MARK: Worlds

struct WorldsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        @Bindable var app = app
        Page("Worlds", subtitle: "24 places to listen") {
            ForEach(WorldCollection.allCases, id: \.self) { c in
                Text(c.rawValue).voice(.heading).inked().accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 16) {
                    ForEach(World.all.filter { $0.collection == c }) { x in
                        Button { Haptics.thud(); app.settings.world = x.id } label: { Preview(world: x, chosen: x.id == w.id) }.buttonStyle(.plain)
                            .accessibilityElement(children: .ignore).accessibilityLabel(x.name).accessibilityHint(x.tagline).accessibilityAddTraits(x.id == w.id ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("world-\(x.id.rawValue)")
                    }
                }
            }
            PanelView("Make it yours", glyph: .settings) { LookSettings() }
        }
    }
    /// A miniature built from the world's own scene, panel, type and buttons.
    private struct Preview: View {
        let world: World, chosen: Bool
        @Environment(\.world) private var w
        var body: some View {
            VStack(spacing: 7) {
                ZStack(alignment: .bottom) {
                    ScenePostcard(world: world)
                    VStack(spacing: 6) {
                        Text(world.name).font(world.type.display.font(world.id == .rococo ? 22 : 17)).foregroundStyle(world.palette.ink.color).lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center).padding(.horizontal, 5).padding(.vertical, 2).background(world.veil.mix(world.palette.backdrop, 0.5).alpha(0.45).color, in: RoundedRectangle(cornerRadius: 6))
                        Spacer()
                        HStack(spacing: 8) {
                            ForEach([Glyph.previous, .play, .next], id: \.self) { g in let c = g == .play ? world.primary : world.button, s = g == .play ? 34.0 : 25; Icon(g, size: s * 0.38).foregroundStyle(c.ink.color).frame(width: s, height: s).background { SurfaceView(c.figure, c.material) } }
                        }.padding(8).frame(maxWidth: .infinity).background { SurfaceView(world.panel.figure == .wave ? .rounded(16) : world.panel.figure, world.panel.material) }
                    }.padding(8).environment(\.world, world)
                }
                .frame(height: 188).clipShape(RoundedRectangle(cornerRadius: 14)).overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(chosen ? w.palette.accent.color : w.palette.line.color, lineWidth: chosen ? 4 : 1) }
                Text(world.tagline).voice(.caption, size: 12).inked(.soft).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
            }.contentShape(Rectangle())
        }
    }
}

private struct LookSettings: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        @Bindable var app = app
        VStack(alignment: .leading, spacing: 10) {
            Text("Player layout").voice(.label).inked(); Chips(PlayerChoice.allCases, selection: $app.settings.player) { $0.title }
            Text("Visualizer").voice(.label).inked(); Chips([nil] + VisualizerKind.allCases.map { Optional($0) }, selection: $app.settings.visualizer) { $0?.rawValue.capitalized ?? "World’s own" }
            WorldToggle("Calm mode", "Stills scenery and shortens transitions. Reduce Motion does this automatically.", on: $app.settings.calm)
            WorldToggle("Haptics", on: $app.settings.haptics)
        }
    }
}

// MARK: Stats

struct StatsScreen: View {
    private enum Span: String, CaseIterable { case week = "7 Days", month = "30 Days", year = "Year", all = "All Time", custom = "Custom" }
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @State private var span = Span.month
    @State private var from = Calendar.current.date(byAdding: .month, value: -1, to: Date())!
    @State private var to = Date()
    @State private var stats: ListeningStats?

    private var range: ClosedRange<Date> {
        let now = Date(), c = Calendar.current
        switch span {
        case .week: return c.startOfDay(for: c.date(byAdding: .day, value: -6, to: now)!)...now
        case .month: return c.startOfDay(for: c.date(byAdding: .day, value: -29, to: now)!)...now
        case .year: return c.startOfDay(for: c.date(byAdding: .year, value: -1, to: now)!)...now
        case .all: return Date(timeIntervalSince1970: 0)...now
        case .custom: let a = c.startOfDay(for: min(from, to)), b = c.date(byAdding: .day, value: 1, to: c.startOfDay(for: max(from, to)))!; return a...b
        }
    }
    var body: some View {
        Page("Listening") {
            Chips(Span.allCases, selection: $span) { $0.rawValue }
            if span == .custom { PanelView { VStack { DatePicker("From", selection: $from, in: ...Date(), displayedComponents: .date); DatePicker("To", selection: $to, in: ...Date(), displayedComponents: .date) }.voice(.body).inked() } }
            if let s = stats {
                if s.plays == 0, s.seconds < 1 { EmptyState(.stats, "Nothing to count yet", "Only real listening is counted, and it stays on this iPhone.") } else {
                    HStack(spacing: 12) { number(Format.long(s.seconds), "Listened"); number("\(s.plays)", "Plays"); number("\(s.songs.count)", "Songs") }
                    if s.days.count > 1 { PanelView("By day", glyph: .stats) { chart(s) } }
                    PanelView("Top songs", glyph: .song) { VStack(spacing: 9) { ForEach(Array(s.songs.prefix(10).enumerated()), id: \.element.id) { i, e in if let t = app.library.snapshot.track(e.id) { Button { app.player.play([t]) } label: { bar(i, t.title, t.displayArtist, e.seconds, s.songs[0].seconds, e.plays) }.buttonStyle(.plain) } } } }
                    PanelView("Top artists", glyph: .artist) { VStack(spacing: 9) { ForEach(Array(s.artists.prefix(8).enumerated()), id: \.element.id) { i, e in bar(i, e.name.isEmpty ? "Unknown Artist" : e.name, "", e.seconds, s.artists[0].seconds, e.plays) } } }
                }
            } else { ProgressView().frame(maxWidth: .infinity) }
        }.task(id: "\(span)\(from)\(to)\(app.player.current?.id.uuidString ?? "")") { stats = try? await app.library.store.stats(in: range) }
    }
    private func number(_ v: String, _ t: String) -> some View { PanelView { VStack(spacing: 2) { Text(v).voice(.heading, size: 21).inked().lineLimit(1).minimumScaleFactor(0.5); Text(t).voice(.caption).inked(.soft) }.frame(maxWidth: .infinity) }.accessibilityElement(children: .combine) }
    private func bar(_ i: Int, _ t: String, _ d: String, _ v: Double, _ top: Double, _ plays: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text("\(i + 1)").voice(.numeral).inked(.soft).frame(width: 22, alignment: .leading); Text(t).voice(.label).inked().lineLimit(1); if !d.isEmpty { Text(d).voice(.caption).inked(.soft).lineLimit(1) }; Spacer(); Text(Format.long(v)).voice(.numeral).inked(.soft).fixedSize() }
            GeometryReader { g in Capsule().fill(w.slider.fill.style).frame(width: max(3, g.size.width * v / max(top, 1))) }.frame(height: 5)
        }.contentShape(Rectangle()).accessibilityElement(children: .ignore).accessibilityLabel("\(i + 1). \(t), \(Format.long(v)), \(Format.count(plays, "play"))")
    }
    private func chart(_ s: ListeningStats) -> some View {
        // One bar per day over the whole range, silent days included; long ranges show their most recent quarter.
        let c = Calendar.current, by = Dictionary(s.days.map { (c.startOfDay(for: $0.day), $0.seconds) }, uniquingKeysWith: +), last = c.startOfDay(for: min(range.upperBound.addingTimeInterval(-1), Date())), first = max(c.startOfDay(for: range.lowerBound), s.days.map(\.day).min() ?? last)
        let n = min(91, (c.dateComponents([.day], from: first, to: last).day ?? 0) + 1), days = (0..<max(n, 1)).map { c.date(byAdding: .day, value: $0 - n + 1, to: last)! }, top = max(by.values.max() ?? 1, 60)
        return VStack(spacing: 5) {
            HStack { Spacer(); Text("Peak \(Format.long(top))").voice(.caption).inked(.soft) }
            HStack(alignment: .bottom, spacing: n > 40 ? 1 : 3) { ForEach(days, id: \.self) { d in let v = by[d] ?? 0; Rectangle().fill(v > 0 ? w.palette.accent.color : w.palette.line.color).frame(height: max(2, 104 * v / top)).frame(maxWidth: .infinity).accessibilityLabel(d.formatted(date: .abbreviated, time: .omitted)).accessibilityValue(Format.long(v)) } }.frame(height: 104, alignment: .bottom)
            HStack { Text(days.first!, format: .dateTime.month().day()); Spacer(); Text(days.last!, format: .dateTime.month().day()) }.voice(.caption).inked(.soft)
        }
    }
}

// MARK: Settings and storage

struct SettingsScreen: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        @Bindable var app = app
        Page("Settings") {
            PanelView("Appearance", glyph: .worlds) { VStack(spacing: 12) { LinkRow("World", .worlds, detail: app.world.name) { app.go(.worlds) }; LookSettings() } }
            PanelView("Importing", glyph: .importFile) { WorldToggle("Keep folder structure", "Importing a folder recreates it in your library", on: $app.settings.keepFolders) }
            PanelView("Sound", glyph: .sound) { LinkRow("Equalizer and effects", .eq) { app.studioTab = .sound; app.go(.studio) } }
            PanelView("Library", glyph: .library) { VStack(spacing: 0) { LinkRow("Storage", .storage) { app.open(.storage) }; LinkRow("Duplicates", .duplicate) { app.open(.duplicates) }; LinkRow("Trash", .trash, detail: "\(app.library.snapshot.trash.count)") { app.open(.trash) }; LinkRow("Back up library database now", .check) { Task { if await app.library.perform({ try await $0.backup() }) { app.say("Backed up") } } } } }
            LinkRow("About and licences", .info) { app.open(.about) }.modifier(RowSurface(index: 0, count: 1))
        }
    }
}

struct StorageScreen: View {
    @Environment(AppModel.self) private var app
    @State private var sizes: [Int64]?
    @State private var asking = false
    private let names = ["Music", "Artwork", "Library database", "Separated stems", "Waveforms", "Artwork thumbnails", "Temporary files"]
    var body: some View {
        Page("Storage", subtitle: "\(Format.bytes(Paths.freeSpace)) free on this iPhone") {
            PanelView("In use", glyph: .storage) {
                VStack(spacing: 11) {
                    if let s = sizes { ForEach(names.indices, id: \.self) { i in HStack { Text(names[i]).voice(.body).inked(); Spacer(); Text(Format.bytes(s[i])).voice(.numeral).inked(.soft) }.accessibilityElement(children: .combine) }; HStack { Text("Total").voice(.label).inked(); Spacer(); Text(Format.bytes(s.reduce(0, +))).voice(.numeral).inked() } } else { ProgressView().frame(maxWidth: .infinity) }
                }
            }
            PanelView("Free up space", glyph: .trash) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Waveforms, thumbnails and temporary files are made again when needed. Your music is never touched.").voice(.caption).inked(.soft)
                    TextButton("Clear Caches", wide: true) { if app.importer.running { app.say("Wait until the import has finished"); return }; Task { await app.analysis.clear(); app.artwork.clearCache(); try? FileManager.default.removeItem(at: app.paths.work); try? app.paths.prepare(); await measure(); app.say("Caches cleared") } }
                    TextButton("Delete All Separated Stems…", wide: true) { asking = true }
                }
            }
            if !app.library.missing.isEmpty { PanelView("Missing files", glyph: .info) { Text("\(Format.count(app.library.missing.count, "song")) can’t be found on disk. Import the files again to replace them.").voice(.body).inked() } }
        }.task(id: app.library.revision) { await measure() }
        .confirmationDialog("Delete all separated stems?", isPresented: $asking, titleVisibility: .visible) { Button("Delete Stems", role: .destructive) { app.player.useStems(nil); app.stems.removeAll(); Task { await measure() } } } message: { Text("You can separate songs again at any time. It takes a few minutes each.") }
    }
    private func measure() async { let p = app.paths; sizes = await Task.detached { [p.media, p.artwork, p.database, p.stems, p.waveforms, p.thumbnails, p.work].map(Paths.size) }.value }
}

struct AboutScreen: View {
    private static let licences = Bundle.main.url(forResource: "Licenses", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    @State private var legal = false
    @Environment(AppModel.self) private var app
    private func test() {
        guard !Smoothness.running else { return }
        let app = app
        Task {
            let r = await Smoothness.run(app), u = app.paths.work.appending(path: "Smoothness.txt")
            do { try Smoothness.text(r).write(to: u, atomically: true, encoding: .utf8); app.share(u) } catch { app.problem = error.localizedDescription }
        }
    }
    var body: some View {
        let i = Bundle.main.infoDictionary
        Page("About") {
            PanelView("Shooting Star", glyph: .info) { VStack(alignment: .leading, spacing: 8) { Text("Version \(i?["CFBundleShortVersionString"] as? String ?? "–") (\(i?["CFBundleVersion"] as? String ?? "–"))").voice(.body).inked(); Text("A private place for your music. No account, no ads, no tracking, and nothing leaves this iPhone unless you export or share it.").voice(.body).inked(.soft) } }
            PanelView("Startup log", glyph: .notes) { VStack(alignment: .leading, spacing: 10) { Text("Technical notes about the last ten launches, to find out why the app closed. It holds no song names. Also in the Files app, under Shooting Star.").voice(.caption).inked(.soft); TextButton("Share Startup Log", wide: true) { app.share(StartupLog.url) } } }
            PanelView("Smoothness test", glyph: .stats) { VStack(alignment: .leading, spacing: 10) { Text("Walks through the pages and all 24 worlds by itself for about two minutes and measures how evenly the screen keeps up. Leave the iPhone alone meanwhile. Nothing is sent anywhere unless you share the result.").voice(.caption).inked(.soft); TextButton("Start Test", wide: true) { test() } } }
            PanelView("Stem separation", glyph: .stems) { Text("Uses the Spleeter 4-stem model by Deezer Research, converted to Core ML. MIT License, © 2019-present Deezer SA.").voice(.body).inked() }
            PanelView("Typefaces", glyph: .notes) { Text("Orbitron, VT323, Pixelify Sans, Fredoka, Caveat, Pinyon Script, Cinzel, Syne, IM FELL English, Almendra, Chakra Petch and Quicksand, each under the SIL Open Font License 1.1.").voice(.body).inked() }
            PanelView("Licences", glyph: .notes) { VStack(alignment: .leading) { TextButton(legal ? "Hide Full Text" : "Show Full Text", wide: true) { legal.toggle() }; if legal { Text(Self.licences).font(.system(.caption, design: .monospaced)).inked().textSelection(.enabled) } } }
            PanelView("Worlds", glyph: .worlds) { Text("Every background, icon frame and control is drawn by the app. World names describe styles and eras; Shooting Star is not affiliated with or endorsed by any company they evoke.").voice(.body).inked() }
        }
    }
}
