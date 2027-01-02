import AVFoundation
import StarDSP
import XCTest
@testable import ShootingStar

final class RenderTests: XCTestCase {
    func testEveryOfferedFormatIsWrittenAndReadsBack() async throws {
        let box = try Sandbox(), x = sine(1000, 88_200, rate: 44_100), src = try box.write([x, x])
        for f in ExportFormat.allCases {
            for rate in f.rates {
                for depth in f.depths.isEmpty ? [0] : f.depths {
                    let s = ExportSettings(format: f, sampleRate: rate, bitDepth: depth, kbps: 256), name = "\(f) \(rate) \(depth)"
                    let u = box.paths.work.appending(path: UUID().uuidString + "." + f.fileExtension)
                    try await Renderer.render(RenderRequest(sources: [src], output: s), to: u)
                    let file = try AVAudioFile(forReading: u)
                    XCTAssertEqual(file.fileFormat.sampleRate, rate, name)
                    XCTAssertEqual(Double(file.length) / rate, 2, accuracy: 0.05, name)
                    if depth > 0, [.wav, .aiff, .caf].contains(f) { XCTAssertEqual(file.fileFormat.settings[AVLinearPCMBitDepthKey] as? Int, depth, name) }
                    let y = try read(u)[0], mid = Int(rate * 0.5)..<Int(rate * 1.5)
                    XCTAssertEqual(tone(y[mid], 1000, rate: rate), 0.25, accuracy: 0.01, name)
                }
            }
        }
    }

    func testAllBitRates() async throws {
        let box = try Sandbox(), x = noise(88_200), src = try box.write([x, x]); var last = 0
        for k in ExportFormat.aac.bitRates {
            let u = box.paths.work.appending(path: "\(k).m4a")
            try await Renderer.render(RenderRequest(sources: [src], output: ExportSettings(format: .aac, sampleRate: 44_100, kbps: k)), to: u)
            let n = try Data(contentsOf: u).count; XCTAssertGreaterThan(n, last, "\(k) kbps"); last = n
        }
    }

    func testPlainExportIsIdenticalToTheSource() async throws {
        let box = try Sandbox(), x = [noise(50_000), noise(50_000, seed: 3)], u = box.paths.work.appending(path: "a.wav")
        try await Renderer.render(RenderRequest(sources: [try box.write(x)], output: ExportSettings(format: .wav, sampleRate: 44_100, bitDepth: 24)), to: u)
        let y = try read(u); XCTAssertEqual(y[0].count, 50_000)
        for c in 0..<2 { XCTAssertLessThan(residual(x[c][...], y[c][...]), -120) }
    }

    func testExportWithSoundMatchesPlayback() async throws {
        let box = try Sandbox(), x = [noise(60_000, level: 0.2), noise(60_000, seed: 5, level: 0.2)], src = try box.write(x), u = box.paths.work.appending(path: "b.wav")
        var p = SoundProfile(); p.equalizer.mode = .simple; p.equalizer.bass = 0.6; p.compressor.enabled = true; p.saturation.enabled = true
        try await Renderer.render(RenderRequest(sources: [src], sound: p, gainDB: 2, output: ExportSettings(format: .wav, sampleRate: 44_100, bitDepth: 32)), to: u)
        let live = try await Task { @MainActor in
            let e = PlaybackEngine(offline: AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!)
            try e.load(AudioSource(id: UUID(), url: src)); e.setSound(p, gainDB: 2, bpm: nil); try e.play()
            let y = try await e.render(50_000), d = e.effect.chain.latencyFrames
            return y.map { Array($0[d...]) }
        }.value
        let y = try read(u)
        // The chain settles into new settings over its first few hundred milliseconds.
        XCTAssertLessThan(residual(live[0][30_000..<48_000], y[0][30_000..<48_000]), -60)
    }

    func testTrimJoinAndFades() async throws {
        let box = try Sandbox(), x = sine(500, 132_300, rate: 44_100), src = try box.write([x, x]), u = box.paths.work.appending(path: "c.wav")
        try await Renderer.render(RenderRequest(sources: [src], keep: [0.5...1.0, 2.0...2.5], fadeIn: 0.1, fadeOut: 0.2, output: ExportSettings(format: .wav, sampleRate: 44_100, bitDepth: 24)), to: u)
        let y = try read(u)[0]
        XCTAssertEqual(Double(y.count) / 44_100, 1, accuracy: 0.001)
        XCTAssertLessThan(rms(y[0..<200]), 0.001); XCTAssertLessThan(rms(y[(y.count - 200)...]), 0.001); XCTAssertEqual(rms(y[10_000..<20_000]), 0.25 / 2.0.squareRoot(), accuracy: 0.003)
        XCTAssertLessThan(residual(x[88_200 + 1000..<88_200 + 10_000], y[22_050 + 1000..<22_050 + 10_000]), -60)
    }

    func testSpeedAndPitchExport() async throws {
        let box = try Sandbox(), x = sine(440, 176_400, rate: 44_100), src = try box.write([x, x]), u = box.paths.work.appending(path: "d.wav")
        try await Renderer.render(RenderRequest(sources: [src], speed: 2, cents: 1200, output: ExportSettings(format: .wav, sampleRate: 48_000, bitDepth: 24)), to: u)
        let y = try read(u)[0]; XCTAssertEqual(Double(y.count) / 48_000, 2, accuracy: 0.001)
        XCTAssertGreaterThan(tone(y[30_000..<70_000], 880, rate: 48_000), 0.15)
    }

    func testCancellingLeavesNothingBehind() async throws {
        let box = try Sandbox(), x = noise(44_100 * 120), src = try box.write([x, x]), u = box.paths.work.appending(path: "e.wav")
        let t = Task { try await Renderer.render(RenderRequest(sources: [src], sound: SoundProfile()), to: u) }
        try await Task.sleep(for: .milliseconds(60)); t.cancel()
        do { try await t.value; XCTFail("finished before it could be cancelled") } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: u.path))
    }

    func testTaggingKeepsTheAudio() async throws {
        let box = try Sandbox(), x = sine(300, 44_100, rate: 44_100), u = box.paths.work.appending(path: "t.m4a")
        try await Renderer.render(RenderRequest(sources: [try box.write([x, x])], output: ExportSettings(format: .alac, sampleRate: 44_100, bitDepth: 24)), to: u)
        await Renderer.tag(u, title: "Name", artist: "Someone", album: "", artwork: nil)
        let items = try await AVURLAsset(url: u).load(.commonMetadata)
        let title = try await items.first { $0.commonKey == .commonKeyTitle }?.load(.stringValue)
        XCTAssertEqual(title, "Name"); XCTAssertEqual(try read(u)[0].count, 44_100)
    }
}
