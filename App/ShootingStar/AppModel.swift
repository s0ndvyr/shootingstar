import Observation
import StarDSP
import StarLibrary
import StarThemes
import SwiftUI
import UniformTypeIdentifiers

enum Section: String, CaseIterable, Codable, Identifiable {
    case home, library, studio, record, worlds
    var id: String { rawValue }
    var title: String { switch self { case .home: "Home"; case .library: "Library"; case .studio: "Studio"; case .record: "Record"; case .worlds: "Themes" } }
    var glyph: Glyph { switch self { case .home: .home; case .library: .library; case .studio: .studio; case .record: .record; case .worlds: .worlds } }
}

enum Route: Hashable {
    case songs, albums, singles, artists, favorites, added, history, recordings, search, stats, duplicates, trash, storage, settings, about, worlds
    case containers(ContainerKind), container(UUID), album(String), artist(String)
}

enum Sheet: Identifiable, Hashable {
    case edit([UUID]), addTo([UUID]), create(ContainerKind, parent: UUID?, tracks: [UUID]), rename(UUID), smart(UUID?), notes(UUID), versions(UUID), export(UUID), compare([UUID]), moveFolder(UUID), queue, sleep, info(UUID), presets, arrange(UUID)
    var id: String { "\(self)" }
}

enum PlayerChoice: String, Codable, CaseIterable { case world, artFirst, titleFirst, waveFirst, controlsFirst
    var title: String { switch self { case .world: "Theme’s own"; case .artFirst: "Artwork"; case .titleFirst: "Title"; case .waveFirst: "Waveform"; case .controlsFirst: "Controls" } }
}

struct AppSettings: Codable, Equatable {
    var world = WorldID.studio
    /// The colour of the Vivid style.
    var accent = Accent.rose
    var player = PlayerChoice.world
    /// nil follows the world.
    var visualizer: VisualizerKind?
    var showVisualizer = false
    var calm = false
    var haptics = true
    var keepFolders = true
    var export = ExportSettings()
    var loopLength = 2.0
    var songSort = TrackSort(.title)
    var showVersionsAsSongs = false

    init(world: WorldID = .studio) { self.world = world }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ v: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? v }
        world = get(.world, world); accent = get(.accent, accent); player = get(.player, player); visualizer = try? c.decodeIfPresent(VisualizerKind.self, forKey: .visualizer)
        showVisualizer = get(.showVisualizer, showVisualizer); calm = get(.calm, calm); haptics = get(.haptics, haptics); keepFolders = get(.keepFolders, keepFolders)
        export = get(.export, export); loopLength = get(.loopLength, loopLength); songSort = get(.songSort, songSort); showVersionsAsSongs = get(.showVersionsAsSongs, showVersionsAsSongs)
    }
}

/// Everything the interface works with, wired together once.
@MainActor @Observable
final class AppModel {
    let paths: Paths, library: Library, player: Player, importer: Importer, recorder: Recorder, stems: StemService
    @ObservationIgnored let artwork: ArtworkStore
    @ObservationIgnored let analysis: Analysis
    @ObservationIgnored let session = AudioSession()

    var settings: AppSettings { didSet { if settings != oldValue { Haptics.enabled = settings.haptics; if let d = try? JSONEncoder().encode(settings) { defaults.set(d, forKey: "settings") } } } }
    var section = Section.home
    var stacks: [Section: [Route]] = [:]
    var playerShown = false
    var sheet: Sheet?
    var notice: String?
    /// Waiting for a yes or no.
    var question: Question?
    /// The list that "Choose Songs" adds to.
    var pickTarget: UUID?
    var studioTab = StudioTab.sound
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var launched = false

    init(paths: Paths = .live, defaults: UserDefaults = .standard) throws {
        self.paths = paths; self.defaults = defaults
        let known = FileManager.default.fileExists(atPath: paths.database.path)
        StartupLog.enter(.folders); try paths.prepare()
        StartupLog.enter(.artwork); artwork = ArtworkStore(paths: paths); analysis = Analysis(paths: paths)
        StartupLog.enter(.library); library = try Library(paths: paths, artwork: artwork, analysis: analysis)
        StartupLog.enter(.sound); player = Player(library: library, session: session)
        importer = Importer(library: library)
        StartupLog.enter(.recorder); recorder = Recorder(library: library, session: session)
        StartupLog.enter(.stems); stems = StemService(paths: paths)
        StartupLog.enter(.settings); let stored = defaults.data(forKey: "settings").flatMap { try? JSONDecoder().decode(AppSettings.self, from: $0) }
        // Studio greets new listeners. Whoever had the app before, and never changed a setting, keeps the world it came with then.
        settings = stored ?? AppSettings(world: known ? .spatialGlass : .studio)
        if stored == nil, let d = try? JSONEncoder().encode(settings) { defaults.set(d, forKey: "settings") }
        Haptics.enabled = settings.haptics
        library.onChange = { [weak player] in player?.libraryChanged() }
        importer.onUnseen = { [weak self] text, failed in if failed { self?.library.problem = text } else { self?.say(text) } }
        player.isRecording = { [weak recorder] in recorder.map { $0.phase == .recording } ?? false }
        player.onInterrupt = { [weak recorder] in recorder?.interrupted() }
    }

    var world: World { World.named(settings.world, accent: settings.accent) }

    func launch() async {
        StartupLog.enter(.shown)
        StartupLog.enter(.songs); await library.refresh()
        StartupLog.enter(.recovery); notice = await library.recover(); launched = true
        StartupLog.enter(.profile); await player.sound.load()
        StartupLog.enter(.session); await player.restore()
        StartupLog.enter(.running); Touches.begin()
    }

    // MARK: Moving around

    var path: [Route] { stacks[section] ?? [] }
    func open(_ r: Route) { withWorldAnimation { stacks[section, default: []].append(r) } }
    func open(_ r: Route, in s: Section) { withWorldAnimation { section = s; if stacks[s]?.last != r { stacks[s, default: []].append(r) }; playerShown = false } }
    func back() { withWorldAnimation { _ = stacks[section]?.popLast() } }
    func go(_ s: Section) { withWorldAnimation { if s == section { stacks[s] = [] } else { section = s } } }
    /// Changes the world the way a listener sees it: the old one dissolves into the new one.
    func enter(_ w: WorldID) {
        guard w != settings.world else { return }
        Dissolve.over(isCalm ? 0.2 : 0.8) { settings.world = w }
    }
    /// Puts the Vivid style on, in this colour.
    func wear(_ a: Accent) {
        guard a != settings.accent || settings.world != .vivid else { return }
        Dissolve.over(isCalm ? 0.2 : 0.5) { var s = settings; s.accent = a; s.world = .vivid; settings = s }
    }
    func withWorldAnimation(_ f: () -> Void) { withAnimation(world.animation(calm: isCalm), f) }
    var isCalm: Bool { settings.calm || UIAccessibility.isReduceMotionEnabled }

    func say(_ s: String) { notice = s }

    /// A song opened from another app. It may be what started this one, so the library gets to finish its own repairs first.
    func receive(_ u: URL) {
        StartupLog.note("files: one handed over by another app")
        Task { while !launched { try? await Task.sleep(for: .milliseconds(50)) }; importer.add([u]) }
    }

    /// Lets the listener choose songs, or whole folders, which then go to the folder on screen.
    func chooseFiles(folders: Bool = false) {
        let folder = currentFolder
        FilePicker.choose(folders ? [.folder] : Importer.types, several: true, inPlace: folders) { [self] a in
            switch a { case .files(let u): importer.add(u, into: folder, keepFolders: settings.keepFolders, copies: !folders); case .cancelled: break; case .silence: library.problem = folders ? FilePicker.folderSilence : FilePicker.silence }
        }
    }

    /// First problem reported by any part of the app.
    var problem: String? {
        get { library.problem ?? player.problem ?? recorder.problem }
        set { if newValue == nil { library.problem = nil; player.problem = nil; recorder.problem = nil } }
    }

    func share(_ url: URL) {
        let v = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        var top = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        while let p = top?.presentedViewController { top = p }
        v.popoverPresentationController?.sourceView = top?.view
        top?.present(v, animated: true)
    }

    /// Offers the original file under a readable name.
    func shareOriginal(_ t: Track) {
        let dir = paths.work.appending(path: "share", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: dir); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let u = dir.appending(path: Paths.safeName(t.artist.isEmpty ? t.title : "\(t.artist) - \(t.title)") + "." + library.url(t).pathExtension)
        do { try FileManager.default.linkItem(at: library.url(t), to: u); share(u) } catch { library.problem = error.localizedDescription }
    }
}
