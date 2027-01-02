import AVFoundation
import StarDSP
import StarLibrary
import XCTest
@testable import ShootingStar

@MainActor
final class LibraryFlowTests: XCTestCase {
    private func library(_ b: Sandbox) throws -> Library { try Library(paths: b.paths, artwork: ArtworkStore(paths: b.paths), analysis: Analysis(paths: b.paths)) }

    private func wait(_ what: String, _ c: @MainActor () -> Bool) async throws {
        for _ in 0..<400 { if c() { return }; try await Task.sleep(for: .milliseconds(25)) }
        XCTFail("Timed out: \(what)")
    }

    func testImportsEverySupportedFormatAndExplainsTheRest() async throws {
        let b = try Sandbox(), lib = try library(b), imp = Importer(library: lib)
        let good = ["a.mp3", "a.flac", "raw.aac", "a.m4a", "alac.m4a", "a.caf"], bad = ["unsupported.ogg", "truncated.m4a"]
        imp.add(try (good + bad).map(fixture)); try await wait("import") { !imp.running }
        XCTAssertEqual(lib.snapshot.songs.count, good.count, "\(imp.items.map { "\($0.name) \($0.state)" })")
        XCTAssertEqual(Set(imp.failures.map(\.name)), Set(bad))
        XCTAssertEqual(Set(lib.snapshot.songs.map(\.format)), ["MP3", "FLAC", "AAC", "ALAC", "CAF"])
        for t in lib.snapshot.songs { XCTAssertGreaterThan(t.duration, 0.1, t.format); XCTAssertEqual(try Data(contentsOf: lib.url(t)).count, Int(t.fileSize)) }
        // Bytes are copied, never rewritten.
        XCTAssertEqual(try Data(contentsOf: fixture("a.flac")), try Data(contentsOf: lib.url(try XCTUnwrap(lib.snapshot.songs.first { $0.format == "FLAC" }))))
        imp.add([try fixture("a.mp3")]); try await wait("second import") { !imp.running }
        XCTAssertEqual(imp.duplicates.count, 1); XCTAssertEqual(lib.snapshot.songs.count, good.count)
    }

    func testFoldersKeepTheirStructure() async throws {
        let b = try Sandbox(), lib = try library(b), imp = Importer(library: lib), root = b.paths.root.appending(path: "Demos"), deep = root.appending(path: "2024/Spring")
        try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: try b.write([noise(9_000), noise(9_000)]), to: root.appending(path: "Artist - One.wav"))
        try FileManager.default.copyItem(at: try b.write([noise(9_000, seed: 4), noise(9_000)]), to: deep.appending(path: "Two.wav"))
        imp.add([root]); try await wait("import") { !imp.running }
        let top = try XCTUnwrap(lib.snapshot.children(of: nil).first { $0.name == "Demos" })
        XCTAssertEqual(lib.snapshot.deepCount(of: top.id), 2)
        let two = try XCTUnwrap(lib.snapshot.songs.first { $0.title == "Two" }?.folderID)
        XCTAssertEqual(lib.snapshot.path(to: two).map(\.name), ["Demos", "2024", "Spring"])
        XCTAssertEqual(lib.snapshot.songs.first { $0.title == "One" }?.artist, "Artist")
    }

    /// What the picker copied for the app goes once it is in the library; a file that belongs to somebody else never does.
    func testCopiesAreClearedAndOriginalsKept() async throws {
        let b = try Sandbox(), lib = try library(b), imp = Importer(library: lib), fm = FileManager.default
        let box = fm.temporaryDirectory.appending(path: "handover-\(UUID().uuidString)", directoryHint: .isDirectory); try fm.createDirectory(at: box, withIntermediateDirectories: true); defer { try? fm.removeItem(at: box) }
        let copy = box.appending(path: "Copy.mp3"), own = box.appending(path: "Own.flac"), bad = box.appending(path: "Broken.m4a")
        for (n, u) in [("a.mp3", copy), ("a.flac", own), ("truncated.m4a", bad)] { try fm.copyItem(at: fixture(n), to: u) }
        imp.add([copy, bad], copies: true); try await wait("copies") { !imp.running }
        XCTAssertEqual(lib.snapshot.songs.count, 1); XCTAssertEqual(imp.failures.count, 1); XCTAssertFalse(fm.fileExists(atPath: copy.path)); XCTAssertFalse(fm.fileExists(atPath: bad.path))
        imp.add([own]); try await wait("original") { !imp.running }
        XCTAssertEqual(lib.snapshot.songs.count, 2); XCTAssertTrue(fm.fileExists(atPath: own.path), "Originals are only read")
        XCTAssertFalse(Importer.isOurs(URL.documentsDirectory.appending(path: "Song.mp3"), true)); XCTAssertTrue(Importer.isOurs(URL.documentsDirectory.appending(path: "Inbox/Song.mp3"), false))
    }

    /// A failed import says why and leaves neither a record nor a file behind.
    func testFailuresLeaveNothingBehind() async throws {
        let b = try Sandbox(), lib = try library(b), imp = Importer(library: lib), fm = FileManager.default
        let locked = b.paths.root.appending(path: "Locked.wav"); try fm.copyItem(at: b.write([noise(9_000), noise(9_000)]), to: locked); try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
        let empty = b.paths.root.appending(path: "Empty.mp3"); try Data().write(to: empty)
        var told: (String, Bool)?; imp.onUnseen = { told = ($0, $1) }
        imp.add([URL(filePath: "/nowhere/Gone.mp3"), locked, empty, try fixture("truncated.m4a")]); try await wait("import") { !imp.running }
        XCTAssertEqual(imp.failures.count, 4, "\(imp.items.map(\.state))")
        for i in imp.failures { guard case .failed(let why) = i.state else { continue }; XCTAssertGreaterThan(why.count, 10, i.name) }
        XCTAssertTrue(lib.snapshot.all.isEmpty); let names = try await lib.store.fileNames(); XCTAssertTrue(names.isEmpty)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: b.paths.media.path), []); XCTAssertEqual(try fm.contentsOfDirectory(atPath: b.paths.work.path), [])
        // No sheet can appear in this test, so the outcome has to arrive another way.
        try await wait("the outcome") { told != nil }; XCTAssertEqual(told?.1, true); XCTAssertTrue(told?.0.contains("4 could not be added") == true, told?.0 ?? "")
    }

    /// The same song twice in one selection, and again under another name, is stored once. Storage counts what is there.
    func testDuplicatesAndStorage() async throws {
        let b = try Sandbox(), lib = try library(b), imp = Importer(library: lib), again = b.paths.root.appending(path: "Another name.mp3"); try FileManager.default.copyItem(at: fixture("a.mp3"), to: again)
        XCTAssertEqual(Paths.size(of: b.paths.media), 0)
        imp.add([try fixture("a.mp3"), again, try fixture("a.flac")]); try await wait("import") { !imp.running }
        XCTAssertEqual(lib.snapshot.songs.count, 2); XCTAssertEqual(imp.duplicates.count, 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: b.paths.media.path).count, 2)
        XCTAssertGreaterThanOrEqual(Paths.size(of: b.paths.media), lib.snapshot.songs.reduce(0) { $0 + $1.fileSize })
        // A new start finds the same library.
        let next = try library(b); await next.refresh(); XCTAssertEqual(Set(next.snapshot.songs.map(\.fileName)), Set(lib.snapshot.songs.map(\.fileName)))
    }

    /// The app was closed between storing the very first song and writing it into the library.
    func testFirstSongSurvivesAnInterruptedImport() async throws {
        let b = try Sandbox(), lib = try library(b); try FileManager.default.copyItem(at: fixture("a.mp3"), to: b.paths.media.appending(path: "\(UUID().uuidString).mp3"))
        _ = await lib.recover(); XCTAssertEqual(lib.snapshot.songs.count, 1)
    }

    func testCrashedRecordingIsRecovered() async throws {
        let b = try Sandbox(), lib = try library(b)
        // A take cut off mid-write has no final length in its header; CAF marks that as -1.
        let src = b.paths.recordings.appending(path: "take.caf")
        try await Renderer.render(RenderRequest(sources: [try b.write([noise(44_100), noise(44_100)])], output: ExportSettings(format: .caf, sampleRate: 44_100, bitDepth: 24)), to: src)
        var d = try Data(contentsOf: src)
        let at = try XCTUnwrap(d.range(of: Data("data".utf8))?.upperBound)
        d.replaceSubrange(at..<at + 8, with: [UInt8](repeating: 0xff, count: 8)); d.removeLast(600)
        try d.write(to: src)
        try await lib.store.begin(RecordingSession(fileName: "take.caf", name: "Hum"))
        _ = await lib.recover()
        let t = try XCTUnwrap(lib.snapshot.songs.first { $0.title == "Hum" })
        XCTAssertEqual(t.source, .recording); XCTAssertEqual(t.duration, 1, accuracy: 0.1)
        let left = try await lib.store.unfinishedRecordings(); XCTAssertTrue(left.isEmpty)
    }

    private func songs(_ n: Int, _ b: Sandbox, _ lib: Library) async throws -> [Track] {
        for i in 0..<n { _ = try await Importer.ingest(try b.write([noise(22_050, seed: UInt64(i + 11)), noise(22_050)], "Song \(i)"), folder: nil, paths: b.paths, store: lib.store, artwork: lib.artwork) }
        await lib.refresh(); return TrackSort(.title).apply(to: lib.snapshot.songs)
    }
    private func player(_ lib: Library) -> Player {
        let p = Player(library: lib, session: AudioSession(), engine: PlaybackEngine(offline: AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!))
        lib.onChange = { [weak p] in p?.libraryChanged() }; return p
    }

    func testQueue() async throws {
        let b = try Sandbox(), lib = try library(b), s = try await songs(5, b, lib), p = player(lib)
        p.play(Array(s[0..<3]), at: 1); XCTAssertEqual(p.current?.id, s[1].id); XCTAssertTrue(p.isPlaying, p.problem ?? "")
        p.playNext([s[3]]); p.append([s[4]]); XCTAssertEqual(p.queue.map(\.track), [s[0], s[1], s[3], s[2], s[4]].map(\.id))
        p.moveUpcoming(from: [2], to: 0); XCTAssertEqual(p.upcoming.map(\.track), [s[4], s[3], s[2]].map(\.id))
        p.setShuffle(true); XCTAssertEqual(p.current?.id, s[1].id); XCTAssertEqual(p.index, 0); XCTAssertEqual(p.queue.count, 5)
        p.setShuffle(false); XCTAssertEqual(p.queue.map(\.track), [s[0], s[1], s[4], s[3], s[2]].map(\.id)); XCTAssertEqual(p.index, 1)
        p.next(); XCTAssertEqual(p.current?.id, s[4].id); p.previous(); XCTAssertEqual(p.current?.id, s[1].id)
        p.clearUpcoming(); XCTAssertFalse(p.hasNext); p.repeatMode = .all; XCTAssertTrue(p.hasNext); p.next(); XCTAssertEqual(p.current?.id, s[0].id)
    }

    func testQueueAdvancesOnItsOwnAndRestores() async throws {
        let b = try Sandbox(), lib = try library(b), s = try await songs(3, b, lib), p = player(lib)
        p.play(s); _ = try await p.engine.render(30_000)
        try await wait("advance") { p.current?.id == s[1].id }
        p.setSpeed(1.25, cents: 200); p.setLoop(0.1...0.3); p.seek(0.2); p.pause(); await p.saveNow(); await lib.refresh()
        let q = player(lib); await q.restore()
        XCTAssertEqual(q.current?.id, s[1].id); XCTAssertEqual(q.speed, 1.25); XCTAssertEqual(q.loop, 0.1...0.3); XCTAssertEqual(q.position, 0.2, accuracy: 0.05); XCTAssertFalse(q.isPlaying)
    }

    func testSoundForOneSongOrAll() async throws {
        let b = try Sandbox(), lib = try library(b), s = try await songs(2, b, lib), p = player(lib)
        p.play(s); p.sound.edit { $0.equalizer.bass = 0.3 }; p.next(); XCTAssertEqual(p.sound.profile.equalizer.bass, 0.3)
        p.sound.setOwn(true); p.sound.edit { $0.equalizer.bass = -0.5 }
        try await wait("saved") { lib.snapshot.track(s[1].id)?.soundProfile != nil && SoundDesk.stored(in: lib.snapshot.track(s[1].id))?.equalizer.bass == -0.5 }
        p.previous(); XCTAssertEqual(p.sound.profile.equalizer.bass, 0.3); p.next(); XCTAssertEqual(p.sound.profile.equalizer.bass, -0.5)
        p.sound.switchSlot(); p.sound.edit { $0.equalizer.bass = 0.9 }; p.sound.switchSlot(); XCTAssertEqual(p.sound.profile.equalizer.bass, -0.5)
        p.sound.undo(); p.sound.redo(); p.sound.setOwn(false); XCTAssertEqual(p.sound.profile.equalizer.bass, 0.3)
    }

    func testStemMixIsRememberedPerSong() async throws {
        let b = try Sandbox(), lib = try library(b), s = try await songs(1, b, lib), p = player(lib), parts = try (0..<4).map { try b.write([noise(44_100, seed: UInt64($0 + 1)), noise(44_100)]) }
        p.play(s); p.useStems(parts); XCTAssertEqual(p.stemMix, [1, 1, 1, 1])
        p.setStem(.drums, .init(volume: 0.5)); p.setStem(.vocals, .init(muted: true)); XCTAssertEqual(p.stemMix, [0, 0.5, 1, 1])
        try await Task.sleep(for: .milliseconds(600)); p.useStems(nil); XCTAssertNil(p.stemGains); XCTAssertEqual(p.stemMix, [1])
        p.useStems(parts); try await wait("recall") { p.stemMix == [0, 0.5, 1, 1] }
        p.setStem(.bass, .init(solo: true)); XCTAssertEqual(p.stemMix, [0, 0, 1, 0])
    }

    func testComparisonKeepsPosition() async throws {
        let b = try Sandbox(), lib = try library(b), s = try await songs(2, b, lib), p = player(lib)
        p.play([s[0]]); _ = try await p.engine.render(8_000); let at = p.position
        p.compare(s, trims: [0, -3]); XCTAssertEqual(p.position, at, accuracy: 0.03); p.listen(to: 1); XCTAssertEqual(p.current?.id, s[1].id); XCTAssertEqual(p.position, at, accuracy: 0.03)
        _ = try await p.engine.render(2_000); p.endComparison(); XCTAssertEqual(p.current?.id, s[1].id); XCTAssertGreaterThan(p.position, at); XCTAssertNil(p.comparison)
    }

    func testDeletingTheSongThatIsPlaying() async throws {
        let b = try Sandbox(), lib = try library(b), s = try await songs(2, b, lib), p = player(lib)
        p.play(s); await lib.perform { try await $0.moveToTrash([s[0].id]) }
        XCTAssertEqual(p.current?.id, s[1].id); XCTAssertFalse(p.isPlaying)
        let gone = lib.url(s[0]); await lib.erase([s[0].id]); XCTAssertFalse(FileManager.default.fileExists(atPath: gone.path))
    }

    func testWaveformIsCached() async throws {
        let b = try Sandbox(), a = Analysis(paths: b.paths), u = try b.write([noise(50_000), noise(50_000)])
        let w = try await a.waveform(for: u); XCTAssertEqual(w.frames, 50_000)
        let again = await Analysis(paths: b.paths).cached(u.lastPathComponent); XCTAssertEqual(again, w)
    }
}
