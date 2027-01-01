import XCTest
@testable import StarLibrary

final class TagReaderTests: XCTestCase {
    private func fixture(_ n: String) -> URL { Bundle.module.url(forResource: "Fixtures", withExtension: nil)!.appendingPathComponent(n) }

    func testEveryContainerYieldsTheSameTags() throws {
        for (file, format) in [("a.mp3", AudioFormat.mp3), ("v24.mp3", .mp3), ("a.m4a", .aac), ("alac.m4a", .alac), ("a.flac", .flac), ("a.aiff", .aiff)] {
            let t = try TagReader.read(fixture(file))
            XCTAssertEqual(t.format, format, file); XCTAssertEqual(t.title, "Café_Étoile", file); XCTAssertEqual(t.artist, "The_Tests", file)
            XCTAssertEqual(t.album, "Fixtures", file); XCTAssertEqual(t.albumArtist, "Various", file); XCTAssertEqual(t.genre, "Ambient", file)
            XCTAssertEqual(t.trackNumber, 3, file); XCTAssertEqual(t.discNumber, 2, file); XCTAssertEqual(t.year, 2019, file)
        }
        let w = try TagReader.read(fixture("a.wav"))
        XCTAssertEqual(w.format, .wav); XCTAssertEqual(w.title, "Café_Étoile"); XCTAssertEqual(w.artist, "The_Tests"); XCTAssertEqual(w.year, 2019)
    }

    func testArtworkAndTechnicalFields() throws {
        for f in ["a.mp3", "a.m4a", "a.flac"] {
            let art = try XCTUnwrap(TagReader.read(fixture(f)).artwork, f)
            XCTAssertTrue(art.starts(with: [0xff, 0xd8, 0xff]) || art.starts(with: [0x89, 0x50, 0x4e, 0x47]), f)
        }
        XCTAssertEqual(try TagReader.read(fixture("a.mp3")).bpm, 128)
        XCTAssertEqual(try TagReader.read(fixture("a.flac")).bitDepth, 24); XCTAssertEqual(try TagReader.read(fixture("a.wav")).bitDepth, 24)
        XCTAssertEqual(try TagReader.read(fixture("a.aiff")).bitDepth, 16); XCTAssertEqual(try TagReader.read(fixture("alac.m4a")).bitDepth, 16)
        XCTAssertEqual(try TagReader.read(fixture("a.caf")).bitDepth, 16)
        XCTAssertEqual(try TagReader.read(fixture("raw.aac")).format, .aac)
    }

    func testRejectsWhatItCannotIdentify() throws {
        XCTAssertNil(try TagReader.read(fixture("unsupported.ogg")).format)
        XCTAssertNil(try TagReader.read(fixture("noise.mp3")).format)
        XCTAssertNoThrow(try TagReader.read(fixture("truncated.m4a")))
        XCTAssertThrowsError(try TagReader.read(fixture("missing.mp3")))
    }

    /// Flipping bytes anywhere in a header must never crash or hang the importer.
    func testFuzzedHeadersAreHarmless() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        var s: UInt64 = 42
        func rnd(_ n: Int) -> Int { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Int(s % UInt64(n)) }
        for f in ["a.mp3", "a.m4a", "a.flac", "a.wav", "a.aiff", "a.caf", "alac.m4a"] {
            let original = try Data(contentsOf: fixture(f))
            for _ in 0..<150 {
                var d = original
                for _ in 0..<(1 + rnd(12)) { d[rnd(min(d.count, rnd(2) == 0 ? 200 : d.count))] = UInt8(rnd(256)) }
                if rnd(4) == 0 { d = d.prefix(rnd(d.count)) }
                try d.write(to: tmp)
                _ = try? TagReader.read(tmp)
            }
        }
    }
}
