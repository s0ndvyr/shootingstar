import Foundation
import Observation
import StarDSP
import StarLibrary

/// Lists that take real work to derive, prepared away from the main thread.
struct Shelves: Sendable {
    var albums: [Album] = [], singles: [Track] = [], artists: [Artist] = []
    var added: [Track] = [], played: [Track] = [], favorites: [Track] = [], most: [Track] = [], recordings: [Track] = []

    init() {}
    init(_ s: LibrarySnapshot) {
        albums = s.albums; singles = s.singles; artists = s.artists
        added = Array(TrackSort(.addedAt, ascending: false).apply(to: s.songs).prefix(60))
        played = Array(TrackSort(.lastPlayedAt, ascending: false).apply(to: s.songs.filter { $0.lastPlayedAt != nil }).prefix(60))
        favorites = TrackSort(.title).apply(to: s.songs.filter(\.isFavorite))
        most = Array(TrackSort(.playCount, ascending: false).apply(to: s.songs.filter { $0.playCount > 0 }).prefix(60))
        recordings = TrackSort(.addedAt, ascending: false).apply(to: s.songs.filter { $0.source == .recording })
    }
}

/// The interface's view of the music library. All changes go through the store and come back as a new snapshot.
@MainActor @Observable
final class Library {
    private(set) var snapshot = LibrarySnapshot.empty
    private(set) var shelves = Shelves()
    private(set) var presets: [Preset] = []
    private(set) var missing: Set<UUID> = []
    private(set) var loaded = false
    /// Grows with every new snapshot, so lists know when to sort again.
    private(set) var revision = 0
    /// The last thing that went wrong, for the interface to show.
    var problem: String?

    @ObservationIgnored let store: LibraryStore
    @ObservationIgnored let paths: Paths
    @ObservationIgnored let artwork: ArtworkStore
    @ObservationIgnored let analysis: Analysis
    @ObservationIgnored private var refreshing = false
    @ObservationIgnored private var again = false
    /// Called with songs whose stored values changed.
    @ObservationIgnored var onChange: (() -> Void)?

    init(paths: Paths, artwork: ArtworkStore, analysis: Analysis) throws {
        self.paths = paths; self.artwork = artwork; self.analysis = analysis
        store = try LibraryStore(directory: paths.database)
    }

    func refresh() async {
        if refreshing { again = true; return }
        refreshing = true
        repeat {
            again = false
            do {
                let s = try await store.snapshot()
                let d = await Task.detached(priority: .userInitiated) { Shelves(s) }.value
                snapshot = s; shelves = d; loaded = true; revision += 1
                presets = (try? await store.presets()) ?? presets
                onChange?()
            } catch { problem = error.localizedDescription }
        } while again
        refreshing = false
    }

    /// Runs a change and shows the result.
    func change(_ f: @escaping @Sendable (LibraryStore) async throws -> Void) {
        Task { await perform(f) }
    }
    @discardableResult
    func perform(_ f: @escaping @Sendable (LibraryStore) async throws -> Void) async -> Bool {
        do { try await f(store); await refresh(); return true } catch { problem = error.localizedDescription; return false }
    }

    func url(_ t: Track) -> URL { paths.media.appending(path: t.fileName) }

    // MARK: Everyday actions

    func toggleFavorite(_ ids: [UUID]) {
        let on = !ids.allSatisfy { snapshot.track($0)?.isFavorite == true }
        change { _ = try await $0.update(ids, touch: false) { $0.isFavorite = on } }
    }
    func trash(_ ids: [UUID]) { change { try await $0.moveToTrash(ids) } }
    func restore(_ ids: [UUID]) { change { try await $0.restore(ids) } }

    /// Removes songs for good, files included.
    func erase(_ ids: [UUID]) async {
        do {
            for f in try await store.erase(ids) {
                try? FileManager.default.removeItem(at: paths.media.appending(path: f))
                await analysis.forget(f)
            }
            await refresh()
        } catch { problem = error.localizedDescription }
    }

    @discardableResult
    func create(_ kind: ContainerKind, _ name: String, in parent: UUID? = nil, with tracks: [UUID] = [], query: SmartQuery? = nil) async -> UUID? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var c = Container(kind: kind, name: n.isEmpty ? "New \(kind.title)" : n, parentID: parent, query: query)
        c.position = (snapshot.containers.map(\.position).max() ?? 0) + 1
        let saved = c
        let ok = await perform {
            try await $0.save(saved)
            if !tracks.isEmpty { if kind == .folder { try await $0.moveToFolder(tracks, folder: saved.id) } else { try await $0.add(tracks, to: saved.id) } }
        }
        return ok ? saved.id : nil
    }

    func setArtwork(_ data: Data?, tracks ids: [UUID] = [], container: UUID? = nil) {
        let art = artwork
        change { store in
            let name = try data.map { try art.save($0) }
            if !ids.isEmpty { _ = try await store.update(ids) { $0.artwork = name } }
            if let container, var c = try await store.snapshot().container(container) { c.artwork = name; try await store.save(c) }
        }
    }

    // MARK: Housekeeping

    /// Repairs whatever an unexpected shutdown left behind. Audio is never deleted here.
    func recover() async -> String? {
        var recovered = 0
        let paths = paths, store = store, artwork = artwork
        for r in (try? await store.unfinishedRecordings()) ?? [] {
            let u = paths.recordings.appending(path: r.fileName)
            if FileManager.default.fileExists(atPath: u.path), (try? PlaybackEngine.open(u)) != nil {
                if (try? await Importer.adopt(recording: u, name: r.name, folder: r.folderID, at: r.startedAt, paths: paths, store: store)) != nil { recovered += 1 }
            } else { try? FileManager.default.removeItem(at: u) }
            try? await store.endRecording(r.id)
        }
        let known = (try? await store.fileNames()) ?? []
        let onDisk = Set((try? FileManager.default.contentsOfDirectory(atPath: paths.media.path)) ?? [])
        if !known.isEmpty || store.opening != .normal {
            for f in onDisk.subtracting(known) where !f.hasPrefix(".") {
                if (try? await Importer.adopt(orphan: f, paths: paths, store: store, artwork: artwork)) != nil { recovered += 1 }
            }
        }
        await refresh()
        missing = Set(snapshot.all.filter { !onDisk.contains($0.fileName) && !FileManager.default.fileExists(atPath: paths.media.appending(path: $0.fileName).path) }.map(\.id))
        if let old = try? await store.expiredTrash(), !old.isEmpty { await erase(old) }
        if (try? await store.artworkInUse()).map({ used in artwork.prune(keeping: used); return true }) == nil { problem = nil }
        if await store.lastBackup().map({ Date().timeIntervalSince($0) > 86_400 }) ?? true, !snapshot.all.isEmpty { try? await store.backup() }
        switch store.opening {
        case .normal: return recovered > 0 ? "\(Format.count(recovered, "song")) recovered after an unexpected shutdown." : nil
        case .restoredFromBackup: return "The library database was damaged and has been restored from its latest backup."
        case .rebuilt: return "The library database was damaged. Your songs were found and added again."
        }
    }
}

extension ContainerKind {
    var title: String { switch self { case .folder: "Folder"; case .project: "Project"; case .playlist: "Playlist"; case .collection: "Collection"; case .smart: "Smart Collection" } }
}
