import AVFoundation
import CryptoKit
import Observation
import StarLibrary

/// Brings files into the library: checks them, copies them, reads their tags. Originals are only ever read.
@MainActor @Observable
final class Importer {
    enum State: Equatable { case waiting, working, done(UUID), duplicate(UUID), failed(String) }
    struct Item: Identifiable { let id = UUID(); var name: String; var url: URL; var folder: [String]; var state = State.waiting }
    private(set) var items: [Item] = []
    private(set) var running = false
    var isPresented = false
    /// Set by the sheet once it is on screen.
    @ObservationIgnored var seen = false
    /// Called with the outcome when the sheet is not on screen at the end, so that no import ends unnoticed.
    @ObservationIgnored var onUnseen: ((String, Bool) -> Void)?
    @ObservationIgnored private let library: Library
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var enriching: Task<Void, Never>?

    init(library: Library) { self.library = library }

    var finished: Int { items.count { $0.state != .waiting && $0.state != .working } }
    var failures: [Item] { items.filter { if case .failed = $0.state { true } else { false } } }
    var duplicates: [Item] { items.filter { if case .duplicate = $0.state { true } else { false } } }
    var progress: Double { items.isEmpty ? 0 : Double(finished) / Double(items.count) }

    nonisolated static let extensions: Set<String> = ["mp3", "m4a", "aac", "mp4", "wav", "wave", "aif", "aiff", "aifc", "flac", "caf"]
    nonisolated static let types = [UTType.audio, .folder, .mp3, .mpeg4Audio, .wav, .aiff, UTType("org.xiph.flac"), UTType("com.apple.coreaudio-format")].compactMap { $0 }

    /// Accepts files and folders. With `keepFolders`, the folder structure is recreated in the library. `copies` says that the files were
    /// made for this app by the picker and can go once they are in the library; anything else is somebody's original and only read.
    func add(_ urls: [URL], into folder: UUID? = nil, keepFolders: Bool = true, copies: Bool = false) {
        if !running { items = [] }
        seen = isPresented && seen
        // Two things cannot be shown at once: the work starts now, its sheet follows when the picker has gone.
        let showing = Task { await FilePicker.closed(); isPresented = true }
        let previous = task
        running = true
        // Permission is taken before anything else can end it.
        let access = urls.filter { $0.startAccessingSecurityScopedResource() }
        task = Task {
            await previous?.value
            StartupLog.note("files: import begins, \(urls.count) chosen, \(access.count) with borrowed access, \(urls.count { Self.isOurs($0, copies) }) copies")
            let found = await Task.detached { urls.flatMap { Self.expand($0) } }.value
            if found.isEmpty { items.append(Item(name: urls.first?.lastPathComponent ?? "Selection", url: urls.first ?? URL.homeDirectory, folder: [], state: .failed("No supported audio files were found."))) }
            let first = items.count
            items += found.map { Item(name: $0.url.lastPathComponent, url: $0.url, folder: $0.folder) }
            var folders: [[String]: UUID?] = [[]: folder], added: [UUID] = []
            let paths = library.paths, store = library.store, art = library.artwork
            for i in first..<items.count where items[i].state == .waiting {
                if Task.isCancelled { items[i].state = .failed("Cancelled."); continue }
                items[i].state = .working
                let it = items[i]
                let target = keepFolders ? await place(it.folder, &folders) : folder
                do {
                    let r = try await Task.detached(priority: .userInitiated) { try await Self.ingest(it.url, folder: target, paths: paths, store: store, artwork: art) }.value
                    switch r { case .added(let id): items[i].state = .done(id); added.append(id); case .duplicate(let id): items[i].state = .duplicate(id) }
                } catch {
                    items[i].state = .failed(error.localizedDescription)
                    let e = error as NSError; StartupLog.note("files: FAILED, \(it.url.pathExtension), \(error is Problem ? error.localizedDescription : "\(e.domain) \(e.code)")")
                }
                // The system's copy has done its job; keeping it would take the space twice.
                if Self.isOurs(it.url, copies) { try? FileManager.default.removeItem(at: it.url) }
                if i % 25 == 24 { await library.refresh() }
            }
            access.forEach { $0.stopAccessingSecurityScopedResource() }
            Self.discard(urls, copies)
            await library.refresh()
            running = false
            StartupLog.note("files: import ends, \(added.count) added, \(duplicates.count) already there, \(failures.count) failed, library has \(library.snapshot.songs.count)")
            enrich(added)
            await showing.value
            for _ in 0..<30 where !seen { try? await Task.sleep(for: .milliseconds(100)) }
            guard !running, !seen || !isPresented else { return }
            if !seen { StartupLog.note("files: the import sheet could not be shown") }
            isPresented = false; onUnseen?(summary, !failures.isEmpty)
        }
    }

    /// The outcome in one line.
    var summary: String {
        let n = items.count { if case .done = $0.state { true } else { false } }
        var s = ["\(Format.count(n, "song")) added"]
        if !duplicates.isEmpty { s.append("\(duplicates.count) already in your library") }
        if let f = failures.first, case .failed(let why) = f.state { s.append("\(failures.count) could not be added. \(f.name): \(why)") }
        return s.joined(separator: ", ")
    }

    /// Whether a file was made for this app: a copy from the picker in the temporary folder, or something handed over by AirDrop or the share sheet.
    nonisolated static func isOurs(_ u: URL, _ copies: Bool) -> Bool {
        func inside(_ d: URL) -> Bool { u.resolvingSymlinksInPath().path.hasPrefix(d.resolvingSymlinksInPath().path + "/") }
        return copies && inside(FileManager.default.temporaryDirectory) || inside(URL.documentsDirectory.appending(path: "Inbox", directoryHint: .isDirectory))
    }
    nonisolated static func discard(_ urls: [URL], _ copies: Bool) { for u in urls where isOurs(u, copies) { try? FileManager.default.removeItem(at: u) } }

    func cancel() { task?.cancel() }

    private func place(_ path: [String], _ known: inout [[String]: UUID?]) async -> UUID? {
        if let k = known[path] { return k }
        let parent = await place(Array(path.dropLast()), &known)
        let name = path.last!
        let id: UUID?
        if let c = library.snapshot.children(of: parent).first(where: { $0.name.searchFolded == name.searchFolded }) { id = c.id } else { id = await library.create(.folder, name, in: parent) }
        known[path] = id
        return id
    }

    /// Fills in tempo and key once the songs are already playable.
    func enrich(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        let before = enriching, library = library
        enriching = Task(priority: .utility) {
            await before?.value
            for (n, id) in ids.enumerated() {
                guard let t = library.snapshot.track(id), let r = try? await library.analysis.analyse(library.url(t), music: t.bpm == nil || t.key == nil) else { continue }
                if r.bpm != nil || r.key != nil {
                    _ = try? await library.store.update([id], touch: false) { if $0.bpm == nil { $0.bpm = r.bpm }; if $0.key == nil { $0.key = r.key } }
                }
                if n % 20 == 19 || n == ids.count - 1 { await library.refresh() }
            }
        }
    }

    // MARK: Work off the main thread

    enum Outcome: Sendable { case added(UUID), duplicate(UUID) }

    private nonisolated static func expand(_ url: URL) -> [(url: URL, folder: [String])] {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else { return [(url, [])] }
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        let root = url.deletingLastPathComponent().standardizedFileURL.pathComponents.count
        return e.compactMap { $0 as? URL }.filter { extensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
            .map { ($0, Array($0.standardizedFileURL.pathComponents.dropFirst(root).dropLast())) }
    }

    /// Copies while hashing, so large files are read exactly once.
    private nonisolated static func copy(_ from: URL, to: URL) throws -> (hash: String, size: Int64) {
        FileManager.default.createFile(atPath: to.path, contents: nil)
        let i = try FileHandle(forReadingFrom: from), o = try FileHandle(forWritingTo: to)
        defer { try? i.close(); try? o.close() }
        var sha = SHA256(), n: Int64 = 0
        while true {
            let more = try autoreleasepool { () -> Bool in
                guard let d = try i.read(upToCount: 1 << 20), !d.isEmpty else { return false }
                sha.update(data: d); try o.write(contentsOf: d); n += Int64(d.count); return true
            }
            if !more { break }
        }
        // On disk before the library is told about it.
        try o.synchronize()
        return (sha.finalize().map { String(format: "%02x", $0) }.joined(), n)
    }

    nonisolated static func ingest(_ url: URL, folder: UUID?, paths: Paths, store: LibraryStore, artwork: ArtworkStore) async throws -> Outcome {
        let work = paths.work.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: work) }
        var failure: NSError?, result: Result<(hash: String, size: Int64), Error>?
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // Coordination makes iCloud and other providers deliver the file first.
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &failure) { u in
            result = Result {
                let size = Int64((try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
                guard size == 0 || Paths.freeSpace == 0 || Paths.freeSpace > size + 50_000_000 else { throw Problem("There isn’t enough free space for this file (\(Format.bytes(size))).") }
                let c = try copy(u, to: work)
                guard size == 0 || c.size == size else { throw Problem("Only part of the file arrived. Check the connection and try again.") }
                return c
            }
        }
        if let failure { throw failure }
        guard let copied = try result?.get() else { throw Problem("The file could not be opened.") }
        guard copied.size > 0 else { throw Problem("The file is empty.") }
        if let old = try await store.track(hash: copied.hash) {
            if old.deletedAt != nil { try await store.restore([old.id]); return .added(old.id) }
            return .duplicate(old.id)
        }
        return .added(try await finish(work, name: url.deletingPathExtension().lastPathComponent, hash: copied.hash, size: copied.size, folder: folder, paths: paths, store: store, artwork: artwork))
    }

    private nonisolated static func describe(_ file: URL, name: String, hash: String, size: Int64) throws -> (Track, Tags, String) {
        let tags = try TagReader.read(file)
        guard let format = tags.format else { throw Problem("This isn’t a supported audio format. MP3, AAC, Apple Lossless, WAV, AIFF, FLAC and CAF work.") }
        let ext = switch format { case .mp3: "mp3"; case .aac, .alac: "m4a"; case .wav: "wav"; case .aiff: "aiff"; case .flac: "flac"; case .caf: "caf" }
        var t = Track(title: tags.title ?? "", artist: tags.artist ?? "", album: tags.album ?? "")
        if t.title.isEmpty {
            // "Artist - Title" is the usual shape of untagged files.
            let p = name.components(separatedBy: " - ")
            if p.count == 2, t.artist.isEmpty, Int(p[0]) == nil { t.artist = p[0].trimmingCharacters(in: .whitespaces); t.title = p[1].trimmingCharacters(in: .whitespaces) } else { t.title = name }
        }
        t.albumArtist = tags.albumArtist ?? ""; t.genre = tags.genre ?? ""; t.trackNumber = tags.trackNumber; t.discNumber = tags.discNumber
        t.year = tags.year; t.bpm = tags.bpm; t.key = tags.key; t.format = format.rawValue; t.bitDepth = tags.bitDepth
        t.contentHash = hash; t.fileSize = size
        return (t, tags, ext)
    }

    /// Opens the audio for real before accepting it.
    private nonisolated static func measure(_ t: inout Track, _ url: URL) throws {
        let f = try PlaybackEngine.open(url)
        t.duration = Double(f.length) / f.processingFormat.sampleRate
        t.sampleRate = f.fileFormat.sampleRate; t.channels = Int(f.fileFormat.channelCount)
        guard let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 4096) else { return }
        do { try f.read(into: b) } catch { throw Problem("This file can’t be decoded. It may be damaged or protected.") }
        guard b.frameLength > 0 else { throw Problem("This file contains no audio.") }
    }

    private nonisolated static func finish(_ work: URL, name: String, hash: String, size: Int64, folder: UUID?, paths: Paths, store: LibraryStore, artwork: ArtworkStore) async throws -> UUID {
        var (t, tags, ext) = try describe(work, name: name, hash: hash, size: size)
        if tags.format == .aac, let h = try? FileHandle(forReadingFrom: work), let d = try? h.read(upToCount: 2), d.count == 2, d[0] == 0xff { ext = "aac" }
        t.fileName = "\(t.id.uuidString).\(ext)"
        let dest = paths.media.appending(path: t.fileName)
        try FileManager.default.moveItem(at: work, to: dest)
        do {
            try measure(&t, dest)
            t.artwork = tags.artwork.flatMap { try? artwork.save($0) }
            t.folderID = folder
            try await store.save([t])
        } catch { try? FileManager.default.removeItem(at: dest); throw error }
        return t.id
    }

    private nonisolated static func digest(_ u: URL) throws -> (String, Int64) {
        let h = try FileHandle(forReadingFrom: u); defer { try? h.close() }
        var sha = SHA256(), n: Int64 = 0
        while let d = try autoreleasepool(invoking: { try h.read(upToCount: 1 << 20) }), !d.isEmpty { sha.update(data: d); n += Int64(d.count) }
        return (sha.finalize().map { String(format: "%02x", $0) }.joined(), n)
    }

    /// Puts a file that is already in the media folder back into the database.
    nonisolated static func adopt(orphan name: String, paths: Paths, store: LibraryStore, artwork: ArtworkStore) async throws -> UUID {
        let u = paths.media.appending(path: name)
        let (hash, size) = try digest(u)
        var (t, tags, _) = try describe(u, name: "Recovered song", hash: hash, size: size)
        t.fileName = name
        try measure(&t, u)
        t.artwork = tags.artwork.flatMap { try? artwork.save($0) }
        try await store.save([t]); return t.id
    }

    /// Moves a finished recording or render into the library.
    nonisolated static func adopt(recording u: URL, name: String, folder: UUID?, at date: Date = Date(), source: TrackSource = .recording, like parent: Track? = nil, label: String = "",
                                  paths: Paths, store: LibraryStore) async throws -> UUID {
        let (hash, size) = try digest(u)
        var (t, _, ext) = try describe(u, name: name, hash: hash, size: size)
        try measure(&t, u)
        t.title = name; t.source = source; t.folderID = folder; t.addedAt = date
        if let parent {
            t.artist = parent.artist; t.album = parent.album; t.albumArtist = parent.albumArtist; t.genre = parent.genre; t.year = parent.year
            t.artwork = parent.artwork; t.trackNumber = parent.trackNumber; t.discNumber = parent.discNumber; t.key = parent.key
        }
        t.versionLabel = label
        t.fileName = "\(t.id.uuidString).\(ext)"
        let dest = paths.media.appending(path: t.fileName)
        try FileManager.default.moveItem(at: u, to: dest)
        do { try await store.save([t]) } catch { try? FileManager.default.moveItem(at: dest, to: u); throw error }
        return t.id
    }
}
