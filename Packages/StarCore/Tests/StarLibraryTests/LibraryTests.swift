import XCTest
@testable import StarLibrary

final class LibraryTests: XCTestCase {
    private var dir: URL!
    override func setUp() { dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    private func make(_ title: String, _ artist: String = "A", album: String = "", _ edit: (inout Track) -> Void = { _ in }) -> Track {
        var t = Track(title: title, artist: artist, album: album, duration: 200); t.fileName = UUID().uuidString + ".mp3"; edit(&t); return t
    }

    func testEverythingSurvivesReopening() async throws {
        var t = make("Song", "Björk", album: "Début") {
            $0.bpm = 121.5; $0.key = "Am"; $0.year = 1993; $0.trackNumber = 2; $0.bitDepth = 24; $0.isFavorite = true; $0.soundProfile = Data([1, 2])
            $0.loopStart = 1.5; $0.loopEnd = 9; $0.speed = 0.75; $0.pitchCents = -200; $0.gainDB = 2.5; $0.source = .recording
        }
        let parent = Container(kind: .folder, name: "Top"), child = Container(kind: .folder, name: "Inner", parentID: parent.id)
        let list = Container(kind: .playlist, name: "Mix"), smart = Container(kind: .smart, name: "Fast", query: .init(rules: [.init(.bpm, .greaterThan, number: 120)]))
        t.folderID = child.id
        do {
            let s = try LibraryStore(directory: dir)
            for c in [parent, child, list, smart] { try await s.save(c) }
            try await s.save([t]); try await s.add([t.id], to: list.id)
            try await s.save(TrackNote(trackID: t.id, kind: .mix, text: "Louder snare", time: 42))
            try await s.save(Preset(kind: "chain", name: "Warm", payload: Data([9])))
            try await s.set("theme", "aurora")
            try await s.record(.init(trackID: t.id, startedAt: Date(), seconds: 100, completed: true))
        }
        let s = try LibraryStore(directory: dir), snap = try await s.snapshot()
        XCTAssertEqual(s.opening, .normal)
        var got = snap.songs[0]
        XCTAssertEqual(got.playCount, 1); XCTAssertNotNil(got.lastPlayedAt)
        got.playCount = 0; got.lastPlayedAt = nil; got.addedAt = t.addedAt; got.modifiedAt = t.modifiedAt
        XCTAssertEqual(got, t)
        XCTAssertEqual(snap.path(to: child.id).map(\.name), ["Top", "Inner"])
        XCTAssertEqual(snap.contents(of: snap.container(list.id)!).map(\.id), [t.id]); XCTAssertEqual(snap.contents(of: snap.container(smart.id)!).map(\.id), [t.id])
        let notes = try await s.notes(for: t.id); XCTAssertEqual(notes.first?.time, 42)
        let theme = try await s.setting("theme", as: String.self); XCTAssertEqual(theme, "aurora")
        let presets = try await s.presets(); XCTAssertEqual(presets.map(\.name), ["Warm"])
    }

    func testFoldersNestMoveAndNeverTakeSongsWithThem() async throws {
        let s = try LibraryStore(directory: dir)
        let a = Container(kind: .folder, name: "A"), b = Container(kind: .folder, name: "B", parentID: a.id), c = Container(kind: .folder, name: "C", parentID: b.id)
        for x in [a, b, c] { try await s.save(x) }
        let t = make("Deep") { $0.folderID = c.id }, u = make("Mid") { $0.folderID = b.id }
        try await s.save([t, u])
        var snap = try await s.snapshot(); XCTAssertEqual(snap.deepCount(of: a.id), 2)
        do { try await s.moveContainer(a.id, to: c.id); XCTFail("a cycle must be refused") } catch is LibraryStore.InvalidMove {}
        var renamed = b; renamed.name = "Bee"; try await s.save(renamed)
        try await s.moveContainer(c.id, to: nil)
        snap = try await s.snapshot(); XCTAssertEqual(snap.children(of: nil).map(\.name), ["A", "C"]); XCTAssertEqual(snap.container(b.id)?.name, "Bee")
        try await s.moveContainer(c.id, to: b.id)
        try await s.deleteContainer(b.id)
        snap = try await s.snapshot()
        XCTAssertEqual(snap.containers.map(\.name), ["A"]); XCTAssertEqual(snap.songs.count, 2)
        XCTAssertTrue(snap.songs.allSatisfy { $0.folderID == a.id }, "songs move up to the parent")
        try await s.deleteContainer(a.id)
        snap = try await s.snapshot(); XCTAssertTrue(snap.songs.allSatisfy { $0.folderID == nil })
    }

    func testPlaylistOrderAndMembership() async throws {
        let s = try LibraryStore(directory: dir), p = Container(kind: .playlist, name: "P"), q = Container(kind: .project, name: "Q")
        let ts = (0..<5).map { make("T\($0)") }
        try await s.save(ts); try await s.save(p); try await s.save(q)
        try await s.add(ts.map(\.id), to: p.id); try await s.add([ts[2].id, ts[2].id], to: q.id)
        try await s.reorder(p.id, [4, 3, 2, 1, 0].map { ts[$0].id }); try await s.remove([ts[3].id], from: p.id)
        let snap = try await s.snapshot()
        XCTAssertEqual(snap.contents(of: p).map(\.title), ["T4", "T2", "T1", "T0"]); XCTAssertEqual(snap.contents(of: q).map(\.title), ["T2"])
    }

    func testTrashRestoreAndErase() async throws {
        let s = try LibraryStore(directory: dir), a = make("A"), b = make("B")
        try await s.save([a, b]); try await s.moveToTrash([a.id], now: Date().addingTimeInterval(-40 * 86_400))
        var snap = try await s.snapshot(); XCTAssertEqual(snap.songs.map(\.title), ["B"]); XCTAssertEqual(snap.trash.map(\.title), ["A"])
        let expired = try await s.expiredTrash(); XCTAssertEqual(expired, [a.id])
        try await s.restore([a.id]); snap = try await s.snapshot(); XCTAssertEqual(snap.songs.count, 2)
        let files = try await s.erase([a.id]); XCTAssertEqual(files, [a.fileName])
        // A file still used by another row must not be reported as removable.
        var twin = make("Twin"); twin.fileName = b.fileName; try await s.save([twin])
        let none = try await s.erase([twin.id]); XCTAssertEqual(none, [])
    }

    func testVersions() async throws {
        let s = try LibraryStore(directory: dir), a = make("Song"), b = make("Song") { $0.versionLabel = "Remastered" }, c = make("Song") { $0.versionLabel = "Instrumental" }
        try await s.save([a, b, c]); try await s.link([a.id, b.id]); try await s.link([a.id, c.id])
        var snap = try await s.snapshot()
        XCTAssertEqual(snap.songs.map(\.id), [a.id]); XCTAssertEqual(snap.versions(of: snap.track(b.id)!).count, 3)
        XCTAssertTrue(snap.duplicates().isEmpty, "versions are not duplicates")
        try await s.makePrimary(b.id); snap = try await s.snapshot(); XCTAssertEqual(snap.songs.map(\.id), [b.id])
        try await s.moveToTrash([b.id]); snap = try await s.snapshot(); XCTAssertEqual(snap.songs.count, 1, "another version steps up")
        try await s.restore([b.id]); snap = try await s.snapshot(); XCTAssertEqual(snap.songs.count, 1); XCTAssertEqual(snap.all.count, 3)
        try await s.unlink(c.id); snap = try await s.snapshot(); XCTAssertEqual(snap.songs.count, 2)
    }

    func testDuplicates() {
        let ts = [make("One") { $0.contentHash = "x" }, make("Renamed") { $0.contentHash = "x" }, make("Two", "B"), make("two", "b") { $0.duration = 201 }, make("Two", "B") { $0.duration = 320 }, make("Three")]
        let d = LibrarySnapshot(tracks: ts, containers: [], members: [:]).duplicates()
        XCTAssertEqual(d.count, 2); XCTAssertEqual(d.first { $0.reason == .identicalAudio }?.tracks.count, 2); XCTAssertEqual(d.first { $0.reason == .sameSong }?.tracks.count, 2)
    }

    func testAlbumsSinglesArtistsSearchAndSort() {
        let ts = [make("Lovesong", "The Cure", album: "Disintegration") { $0.trackNumber = 2 }, make("Plainsong", "The Cure", album: "Disintegration") { $0.trackNumber = 1 },
                  make("Army of Me", "Björk", album: "Post"), make("Loose")]
        let s = LibrarySnapshot(tracks: ts, containers: [], members: [:])
        XCTAssertEqual(s.albums.map(\.title), ["Disintegration"]); XCTAssertEqual(s.albums[0].tracks.map(\.title), ["Plainsong", "Lovesong"])
        XCTAssertEqual(s.singles.map(\.title), ["Army of Me", "Loose"]); XCTAssertEqual(s.artists.map(\.name), ["A", "Björk", "The Cure"])
        XCTAssertEqual(s.search("bjork").map(\.title), ["Army of Me"]); XCTAssertEqual(s.search("cure plain").map(\.title), ["Plainsong"]); XCTAssertTrue(s.search("  ").isEmpty)
        XCTAssertEqual(TrackSort(.artist, ascending: false).apply(to: ts).first?.artist, "The Cure")
    }

    func testSmartQueries() throws {
        let now = Date()
        let ts = [make("New") { $0.bpm = 140; $0.format = "FLAC"; $0.year = 2020 }, make("Old") { $0.addedAt = now.addingTimeInterval(-90 * 86_400); $0.bpm = 90; $0.artwork = "x"; $0.isFavorite = true }, make("NoBPM", "Guest") { $0.albumArtist = "Main" }]
        func run(_ r: [SmartQuery.Rule], all: Bool = true) -> [String] { SmartQuery(rules: r, matchAll: all, sort: .init(.title)).run(on: ts, now: now).map(\.title) }
        XCTAssertEqual(run([.init(.bpm, .greaterThan, number: 100)]), ["New"]); XCTAssertEqual(run([.init(.bpm, .lessThan, number: 100)]), ["Old"])
        XCTAssertEqual(run([.init(.addedAt, .inLastDays, number: 30)]), ["New", "NoBPM"]); XCTAssertEqual(run([.init(.addedAt, .notInLastDays, number: 30)]), ["Old"])
        XCTAssertEqual(run([.init(.lastPlayedAt, .notInLastDays, number: 30)]).count, 3)
        XCTAssertEqual(run([.init(.artist, .equals, text: "main")]), ["NoBPM"]); XCTAssertEqual(run([.init(.format, .equals, text: "flac"), .init(.isFavorite, .isTrue)], all: false), ["New", "Old"])
        XCTAssertEqual(run([.init(.hasArtwork, .isFalse)]), ["New", "NoBPM"]); XCTAssertEqual(run([.init(.year, .equals, number: 2020)]), ["New"])
        let q = SmartQuery(rules: [.init(.title, .beginsWith, text: "N")], limit: 1); XCTAssertEqual(try JSONDecoder().decode(SmartQuery.self, from: JSONEncoder().encode(q)), q); XCTAssertEqual(q.run(on: ts).count, 1)
    }

    func testStatisticsComeFromRealPlays() async throws {
        let s = try LibraryStore(directory: dir), a = make("A", "X"), b = make("B", "Y"); try await s.save([a, b])
        let now = Date()
        try await s.record(.init(trackID: a.id, startedAt: now, seconds: 120, completed: true)); try await s.record(.init(trackID: a.id, startedAt: now.addingTimeInterval(-86_400 * 3), seconds: 60, completed: false))
        try await s.record(.init(trackID: b.id, startedAt: now, seconds: 200, completed: true)); try await s.record(.init(trackID: b.id, startedAt: now, seconds: 2, completed: false))
        let all = try await s.stats(in: .distantPast ... .distantFuture), day = try await s.stats(in: now.addingTimeInterval(-3_600)...now.addingTimeInterval(1))
        XCTAssertEqual(all.seconds, 380); XCTAssertEqual(all.plays, 3); XCTAssertEqual(all.songs.first?.id, a.id); XCTAssertEqual(all.artists.map(\.name), ["Y", "X"]); XCTAssertEqual(all.days.count, 2)
        XCTAssertEqual(day.seconds, 320)
        try await s.clearHistory(); let none = try await s.history(); XCTAssertTrue(none.isEmpty)
    }

    func testMigrationFromFirstSchemaKeepsMusic() async throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            let db = try Database(path: dir.appendingPathComponent("Library.sqlite").path)
            try LibraryStore.migrate(db, upTo: 1)
            XCTAssertEqual(try db.version, 1)
            try db.run("INSERT INTO tracks VALUES(?,'Old','A','','','',NULL,NULL,NULL,10,NULL,NULL,1,1,'MP3',1,44100,NULL,2,'f.mp3','h',NULL,0,NULL,'imported',NULL,'',1,7,NULL,NULL,0,NULL,NULL,NULL)", [UUID()])
        }
        let t = try await LibraryStore(directory: dir).snapshot().songs
        XCTAssertEqual(t.map(\.title), ["Old"]); XCTAssertEqual(t[0].speed, 1); XCTAssertEqual(t[0].playCount, 7)
    }

    func testRefusesLibrariesFromTheFuture() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        do { let db = try Database(path: dir.appendingPathComponent("Library.sqlite").path); try db.execute("PRAGMA user_version = 999") }
        XCTAssertThrowsError(try LibraryStore(directory: dir))
    }

    func testCorruptionRestoresTheLastBackup() async throws {
        do { let s = try LibraryStore(directory: dir); try await s.save([make("Precious")]); try await s.backup() }
        let url = dir.appendingPathComponent("Library.sqlite")
        for x in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + x) }
        try Data(repeating: 0x5a, count: 40_000).write(to: url)
        do {
            let s = try LibraryStore(directory: dir); XCTAssertEqual(s.opening, .restoredFromBackup)
            let snap = try await s.snapshot(); XCTAssertEqual(snap.songs.map(\.title), ["Precious"])
        }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: dir.path).contains { $0.hasPrefix("Damaged-") }, "the damaged file is kept")
        try FileManager.default.removeItem(at: dir.appendingPathComponent("Backups"))
        for x in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + x) }
        try Data(repeating: 1, count: 9_000).write(to: url)
        XCTAssertEqual(try LibraryStore(directory: dir).opening, .rebuilt)
    }

    func testBackupsRotate() async throws {
        let s = try LibraryStore(directory: dir)
        for i in 0..<5 { try await s.backup(now: Date(timeIntervalSince1970: 1_000_000_000 + Double(i))) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("Backups").path).count, 3)
        let last = await s.lastBackup(); XCTAssertEqual(last, Date(timeIntervalSince1970: 1_000_000_004))
    }

    func testRecordingJournal() async throws {
        do { let s = try LibraryStore(directory: dir); try await s.begin(.init(fileName: "r.caf", name: "Idea")) }
        let s = try LibraryStore(directory: dir), open = try await s.unfinishedRecordings(); XCTAssertEqual(open.map(\.name), ["Idea"])
        try await s.endRecording(open[0].id); let none = try await s.unfinishedRecordings(); XCTAssertTrue(none.isEmpty)
    }

    func testLargeLibraryStaysResponsive() async throws {
        let s = try LibraryStore(directory: dir)
        let ts = (0..<20_000).map { i in make("Track \(i) of the night", "Artist \(i % 900)", album: "Album \(i % 1_800)") { $0.trackNumber = i % 14; $0.bpm = Double(60 + i % 120) } }
        func time<T>(_ n: String, limit: Double, _ f: () async throws -> T) async rethrows -> T {
            let t = Date(), r = try await f(), d = Date().timeIntervalSince(t)
            print("20k tracks · \(n): \(Int(d * 1000)) ms"); XCTAssertLessThan(d, limit, n); return r
        }
        try await time("insert", limit: 10) { try await s.save(ts) }
        let snap = try await time("load", limit: 4) { try await s.snapshot() }
        _ = await time("search", limit: 0.5) { XCTAssertFalse(snap.search("night 1999").isEmpty) }
        _ = await time("albums", limit: 2) { XCTAssertEqual(snap.albums.count, 1_800) }
        _ = await time("sort by artist", limit: 2) { TrackSort(.artist).apply(to: snap.songs) }
        _ = await time("duplicates", limit: 3) { snap.duplicates() }
    }
}
