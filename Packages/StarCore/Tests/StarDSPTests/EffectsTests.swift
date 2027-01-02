import XCTest
@testable import StarDSP

final class EffectsTests: XCTestCase {
    func testBypassIsBitExactWithEverythingOn() {
        var p = transparent()
        p.equalizer.mode = .simple; p.equalizer.bass = 0.8; p.compressor.enabled = true; p.saturation.enabled = true; p.reverb.enabled = true
        p.delay.enabled = true; p.gainDB = 6; p.bypassed = true
        let c = DSPChain(p), x = Signal.noise(20_000)
        XCTAssertEqual(Array(render((x, x), chain: c).r[c.latencyFrames...]), Array(x[..<(x.count - c.latencyFrames)]))
    }

    func testGainIsAccurate() {
        for dB in [-12, -3, -0.5, 0.5, 6] as [Double] {
            var p = transparent(); p.gainDB = dB
            let out = render(Signal.sine(1000, seconds: 1), p).l
            XCTAssertEqual(20 * log10(magnitude(out[24_000..<43_200], at: 1000) / 0.25), dB, accuracy: 0.005)
        }
    }

    func testLimiterNeverExceedsCeiling() {
        for ceiling in [-0.3, -1, -6] {
            var p = SoundProfile(); p.gainDB = 24; p.limiter.ceilingDB = ceiling
            p.equalizer.mode = .simple; p.equalizer.bass = 1; p.equalizer.headroom = .off
            var x = Signal.noise(96_000, amplitude: 1)
            for i in stride(from: 1000, to: x.count, by: 7_001) { x[i] = 4 } // brutal isolated spikes
            let c = DSPChain(p), out = render((x, x.reversed()), chain: c)
            XCTAssertLessThanOrEqual(Double(max(peak(out.l), peak(out.r))), pow(10, ceiling / 20) * 1.00001)
            XCTAssertGreaterThan(c.meters.overs, 0)
        }
    }

    func testLimiterIsTransparentBelowCeiling() {
        let x = Signal.noise(20_000, amplitude: 0.9), c = DSPChain(SoundProfile())
        XCTAssertEqual(Array(render((x, x), chain: c).l[c.latencyFrames...]), Array(x[..<(x.count - c.latencyFrames)]))
    }

    func testCompressorFollowsItsStaticCurve() {
        for (level, threshold, ratio) in [(-6.0, -20.0, 4.0), (-12, -24, 2), (-30, -20, 4), (-3, -18, 10)] {
            var p = transparent(); p.compressor.enabled = true
            p.compressor.thresholdDB = threshold; p.compressor.ratio = ratio; p.compressor.releaseMS = 300; p.compressor.attackMS = 5
            let a = pow(10, level / 20), c = DSPChain(p), x = Signal.sine(1000, amplitude: a, seconds: 2)
            let out = render((x, x), chain: c).l
            let measured = 20 * log10(magnitude(out[48_000..<91_200], at: 1000) / a)
            XCTAssertEqual(measured, p.compressor.gainChangeDB(forLevel: level), accuracy: 0.25)
            XCTAssertEqual(Double(c.meters.compressorReductionDB), measured, accuracy: 0.3)
        }
    }

    func testCompressorKeepsStereoImageAndTimes() {
        var p = transparent(); p.compressor.enabled = true; p.compressor.attackMS = 50; p.compressor.releaseMS = 400
        let loud = Signal.sine(500, amplitude: 0.9, seconds: 1), c = DSPChain(p)
        let out = render((loud, loud.map { $0 * 0.25 }), chain: c)
        for i in stride(from: 10_000, to: 40_000, by: 997) where abs(out.l[i]) > 0.01 { XCTAssertEqual(out.r[i] / out.l[i], 0.25, accuracy: 1e-3) }
        // The attack lets the front through before clamping down.
        XCTAssertGreaterThan(peak(Array(out.l[0..<480])), 1.5 * peak(Array(out.l[30_000..<40_000])))
    }

    func testReverbDecayMatchesItsControl() {
        for space in ReverbSpace.allCases {
            for decay in [0.8, 2.0] {
                var p = transparent(); p.reverb.enabled = true; p.reverb.mix = 1; p.reverb.space = space; p.reverb.decay = decay; p.reverb.preDelayMS = 0
                let out = render(Signal.impulse(48_000 * 4, 0.9), p).l
                // Schroeder integration; RT60 from the -5...-25 dB slope.
                var e = [Double](repeating: 0, count: out.count + 1)
                for i in stride(from: out.count - 1, to: 200, by: -1) { e[i] = e[i + 1] + Double(out[i]) * Double(out[i]) }
                let ref = e[201]
                let t5 = (201..<out.count).first { e[$0] < ref * 0.316 }!, t25 = (201..<out.count).first { e[$0] < ref * 0.00316 }!
                let rt = Double(t25 - t5) / 48_000 * 3
                // Damping shortens the broadband tail, never lengthens it past the setting.
                XCTAssertGreaterThan(rt, decay * 0.45, "\(space) \(decay): \(rt)"); XCTAssertLessThan(rt, decay * 1.15, "\(space) \(decay): \(rt)")
            }
        }
    }

    func testReverbPreDelayAndSpaceChangeStayClean() {
        var p = transparent(); p.reverb.enabled = true; p.reverb.mix = 1; p.reverb.preDelayMS = 100
        let c = DSPChain(p), out = render((Signal.impulse(48_000), Signal.impulse(48_000)), chain: c).l
        XCTAssertLessThan(peak(Array(out[c.latencyFrames + 5..<4_700])), 1e-4)
        XCTAssertGreaterThan(peak(Array(out[4_800..<12_000])), 1e-3)
        let x = Signal.sine(220, seconds: 2)
        var i = 0
        let moved = render((x, x), chain: c) { _ in
            i += 1
            if i % 40 == 0 { p.reverb.space = ReverbSpace.allCases[(i / 40) % 5]; c.apply(p) }
        }.l
        XCTAssertLessThan(peak(moved), 1.2)
    }

    func testDelayTimingFeedbackAndPingPong() {
        var p = transparent(); p.delay.enabled = true; p.delay.timeMS = 250; p.delay.feedback = 0.5; p.delay.mix = 0.5; p.delay.toneHz = 20_000
        let c = DSPChain(p)
        let out = render((Signal.impulse(48_000, 0.8), [Float](repeating: 0, count: 48_000)), chain: c)
        func at(_ x: [Float], _ n: Int) -> Float { peak(Array(x[(n * 12_000 + c.latencyFrames - 3)...(n * 12_000 + c.latencyFrames + 6)])) }
        XCTAssertEqual(at(out.l, 1), 0.4, accuracy: 0.02)
        XCTAssertGreaterThan(at(out.l, 2), 0.1); XCTAssertEqual(peak(out.r), 0)
        XCTAssertLessThan(peak(Array(out.l[200..<11_900])), 1e-6)
        p.delay.pingPong = true
        let d = DSPChain(p), pp = render((Signal.impulse(48_000, 0.8), Signal.impulse(48_000, 0.8)), chain: d)
        XCTAssertGreaterThan(at(pp.l, 1), 0.2); XCTAssertLessThan(at(pp.r, 1), 0.01)
        XCTAssertGreaterThan(at(pp.r, 2), 0.05); XCTAssertLessThan(at(pp.l, 2), 0.01)
    }

    func testDelayTempoSync() {
        var d = DelaySettings(); d.sync = .dottedEighth
        XCTAssertEqual(d.seconds(bpm: 120), 0.375, accuracy: 1e-9)
        XCTAssertEqual(d.seconds(bpm: nil), 0.38, accuracy: 1e-9)
    }

    func testWidth() {
        var p = transparent(); p.width.enabled = true; p.width.width = 0; p.width.monoBelowHz = 0
        let a = Signal.noise(20_000, seed: 3), b = Signal.noise(20_000, seed: 9)
        let mono = render((a, b), chain: DSPChain(p))
        XCTAssertLessThan(zip(mono.l, mono.r).map { abs($0 - $1) }.max()!, 1e-6)
        p.width.width = 2
        let c = DSPChain(p), wide = render((a, b), chain: c), n = c.latencyFrames
        XCTAssertEqual(wide.l[5_000 + n] - wide.r[5_000 + n], 2 * (a[5_000] - b[5_000]), accuracy: 1e-5)
        XCTAssertEqual(wide.l[5_000 + n] + wide.r[5_000 + n], a[5_000] + b[5_000], accuracy: 1e-5)
        p.width.monoBelowHz = 150
        let low = Signal.sine(40, seconds: 1), out = render((low, low.map { -$0 }), chain: DSPChain(p)).l
        XCTAssertLessThan(rms(out[24_000...]), rms(low[24_000...]) * 0.6)
    }

    func testDriveAddsHarmonicsAtComparableLevel() {
        for shape in DriveShape.allCases {
            var p = transparent(); p.saturation.enabled = true; p.saturation.shape = shape; p.saturation.drive = 0.6; p.saturation.toneHz = 20_000
            let out = render(Signal.sine(1000, seconds: 1), p).l
            let h1 = magnitude(out[24_000..<43_200], at: 1000), h3 = magnitude(out[24_000..<43_200], at: 3000), h2 = magnitude(out[24_000..<43_200], at: 2000)
            XCTAssertGreaterThan(h3 / h1, 0.03, "\(shape)")
            if shape == .tube { XCTAssertGreaterThan(h2 / h1, 0.01) } else { XCTAssertLessThan(h2 / h1, 1e-3) }
            XCTAssertEqual(20 * log10(rms(out[24_000...]) / (0.25 / 2.0.squareRoot())), 0, accuracy: 7, "\(shape) level")
            XCTAssertEqual(Double(out[24_000..<43_200].reduce(0, +)) / 19_200, 0, accuracy: 1e-3)
        }
    }

    func testDriveSuppressesAliasing() {
        var p = transparent(); p.distortion.enabled = true; p.distortion.drive = 0.7; p.distortion.toneHz = 20_000
        // 5 kHz harmonics at 25, 35... kHz would fold back to 23, 13, 3 kHz.
        let x = Signal.sine(5_000, seconds: 1), out = render(x, p).l
        let alias = magnitude(out[24_000..<43_200], at: 13_000), fund = magnitude(out[24_000..<43_200], at: 5_000)
        let naive = x.map { max(-1, min(1, $0 * Float(pow(10, 21.0 / 20)))) }
        let naiveAlias = magnitude(naive[24_000..<43_200], at: 13_000) / magnitude(naive[24_000..<43_200], at: 5_000)
        XCTAssertLessThan(alias / fund, naiveAlias * 0.5)
    }

    func testChorusMovesAndFilterFilters() {
        var p = transparent(); p.chorus.enabled = true
        let out = render(Signal.sine(880, seconds: 2), p)
        let env = stride(from: 48_000, to: 90_000, by: 2_400).map { rms(out.l[$0..<$0 + 2_400]) }
        XCTAssertGreaterThan(env.max()! / env.min()!, 1.05)
        XCTAssertGreaterThan(zip(out.l, out.r).map { abs($0 - $1) }.max()!, 0.01)
        p = transparent(); p.filter.enabled = true; p.filter.cutoff = 500; p.filter.resonance = 0.707
        XCTAssertEqual(20 * log10(magnitude(render(Signal.sine(4000, seconds: 1), p).l[24_000..<43_200], at: 4000) / 0.25), -36.5, accuracy: 1.2)
    }

    func testSurvivesAbuse() {
        for rate in [22_050.0, 44_100, 96_000, 192_000] {
            var rng = SystemRandomNumberGenerator()
            let c = DSPChain(sampleRate: rate), x = Signal.noise(Int(rate), amplitude: 1)
            let out = render((x, x), chain: c) { _ in
                var p = SoundProfile()
                func r(_ a: ClosedRange<Double>) -> Double { .random(in: a, using: &rng) }
                p.equalizer.mode = EqualizerMode.allCases.randomElement(using: &rng)!
                p.equalizer.bass = r(-1...1)
                for i in 0..<8 { p.equalizer.bands[i] = .init(id: i, kind: FilterKind.allCases.randomElement(using: &rng)!, frequency: r(20...20_000), gainDB: r(-15...15), q: r(0.2...8)) }
                for i in 0..<3 { p.equalizer.sections[i].frequency = r(20...20_000); p.equalizer.sections[i].gainDB = r(-15...15); p.equalizer.sections[i].q = r(0.2...8); p.equalizer.sections[i].enabled = .random(using: &rng) }
                p.filter.enabled = .random(using: &rng); p.filter.cutoff = r(20...20_000); p.filter.resonance = r(0.3...10)
                p.compressor.enabled = .random(using: &rng); p.saturation.enabled = .random(using: &rng); p.distortion.enabled = .random(using: &rng)
                p.distortion.drive = r(0...1); p.chorus.enabled = .random(using: &rng); p.width.enabled = .random(using: &rng); p.width.width = r(0...2)
                p.delay.enabled = .random(using: &rng); p.delay.feedback = r(0...1); p.delay.timeMS = r(1...2_000); p.delay.pingPong = .random(using: &rng)
                p.reverb.enabled = .random(using: &rng); p.reverb.space = ReverbSpace.allCases.randomElement(using: &rng)!; p.reverb.decay = r(0.1...10); p.reverb.preDelayMS = r(0...250)
                p.bypassed = Int.random(in: 0..<10, using: &rng) == 0
                c.apply(p)
            }
            XCTAssertTrue(out.l.allSatisfy(\.isFinite)); XCTAssertLessThanOrEqual(peak(out.l), 1)
        }
    }

    func testRecoversFromInvalidInput() {
        var p = transparent(); p.equalizer.mode = .simple; p.equalizer.bass = 0.5; p.reverb.enabled = true; p.delay.enabled = true
        let c = DSPChain(p)
        var x = Signal.sine(300, seconds: 1); x[10_000] = .nan; x[12_000] = .infinity
        let out = render((x, x), chain: c).l
        XCTAssertTrue(out.allSatisfy(\.isFinite)); XCTAssertGreaterThan(rms(out[40_000...]), 0.05)
    }

    func testProfileRoundTripAndForwardCompatibility() throws {
        var p = SoundProfile(); p.equalizer.mode = .simple; p.equalizer.bass = 0.33; p.delay.sync = .dottedEighth; p.reverb.space = .hall; p.distortion.shape = .fold
        XCTAssertEqual(try JSONDecoder().decode(SoundProfile.self, from: JSONEncoder().encode(p)), p)
        let old = try JSONDecoder().decode(SoundProfile.self, from: Data(#"{"gainDB":2,"futureThing":{}}"#.utf8))
        XCTAssertEqual(old.gainDB, 2); XCTAssertEqual(old.equalizer, EqualizerSettings())
    }

    func testRunsFarFasterThanRealTime() {
        var p = SoundProfile(); p.equalizer.mode = .bands
        for i in 0..<8 { p.equalizer.bands[i].gainDB = 3 }
        p.filter.enabled = true; p.compressor.enabled = true; p.saturation.enabled = true; p.distortion.enabled = true
        p.chorus.enabled = true; p.width.enabled = true; p.delay.enabled = true; p.reverb.enabled = true
        let x = Signal.noise(480_000), c = DSPChain(p), t = Date()
        _ = render((x, x), chain: c)
        let load = Date().timeIntervalSince(t) / 10
        print("Full chain load: \(String(format: "%.2f", load * 100)) % of one core at 48 kHz")
        XCTAssertLessThan(load, 0.25)
    }
}
