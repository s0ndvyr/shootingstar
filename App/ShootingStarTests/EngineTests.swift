import AVFoundation
import StarDSP
import StarGuard
import XCTest
@testable import ShootingStar

/// The real graph, rendered offline: these measure what reaches the output.
@MainActor
final class EngineTests: XCTestCase {
    let rate = 44_100.0
    private func engine(_ r: Double = 44_100) -> PlaybackEngine { PlaybackEngine(offline: AVAudioFormat(standardFormatWithSampleRate: r, channels: 2)!) }

    func testUntouchedSoundIsUntouched() async throws {
        let box = try Sandbox(), x = [noise(40_000), noise(40_000, seed: 9)], e = engine()
        try e.load(AudioSource(id: UUID(), url: try box.write(x)))
        try e.play()
        let y = try await e.render(30_000), d = e.effect.chain.latencyFrames
        for c in 0..<2 { XCTAssertLessThan(residual(x[c][0..<29_000], y[c][d..<d + 29_000]), -110) }
    }

    func testEqualizerMatchesItsCurveThroughTheWholeGraph() async throws {
        let box = try Sandbox()
        var p = SoundProfile(); p.equalizer.mode = .simple; p.equalizer.bass = 0.5; p.equalizer.treble = -0.4; p.equalizer.headroom = .off
        let curve = EqualizerResponse(p.equalizer, sampleRate: rate)
        for f in [31.0, 62, 125, 1000, 8000] {
            let e = engine()
            try e.load(AudioSource(id: UUID(), url: try box.write([sine(f, 90_000, rate: rate, level: 0.1), sine(f, 90_000, rate: rate, level: 0.1)])))
            e.setSound(p, gainDB: 0, bpm: nil); try e.play()
            let y = try await e.render(80_000)
            XCTAssertEqual(dB(tone(y[0][40_000..<80_000], f, rate: rate) / 0.1), curve.gainDB(at: f), accuracy: 0.15, "\(f) Hz")
        }
    }

    /// What a listener does: music plays, a point moves, a section goes off, everything is reset. Default settings throughout.
    func testParametricSectionsChangeTheSoundWhileItPlays() async throws {
        for (f, i) in [(50.0, 0), (1000, 1), (12_000, 2)] {
            let box = try Sandbox(), e = engine(), x = sine(f, 400_000, rate: rate, level: 0.05)
            try e.load(AudioSource(id: UUID(), url: try box.write([x, x]))); try e.play()
            func level() async throws -> Double { _ = try await e.render(20_000); let y = try await e.render(22_050); return dB(tone(y[0][...], f, rate: rate) / 0.05) }
            let flat = try await level(); XCTAssertEqual(flat, 0, accuracy: 0.05)
            var p = SoundProfile()
            for g in [12.0, -12] {
                p.equalizer.sections[i].gainDB = g; e.setSound(p, gainDB: 0, bpm: nil)
                let heard = try await level(), drawn = EqualizerCurve(p.equalizer.sections, sampleRate: rate).gainDB(at: f)
                XCTAssertEqual(heard, drawn, accuracy: 0.1, "section \(i), \(g) dB"); XCTAssertGreaterThan(abs(heard), 7)
            }
            p.equalizer.sections[i].enabled = false; e.setSound(p, gainDB: 0, bpm: nil)
            let off = try await level(); XCTAssertEqual(off, 0, accuracy: 0.05)
            p.equalizer.sections[i].enabled = true; p.bypassed = true; e.setSound(p, gainDB: 0, bpm: nil)
            let bypassed = try await level(); XCTAssertEqual(bypassed, 0, accuracy: 0.05)
        }
    }

    func testSongsFollowEachOtherWithoutAGap() async throws {
        let box = try Sandbox(), x = noise(60_000), e = engine()
        let a = try box.write([Array(x[0..<25_000]), Array(x[0..<25_000])]), b = try box.write([Array(x[25_000...]), Array(x[25_000...])])
        let second = UUID(); var advanced: UUID?
        e.onAdvance = { advanced = $0 }
        try e.load(AudioSource(id: UUID(), url: a)); try e.play()
        XCTAssertTrue(e.enqueue(AudioSource(id: second, url: b)))
        let y = try await e.render(50_000), d = e.effect.chain.latencyFrames
        XCTAssertLessThan(residual(x[0..<49_000], y[0][d..<d + 49_000]), -110)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(advanced, second)
        XCTAssertEqual(e.position, Double(50_000 - 25_000) / rate, accuracy: 0.03)
    }

    func testLoopRepeatsSampleExactly() async throws {
        let box = try Sandbox(), x = noise(44_100), e = engine()
        try e.load(AudioSource(id: UUID(), url: try box.write([x, x])), at: 0.1, loop: 0.2...0.5); try e.play()
        let y = try await e.render(80_000)[0], d = e.effect.chain.latencyFrames, n = 13_230, from = d + 4_410
        for k in 1..<4 { XCTAssertLessThan(residual(y[from..<from + n], y[from + k * n..<from + (k + 1) * n]), -110) }
        XCTAssertLessThan(residual(x[8_820..<22_050], y[from..<from + n]), -110)
    }

    func testVeryShortLoopKeepsGoing() async throws {
        let box = try Sandbox(), x = noise(44_100), e = engine()
        try e.load(AudioSource(id: UUID(), url: try box.write([x, x])), at: 0.1, loop: 0.1...0.15); try e.play()
        var level: [Double] = []
        for _ in 0..<50 { let y = try await e.render(44_100); e.tick(); level.append(rms(y[0][...])) }
        XCTAssertGreaterThan(level.min()!, 0.1)
    }

    func testStemsStayInLockstep() async throws {
        let box = try Sandbox(), x = noise(40_000), e = engine(), parts = try (0..<4).map { _ in try box.write([x.map { $0 / 4 }, x.map { $0 / 4 }]) }
        try e.load(AudioSource(id: UUID(), urls: parts, gains: [1, 1, 1, 1])); try e.play()
        let y = try await e.render(30_000), d = e.effect.chain.latencyFrames
        XCTAssertLessThan(residual(x[0..<29_000], y[0][d..<d + 29_000]), -100)
        e.seek(0.2); e.setGains([0, 1, 1, 1])
        let z = try await e.render(20_000)
        XCTAssertEqual(rms(z[0][8_000..<20_000]) / rms(x[...]), 0.75, accuracy: 0.02)
    }

    func testMonoPlaysAtFullLevelOnBothSides() async throws {
        let box = try Sandbox(), x = noise(30_000), e = engine()
        try e.load(AudioSource(id: UUID(), url: try box.write([x]))); try e.play()
        let y = try await e.render(20_000)
        XCTAssertEqual(dB(rms(y[0][4_000...]) / rms(x[...])), 0, accuracy: 0.3); XCTAssertEqual(dB(rms(y[1][4_000...]) / rms(x[...])), 0, accuracy: 0.3)
    }

    func testPositionSeekPauseAndEnd() async throws {
        let box = try Sandbox(), x = noise(44_100), e = engine(48_000); var ends = 0
        e.onEnd = { ends += 1 }
        try e.load(AudioSource(id: UUID(), url: try box.write([x, x]))); XCTAssertEqual(e.duration, 1, accuracy: 0.001)
        try e.play(); _ = try await e.render(24_000); XCTAssertEqual(e.position, 0.5, accuracy: 0.03)
        e.seek(0.2); XCTAssertEqual(e.position, 0.2, accuracy: 0.03)
        _ = try await e.render(4_800); e.pause(); let p = e.position; XCTAssertEqual(p, 0.3, accuracy: 0.04)
        _ = try await e.render(4_800); XCTAssertEqual(e.position, p); XCTAssertEqual(ends, 0, "A flush is not an ending")
        try e.play(); _ = try await e.render(48_000); try await Task.sleep(for: .milliseconds(200)); XCTAssertEqual(ends, 1); XCTAssertFalse(e.isPlaying)
    }

    func testSpeedKeepsPitchAndPitchKeepsSpeed() async throws {
        let box = try Sandbox(), x = sine(440, 200_000, rate: rate), e = engine()
        try e.load(AudioSource(id: UUID(), url: try box.write([x, x]))); e.setRate(1.5, cents: 0); try e.play()
        let y = try await e.render(88_200)[0]
        XCTAssertEqual(e.position, 3, accuracy: 0.15)
        XCTAssertGreaterThan(tone(y[40_000..<80_000], 440, rate: rate), 0.15)
        e.setRate(1, cents: 1200); let z = try await e.render(60_000)[0]
        XCTAssertGreaterThan(tone(z[30_000..<60_000], 880, rate: rate), 0.15)
    }

    /// A route change stops the engine before the app hears of it. Anything done in that gap must restart it, not crash.
    func testSeekingSurvivesAStoppedEngine() async throws {
        let box = try Sandbox(), x = noise(88_200), e = engine()
        try e.load(AudioSource(id: UUID(), url: try box.write([x, x]))); try e.play(); _ = try await e.render(8_000)
        e.engine.stop(); e.seek(0.5); XCTAssertTrue(e.isPlaying); XCTAssertTrue(e.engine.isRunning)
        let y = try await e.render(20_000)[0]; XCTAssertGreaterThan(rms(y[8_000...]), 0.01, "Sound comes back")
        e.engine.stop(); e.setLoop(0.1...0.6); XCTAssertTrue(e.engine.isRunning)
        // Playing a node that has no engine raises an exception, which the guard has to turn into an answer.
        XCTAssertFalse(StarPlay(AVAudioPlayerNode(), nil))
    }

    /// Setting up the hardware can take the system seconds, or fail fatally. Opening the app must not depend on it.
    func testNothingTouchesTheHardwareBeforePlaying() throws {
        let box = try Sandbox(), x = noise(44_100), e = PlaybackEngine()
        try e.load(AudioSource(id: UUID(), url: try box.write([x, x]))); e.setRate(1.2, cents: 0); e.setSound(SoundProfile(), gainDB: 0, bpm: nil); e.level = 0.5; e.seek(0.4)
        XCTAssertFalse(e.isConnected); XCTAssertEqual(e.position, 0.4, accuracy: 0.001)
    }

    func testRejectsWhatItCannotPlay() throws {
        for f in ["unsupported.ogg", "truncated.m4a"] { XCTAssertThrowsError(try engine().load(AudioSource(id: UUID(), url: try fixture(f))), f) }
        XCTAssertThrowsError(try engine().load(AudioSource(id: UUID(), url: URL(filePath: "/nowhere.wav"))))
    }
}
