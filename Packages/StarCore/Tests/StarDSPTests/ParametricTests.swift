import XCTest
@testable import StarDSP

/// The three-section equalizer as it ships: default settings, limiter on. Tests that switched the headroom off first are how
/// a hidden level cut once went unnoticed.
final class ParametricTests: XCTestCase {
    private let probes: [Double] = [25, 40, 60, 90, 140, 250, 500, 1_000, 2_000, 4_000, 8_000, 12_000, 16_000, 19_000]

    /// What the chain does to each probe frequency, measured from a rendered impulse.
    private func measure(_ p: SoundProfile, rate: Double = 48_000) -> [(f: Double, dB: Double)] {
        let n = 65_536, out = render(Signal.impulse(n, 0.05), p, rate: rate).l, fft = RealFFT(size: n)
        var re = [Float](repeating: 0, count: n / 2 + 1), im = re
        fft.forward(out, real: &re, imag: &im)
        return probes.map { f in let b = Int((f / rate * Double(n)).rounded()); return (Double(b) * rate / Double(n), 20 * log10(Double((re[b] * re[b] + im[b] * im[b]).squareRoot()) / 0.05)) }
    }
    private func assertHeardAsDrawn(_ p: SoundProfile, rate: Double = 48_000, _ what: String = "", line: UInt = #line) {
        let r = EqualizerResponse(p.equalizer, sampleRate: rate)
        for m in measure(p, rate: rate) { XCTAssertEqual(m.dB, r.gainDB(at: m.f), accuracy: 0.1, "\(what) \(m.f) Hz at \(rate)", line: line) }
    }

    func testEverySectionIsHeardAsDrawnWithDefaultSettings() {
        let places: [[Double]] = [[45, 90, 200], [120, 1_000, 5_000], [3_000, 8_000, 12_000]], qs = [0.5, 0.5.squareRoot(), 1.4]
        for (r, rate) in [44_100.0, 48_000, 88_200, 96_000].enumerated() {
            for i in 0..<3 {
                for (j, dB) in [-15.0, -12, -6, -3, 3, 6, 12, 15].enumerated() {
                    var p = SoundProfile()
                    p.equalizer.sections[i].frequency = places[i][(j + r) % 3]; p.equalizer.sections[i].q = qs[(j / 3 + r) % 3]; p.equalizer.sections[i].gainDB = dB
                    assertHeardAsDrawn(p, rate: rate, "section \(i), \(dB) dB")
                }
            }
        }
    }

    func testSectionsAddUp() {
        for g in [[12.0, -6, 4], [-9, 8, -12], [6, 6, 6]] {
            var p = SoundProfile(); for i in 0..<3 { p.equalizer.sections[i].gainDB = g[i] }
            p.equalizer.sections[1].q = 3
            assertHeardAsDrawn(p)
        }
    }

    /// +12 dB is +12 dB in the bass, half of it at the shelf's own frequency, and nothing is taken from the rest.
    func testTwelveDecibelsOfBassAreTwelveDecibels() {
        var p = SoundProfile(); p.equalizer.sections[0].gainDB = 12
        func heard(_ f: Double) -> Double { 20 * log10(magnitude(render(Signal.sine(f, amplitude: 0.05, seconds: 2), p).l[48_000..<96_000], at: f) / 0.05) }
        XCTAssertEqual(heard(20), 12, accuracy: 0.15)
        XCTAssertEqual(heard(90), 6, accuracy: 0.05)
        XCTAssertGreaterThan(heard(60), 9)
        XCTAssertEqual(heard(1_000), 0, accuracy: 0.05)
        XCTAssertEqual(heard(5_000), 0, accuracy: 0.05)
        p.equalizer.sections[0].gainDB = -12
        XCTAssertEqual(heard(20), -12, accuracy: 0.15); XCTAssertEqual(heard(1_000), 0, accuracy: 0.05)
    }

    func testShelfReadsOneWhereItIsSmoothest() {
        var b = EqualizerSettings.defaultSections[0]
        XCTAssertEqual(b.shownQ, 1, accuracy: 1e-9)
        b.shownQ = 2; XCTAssertEqual(b.q, 2.0.squareRoot(), accuracy: 1e-9)
        var bell = EqualizerSettings.defaultSections[1]; bell.shownQ = 2; XCTAssertEqual(bell.q, 2)
        // At 1.0 the slope never bulges past the gain or dips below zero.
        for dB in [12.0, -12] {
            var e = EqualizerSettings(); e.sections[0].gainDB = dB
            let c = EqualizerResponse(e, sampleRate: 48_000).curve(points: 400).map { $0.gainDB * (dB > 0 ? 1 : -1) }
            XCTAssertLessThanOrEqual(c.max()!, 12.001); XCTAssertGreaterThanOrEqual(c.min()!, -0.001)
            XCTAssertEqual(c, c.sorted(by: >))
        }
    }

    func testOffBypassAndResetLeaveTheSoundUntouched() {
        let x = Signal.noise(20_000)
        func same(_ p: SoundProfile, _ what: String) { let c = DSPChain(p), o = render((x, x), chain: c).l; XCTAssertEqual(Array(o[c.latencyFrames...]), Array(x[..<(x.count - c.latencyFrames)]), what) }
        var loud = SoundProfile(); for i in 0..<3 { loud.equalizer.sections[i].gainDB = 9 }
        var p = loud; p.equalizer.enabled = false; same(p, "equalizer off")
        p = loud; p.bypassed = true; same(p, "bypassed")
        p = loud; for i in 0..<3 { p.equalizer.sections[i].enabled = false }; same(p, "every section off")
        p = loud; p.equalizer.sections = EqualizerSettings.defaultSections; same(p, "reset")
        // One section off leaves the other two exactly as they were.
        p = loud; p.equalizer.sections[1].enabled = false; assertHeardAsDrawn(p)
        XCTAssertEqual(EqualizerResponse(p.equalizer, sampleRate: 48_000).gainDB(at: 1_000), 0, accuracy: 0.6)
    }

    func testBothSidesGetTheSameFilter() {
        var p = SoundProfile(); p.equalizer.sections[0].gainDB = 12; p.equalizer.sections[1].gainDB = -7; p.equalizer.sections[2].gainDB = 5
        let x = Signal.noise(48_000, amplitude: 0.1)
        let o = render((x, x.map { $0 * 0.5 }), chain: DSPChain(p))
        for i in 1_000..<48_000 { XCTAssertEqual(o.r[i], o.l[i] * 0.5, accuracy: 1e-5); if abs(o.r[i] - o.l[i] * 0.5) > 1e-5 { break } }
        // Nothing leaks from one side to the other.
        let s = render((x, [Float](repeating: 0, count: x.count)), chain: DSPChain(p))
        XCTAssertEqual(peak(s.r), 0)
    }

    // MARK: Headroom

    /// A full-scale song with a strong kick, some voice-range tones and hiss.
    private func loudSong(_ seconds: Double = 8) -> [Float] {
        let hiss = Signal.noise(Int(seconds * 48_000), amplitude: 0.05)
        var x = hiss.indices.map { i -> Float in
            let t = Double(i) / 48_000, b = t.truncatingRemainder(dividingBy: 0.5)
            let kick = exp(-b * 9) * sin(2 * .pi * (55 * b + 3 * (1 - exp(-b * 40))))
            return Float(0.62 * kick + 0.16 * sin(2 * .pi * 440 * t) + 0.1 * sin(2 * .pi * 1_320 * t)) + hiss[i]
        }
        let k = 0.966 / peak(x); for i in x.indices { x[i] *= k }
        return x
    }
    /// Energy below 150 Hz, and above it, in dB.
    private func halves(_ x: [Float]) -> (bass: Double, rest: Double) {
        let n = 262_144, fft = RealFFT(size: n); var re = [Float](repeating: 0, count: n / 2 + 1), im = re
        fft.forward(Array(x[48_000..<48_000 + n]), real: &re, imag: &im)
        let cut = Int(150.0 / 48_000 * Double(n))
        func e(_ r: Range<Int>) -> Double { 10 * log10(r.reduce(0.0) { $0 + Double(re[$1] * re[$1] + im[$1] * im[$1]) }) }
        return (e(1..<cut), e(cut..<n / 2))
    }

    func testBassBoostIsHeardOnALoudSongWithoutClipping() {
        let x = loudSong(), before = halves(x)
        for dB in [6.0, 12, 15] {
            var p = SoundProfile(); p.equalizer.sections[0].gainDB = dB
            let c = DSPChain(p), o = render((x, x), chain: c).l, after = halves(o)
            print(String(format: "Loud song, shelf %+.0f dB: bass %+.2f dB, rest %+.2f dB, peak %.2f dBFS", dB, after.bass - before.bass, after.rest - before.rest, 20 * log10(Double(peak(o)))))
            XCTAssertLessThanOrEqual(Double(peak(o)), pow(10, -0.5 / 20) * 1.00001)
            XCTAssertGreaterThan(after.bass - before.bass, 2)
            XCTAssertGreaterThan(after.rest - before.rest, -6)
            XCTAssertGreaterThan((after.bass - before.bass) - (after.rest - before.rest), dB * 0.35)
        }
        // With room to spare the limiter stays out of it and the whole boost arrives.
        var p = SoundProfile(); p.equalizer.sections[0].gainDB = 12; var free = p; free.limiter.enabled = false
        let quiet = x.map { $0 * 0.12 }, full = render(quiet, p).l, open = render(quiet, free).l, q = halves(full), q0 = halves(quiet)
        XCTAssertEqual(full, open)
        XCTAssertGreaterThan(q.bass - q0.bass, 7.5); XCTAssertEqual(q.rest - q0.rest, 0, accuracy: 0.6)
    }

    /// Limiting a held bass note must not turn into distortion.
    func testLimitedBassStaysClean() {
        for f in [41.2, 55, 82.4, 110] {
            var p = SoundProfile(); p.equalizer.sections[0].gainDB = 12
            let o = render(Signal.sine(f, amplitude: 0.7, seconds: 4), p).l, tail = o[96_000..<(96_000 + Int((Double(Int(f * 1.5)) / f * 48_000).rounded()))]
            let one = magnitude(tail, at: f), harm = (2...9).reduce(0.0) { $0 + pow(magnitude(tail, at: f * Double($1)), 2) }.squareRoot()
            let dB = 20 * log10(harm / one)
            print(String(format: "Held bass %.1f Hz, +12 dB, limited: harmonics %.1f dB", f, dB))
            XCTAssertLessThan(dB, -50, "\(f) Hz")
        }
    }

    /// A lone peak must not leave a hole behind it.
    func testLimiterLetsGoQuicklyAfterOnePeak() {
        var x = Signal.sine(1_000, amplitude: 0.3, seconds: 2); for i in 48_000..<48_020 { x[i] = 3 }
        let c = DSPChain(SoundProfile()), o = render((x, x), chain: c).l
        XCTAssertGreaterThan(magnitude(o[62_400..<67_200], at: 1_000), 0.3 * 0.9)
        XCTAssertEqual(magnitude(o[86_400..<91_200], at: 1_000), 0.3, accuracy: 0.006) // 0.2 dB, after limiting by more than 10
    }

    func testHeadroomIsOnlyTakenWhenAskedFor() {
        var e = EqualizerSettings(); e.sections[0].gainDB = 12
        XCTAssertEqual(e.headroom, .off); XCTAssertEqual(e.headroomDB(), 0)
        e.headroom = .full; XCTAssertEqual(e.headroomDB(), -12, accuracy: 0.1)
        e.sections[0].gainDB = -12; XCTAssertEqual(e.headroomDB(), 0, accuracy: 0.001)
    }

    // MARK: Graph

    /// The line on screen and the filters in the chain come from the same coefficients.
    func testGraphEqualsTheRunningFilters() {
        var g = SystemRandomNumberGenerator(); let fs = (0..<60).map { 20 * pow(1_000, Double($0) / 59) }
        for _ in 0..<40 {
            var e = EqualizerSettings(); e.mode = Bool.random(using: &g) ? .parametric : .bands
            for i in 0..<3 { e.sections[i].frequency = .random(in: 20...20_000, using: &g); e.sections[i].gainDB = .random(in: -15...15, using: &g); e.sections[i].q = .random(in: 0.2...8, using: &g); e.sections[i].enabled = .random(using: &g) }
            for i in 0..<8 { e.bands[i].kind = FilterKind.allCases.randomElement(using: &g)!; e.bands[i].gainDB = .random(in: -15...15, using: &g); e.bands[i].enabled = .random(using: &g) }
            let drawn = EqualizerCurve(e.mode == .bands ? e.bands : e.sections, sampleRate: 48_000).gains(at: fs), run = EqualizerResponse(e, sampleRate: 48_000)
            for (i, f) in fs.enumerated() { XCTAssertEqual(drawn[i], run.gainDB(at: f), accuracy: 1e-6) }
        }
        var e = EqualizerSettings(); e.sections[0].gainDB = 12; e.sections[2].gainDB = -4
        XCTAssertEqual(EqualizerCurve(e.sections, on: false, sampleRate: 48_000).gains(at: fs), fs.map { _ in 0 })
        XCTAssertEqual(EqualizerCurve(e.sections, sampleRate: 48_000).only(2).gainDB(at: 30), 0, accuracy: 0.01)
    }

    func testTypedNumbers() {
        for (t, v) in [("58", 58.0), ("1.2k", 1_200), ("1,2 kHz", 1_200), ("90 Hz", 90), ("\u{2212}6 dB", -6), ("+3", 3), ("Q: 1.0", 1), (" 0.71 ", 0.71), ("20kHz", 20_000)] { XCTAssertEqual(NumberEntry.value(t) ?? .nan, v, accuracy: 1e-9, t) }
        for t in ["", "abc", "k", "--3", "1.2.3", "nan", "inf", "-"] { XCTAssertNil(NumberEntry.value(t), t) }
    }

    // MARK: Spectrum

    /// The graph lays the spectrum over the curve, so a tone has to stand at its own frequency and its own level.
    func testSpectrumStandsWhereTheToneIs() {
        for rate in [44_100.0, 48_000, 96_000] { for f in [40.0, 100, 1_000, 9_000] {
            let t = SpectrumTrace(points: 120), x = Signal.sine(f, amplitude: 0.25, seconds: 8_192 / rate + 0.01, rate: rate)
            for _ in 0..<40 { t.update(samples: Array(x.prefix(8_192)), sampleRate: rate, dt: 1.0 / 30) }
            let top = t.levels.indices.max { t.levels[$0] < t.levels[$1] }!, found = SpectrumTrace.frequency(top, of: 120)
            XCTAssertEqual(log2(found / f), 0, accuracy: rate > 50_000 && f < 50 ? 0.25 : 0.12, "\(f) Hz at \(rate)")
            XCTAssertEqual(Double(t.levels[top]), 20 * log10(0.25), accuracy: 1.6)
        } }
        let t = SpectrumTrace(points: 120); t.update(samples: [Float](repeating: 0, count: 8_192), sampleRate: 48_000, dt: 1)
        XCTAssertTrue(t.levels.allSatisfy { $0 <= SpectrumTrace.silence + 0.01 })
    }

    // MARK: Saved sounds

    private func decode(_ json: String) throws -> EqualizerSettings { try JSONDecoder().decode(EqualizerSettings.self, from: Data(json.utf8)) }

    func testSoundsSavedByEarlierVersionsKeepTheirCurve() throws {
        let bands = #"[{"id":0,"kind":1,"frequency":45,"gainDB":4,"q":0.7,"enabled":true},{"id":1,"kind":0,"frequency":65,"gainDB":2.5,"q":1,"enabled":true},{"id":2,"kind":0,"frequency":140,"gainDB":0,"q":0.9,"enabled":false},{"id":3,"kind":0,"frequency":320,"gainDB":-1,"q":0.9,"enabled":true},{"id":4,"kind":0,"frequency":900,"gainDB":0,"q":0.8,"enabled":true},{"id":5,"kind":0,"frequency":2600,"gainDB":0,"q":0.8,"enabled":true},{"id":6,"kind":0,"frequency":6000,"gainDB":0,"q":0.9,"enabled":true},{"id":7,"kind":2,"frequency":11000,"gainDB":1,"q":0.7,"enabled":true}]"#
        let old = try decode(#"{"enabled":true,"advanced":true,"bass":0.2,"mid":0,"treble":0,"bassVoice":"sub","headroom":"balanced","bands":\#(bands)}"#)
        XCTAssertEqual(old.mode, .bands); XCTAssertEqual(old.headroom, .off); XCTAssertEqual(old.bass, 0.2); XCTAssertEqual(old.bassVoice, .sub)
        XCTAssertEqual(old.bands[0].gainDB, 4); XCTAssertEqual(old.bands[0].kind, .lowShelf); XCTAssertFalse(old.bands[2].enabled); XCTAssertEqual(old.sections, EqualizerSettings.defaultSections)
        let simple = try decode(#"{"enabled":false,"advanced":false,"bass":0.5,"mid":0,"treble":-0.1,"bassVoice":"kick","headroom":"full","bands":\#(bands)}"#)
        XCTAssertEqual(simple.mode, .simple); XCTAssertEqual(simple.headroom, .full); XCTAssertFalse(simple.enabled); XCTAssertEqual(simple.treble, -0.1)
        let untouched = try decode(#"{"enabled":true,"advanced":false,"bass":0,"mid":0,"treble":0,"bassVoice":"kick","headroom":"balanced","bands":\#(bands)}"#)
        XCTAssertEqual(untouched.mode, .parametric); XCTAssertTrue(untouched.isFlat)
    }

    func testNewSoundsComeBackExactly() throws {
        for m in EqualizerMode.allCases { for h in HeadroomMode.allCases {
            var e = EqualizerSettings(); e.mode = m; e.headroom = h; e.sections[0].gainDB = 7.3; e.sections[1].enabled = false; e.bass = 0.4; e.bands[3].gainDB = -2
            XCTAssertEqual(try JSONDecoder().decode(EqualizerSettings.self, from: JSONEncoder().encode(e)), e)
        } }
        XCTAssertEqual(try decode(#"{"mode":"parametric","sections":[]}"#).sections, EqualizerSettings.defaultSections)
    }
}
