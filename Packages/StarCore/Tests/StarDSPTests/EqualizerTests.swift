import XCTest
@testable import StarDSP

final class EqualizerTests: XCTestCase {
    /// Compares the drawn curve with the response measured from the rendered impulse.
    private func assertCurveMatches(_ eq: EqualizerSettings, rate: Double, tolerance: Double = 0.1, line: UInt = #line) {
        var p = transparent(); p.equalizer = eq; p.equalizer.headroom = .off
        let n = 65_536
        let out = render(Signal.impulse(n), p, rate: rate).l
        let fft = RealFFT(size: n)
        var re = [Float](repeating: 0, count: n / 2 + 1), im = re
        fft.forward(out, real: &re, imag: &im)
        let response = EqualizerResponse(eq, sampleRate: rate)
        for f in [25, 40, 62, 90, 140, 250, 500, 1_000, 2_000, 4_000, 8_000, 12_000, 16_000, 19_000] as [Double] {
            let bin = (f / rate * Double(n)).rounded(), exact = bin * rate / Double(n)
            let m = 20 * log10(Double((re[Int(bin)] * re[Int(bin)] + im[Int(bin)] * im[Int(bin)]).squareRoot()) / 0.1)
            XCTAssertEqual(m, response.gainDB(at: exact), accuracy: tolerance, "\(f) Hz at \(rate)", line: line)
        }
    }

    func testDrawnCurveIsTheMeasuredResponseInSimpleMode() {
        for voice in BassVoice.allCases {
            for (b, m, t) in [(0.3, 0, 0), (-0.6, 0.2, 0.5), (1, -1, 1), (0.05, 0, -0.1)] as [(Double, Double, Double)] {
                var eq = EqualizerSettings(); eq.mode = .simple; eq.bassVoice = voice; eq.bass = b; eq.mid = m; eq.treble = t
                for rate in [44_100.0, 48_000, 96_000] { assertCurveMatches(eq, rate: rate) }
            }
        }
    }

    func testDrawnCurveIsTheMeasuredResponseInParametricMode() {
        var eq = EqualizerSettings(); eq.mode = .bands
        eq.bands[0] = .init(id: 0, kind: .highPass, frequency: 30, q: 0.7)
        eq.bands[1].gainDB = 6; eq.bands[1].q = 2.5
        eq.bands[3].gainDB = -9; eq.bands[5].gainDB = 3.3
        eq.bands[6] = .init(id: 6, kind: .notch, frequency: 5_000, q: 3)
        eq.bands[7].gainDB = -12
        for rate in [44_100.0, 48_000] { assertCurveMatches(eq, rate: rate, tolerance: 0.15) }
    }

    func testSmallGainStepsAreAccurate() {
        for dB in [-1, -0.5, -0.25, -0.1, 0.1, 0.25, 0.5, 1, 3, 6] {
            var p = transparent(); p.equalizer.mode = .bands
            p.equalizer.bands[1] = .init(id: 1, kind: .bell, frequency: 62.5, gainDB: dB, q: 1)
            let out = render(Signal.sine(62.5, seconds: 2), p).l
            // Whole cycles of 62.5 Hz at 48 kHz: 768 samples each.
            XCTAssertEqual(20 * log10(magnitude(out[48_000..<48_000 + 768 * 50], at: 62.5) / 0.25), dB, accuracy: 0.01)
        }
    }

    func testBassControlIsAudibleEarlyAndFocused() {
        var eq = EqualizerSettings(); eq.mode = .simple; eq.bass = 0.25
        let r = EqualizerResponse(eq, sampleRate: 48_000)
        // A quarter of the travel already gives a clearly audible kick lift...
        XCTAssertGreaterThan(r.gainDB(at: 62), 1.6); XCTAssertLessThan(r.gainDB(at: 62), 3)
        // ...that stays out of sub rumble, mud and vocals.
        XCTAssertLessThan(r.gainDB(at: 25), 0.8)
        XCTAssertLessThan(r.gainDB(at: 250), 0)
        XCTAssertEqual(r.gainDB(at: 1_500), 0, accuracy: 0.1)
        eq.bassVoice = .sub
        let s = EqualizerResponse(eq, sampleRate: 48_000)
        XCTAssertGreaterThan(s.gainDB(at: 30), s.gainDB(at: 80))
        // Travel near zero is fine-grained: 1 % of the knob is a few hundredths of a dB.
        XCTAssertLessThan(EqualizerSettings.gain(forPosition: 0.01), 0.05)
        XCTAssertEqual(EqualizerSettings.gain(forPosition: 0), 0)
        for x in stride(from: -1.0, through: 1, by: 0.1) {
            XCTAssertEqual(EqualizerSettings.position(forGain: EqualizerSettings.gain(forPosition: x)), x, accuracy: 1e-9)
        }
    }

    func testFlatIsBitExact() {
        let x = Signal.noise(20_000)
        var p = transparent(); p.equalizer.mode = .bands
        let c = DSPChain(p)
        let out = render((x, x), chain: c).l
        XCTAssertEqual(Array(out[c.latencyFrames...]), Array(x[..<(x.count - c.latencyFrames)]))
    }

    /// Dragging a band hard must not add broadband clicks ("zipper noise").
    func testDraggingIsSmooth() {
        var p = transparent(); p.equalizer.mode = .bands
        let c = DSPChain(p)
        let x = Signal.sine(100, seconds: 2)
        let out = render((x, x), chain: c) { at in
            let t = Double(at) / 48_000
            p.equalizer.bands[1].gainDB = 12 * sin(2 * .pi * 1.5 * t)
            p.equalizer.bands[1].frequency = 100 * pow(2, sin(2 * .pi * 0.8 * t))
            c.apply(p)
        }.l
        // Everything above 2 kHz is artefact: isolate it and compare with the tone.
        var hp = transparent(); hp.equalizer.mode = .bands
        hp.equalizer.bands[0] = .init(id: 0, kind: .highPass, frequency: 2_000, q: 0.54)
        hp.equalizer.bands[1] = .init(id: 1, kind: .highPass, frequency: 2_000, q: 1.3)
        let residue = render(out, hp).l
        let dB = 20 * log10(rms(residue[9_600...]) / rms(out[9_600...]))
        XCTAssertLessThan(dB, -75, "zipper residue \(dB) dB")
    }

    func testChangingBandTypeOrTogglingDoesNotClick() {
        var p = transparent(); p.equalizer.mode = .bands; p.equalizer.bands[1].gainDB = 9
        let c = DSPChain(p)
        let x = Signal.sine(70, seconds: 2)
        var step = 0
        let out = render((x, x), chain: c) { at in
            let s = at / 9_600
            guard s != step else { return }
            step = s
            p.equalizer.bands[1].kind = [.bell, .lowShelf, .highPass][s % 3]
            p.equalizer.enabled = s % 4 != 3
            c.apply(p)
        }.l
        var jump: Float = 0
        for i in 9_600..<out.count - 1 { jump = max(jump, abs(out[i + 1] - 2 * out[i] + out[i - 1])) }
        // The tone's own curvature is ~6e-5; a click would be orders of magnitude above this bound.
        XCTAssertLessThan(jump, 0.004)
    }

    func testHeadroomModes() {
        var eq = EqualizerSettings(); eq.mode = .simple; eq.bass = 1
        let peakDB = EqualizerResponse(eq, sampleRate: 48_000).peakGainDB
        eq.headroom = .full; XCTAssertEqual(eq.headroomDB(), -peakDB, accuracy: 0.01)
        eq.headroom = .balanced; XCTAssertEqual(eq.headroomDB(), -peakDB / 2, accuracy: 0.01)
        eq.headroom = .off; XCTAssertEqual(eq.headroomDB(), 0)
        XCTAssertEqual(EqualizerSettings().headroomDB(), 0)
    }

    func testExpandingToBandsKeepsTheSound() {
        for v in BassVoice.allCases {
            var eq = EqualizerSettings(); eq.mode = .simple; eq.bassVoice = v; eq.bass = 0.5; eq.mid = -0.3; eq.treble = 0.4
            let a = EqualizerResponse(eq, sampleRate: 48_000)
            eq.expandToBands()
            let b = EqualizerResponse(eq, sampleRate: 48_000)
            for f in [30.0, 62, 250, 1_500, 9_000] { XCTAssertEqual(a.gainDB(at: f), b.gainDB(at: f), accuracy: 1e-9) }
        }
    }
}
