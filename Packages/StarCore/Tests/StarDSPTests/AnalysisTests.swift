import XCTest
@testable import StarDSP

final class AnalysisTests: XCTestCase {
    func testFFTMatchesKnownSpectrumAndInverts() {
        let n = 1024, fft = RealFFT(size: n)
        let x = (0..<n).map { i -> Float in
            let tone = sin(2 * Double.pi * 10 * Double(i) / 1024)
            return Float(0.5 + tone + (i % 2 == 0 ? 0.25 : -0.25))
        }
        var re = [Float](repeating: 0, count: 513), im = re, y = [Float](repeating: 0, count: n)
        fft.forward(x, real: &re, imag: &im)
        XCTAssertEqual(re[0], 512, accuracy: 0.01); XCTAssertEqual(im[10], -512, accuracy: 0.01)
        XCTAssertEqual(re[512], 256, accuracy: 0.01); XCTAssertEqual(re[11], 0, accuracy: 0.01)
        fft.inverse(real: re, imag: im, into: &y)
        for i in 0..<n { XCTAssertEqual(x[i], y[i], accuracy: 1e-5) }
    }

    func testWaveformShowsTheActualAudio() {
        var x = [Float](repeating: 0, count: 48_000)
        for i in 24_000..<36_000 { x[i] = i % 2 == 0 ? 0.5 : -0.25 }
        x[40_000] = 0.9
        var b = WaveformBuilder(sampleRate: 48_000)
        x.withUnsafeBufferPointer { p in
            var at = 0
            while at < 48_000 { let n = min(777, 48_000 - at); b.append([p.baseAddress! + at], frames: n); at += n }
        }
        let w = b.finish()
        XCTAssertEqual(w.frames, 48_000); XCTAssertEqual(w.duration, 1)
        let c = w.columns(8)
        XCTAssertEqual(c[0].high, 0); XCTAssertEqual(c[4].high, 0.5, accuracy: 0.01); XCTAssertEqual(c[4].low, -0.25, accuracy: 0.01)
        XCTAssertEqual(c[6].high, 0.9, accuracy: 0.01, "a single-sample peak survives reduction"); XCTAssertLessThan(c[6].rms, 0.1)
        XCTAssertEqual(w.columns(4, in: 0.5...0.75)[0].high, 0.5, accuracy: 0.01)
        XCTAssertEqual(Waveform(data: w.encoded()), w)
        XCTAssertNil(Waveform(data: w.encoded().dropLast(5))); XCTAssertNil(Waveform(data: Data()))
    }

    /// Kick, off-beat hat and a chord pad at a known tempo.
    private func groove(bpm: Double, chords: [[Double]], rate: Double = 44_100, seconds: Double = 24) -> [Float] {
        let beat = 60 / bpm * rate, hat = Signal.noise(4_000, amplitude: 0.15)
        return (0..<Int(seconds * rate)).map { i in
            let pos = Double(i).truncatingRemainder(dividingBy: beat) / rate
            let off = (Double(i) + beat / 2).truncatingRemainder(dividingBy: beat)
            var v = 0.7 * exp(-pos * 18) * sin(2 * .pi * (48 * pos + 6 * (1 - exp(-pos * 30))))
            if off < 3_000 { v += Double(hat[Int(off)]) * exp(-off / 500) }
            let chord = chords[Int(Double(i) / beat / 4) % chords.count]
            for f in chord { v += 0.07 * sin(2 * .pi * f * Double(i) / rate) + 0.02 * sin(4 * .pi * f * Double(i) / rate) }
            return Float(v)
        }
    }

    private func analyse(_ x: [Float], rate: Double = 44_100) -> MusicAnalyzer {
        let a = MusicAnalyzer(sampleRate: rate)
        x.withUnsafeBufferPointer { p in
            var at = 0
            while at < x.count { let n = min(8_192, x.count - at); a.append([p.baseAddress! + at], frames: n); at += n }
        }
        return a
    }

    func testTempo() {
        let c = [261.63, 329.63, 392.0]
        for bpm in [72.0, 92.5, 120, 128, 140, 174] {
            let t = analyse(groove(bpm: bpm, chords: [c])).tempo()
            XCTAssertNotNil(t); guard let t else { continue }
            // Half and double time are legitimate readings of the same pulse.
            XCTAssertTrue([0.5, 1, 2].contains { abs(t - bpm * $0) < 0.6 }, "\(bpm) → \(t)")
        }
        XCTAssertNil(analyse(Signal.sine(440, seconds: 12, rate: 44_100)).tempo(), "a steady tone has no tempo")
        XCTAssertNil(analyse([Float](repeating: 0, count: 441_000)).tempo())
    }

    func testKey() {
        func n(_ s: Int) -> Double { 440 * pow(2, Double(s - 69) / 12) }
        let gMajor = [[n(43), n(59), n(62), n(67)], [n(48), n(60), n(64), n(67)], [n(50), n(62), n(66), n(69)], [n(43), n(59), n(62), n(67)]]
        XCTAssertEqual(analyse(groove(bpm: 100, chords: gMajor)).key(), "G")
        let aMinor = [[n(45), n(60), n(64), n(69)], [n(50), n(62), n(65), n(69)], [n(52), n(64), n(68), n(71)], [n(45), n(60), n(64), n(69)]]
        XCTAssertEqual(analyse(groove(bpm: 100, chords: aMinor)).key(), "Am")
        XCTAssertNil(analyse([Float](repeating: 0, count: 441_000)).key())
    }

    func testSpectrumBarsFollowTheSignal() {
        let s = SpectrumAnalyzer(bars: 48)
        s.update(samples: Signal.sine(100, amplitude: 0.5, seconds: 4096.0 / 48_000), sampleRate: 48_000, dt: 0.016)
        let loudest = s.bars.indices.max { s.bars[$0] < s.bars[$1] }!
        XCTAssertEqual(32 * pow(500, (Double(loudest) + 0.5) / 48), 100, accuracy: 30, "within one bar and one FFT bin")
        for _ in 0..<60 { s.update(samples: [Float](repeating: 0, count: 4096), sampleRate: 48_000, dt: 0.016) }
        XCTAssertLessThan(s.bars.max()!, 0.02)
    }

    private struct Split: StemEstimator {
        let frames = 64, bins = 1024
        // Gives the lowest bins to "bass" and everything else to "vocals".
        func estimate(_ m: [Float]) -> [[Float]] {
            (0..<4).map { s in (0..<m.count).map { i in (i % 1024 < 20) == (s == 2) && (s == 2 || s == 0) ? 1 : 0 } }
        }
    }

    func testStemPipelineReconstructsAndSeparates() throws {
        for length in [1, 5_000, 150_001] {
            let low = Signal.sine(80, seconds: 4, rate: 44_100), high = Signal.sine(3_000, seconds: 4, rate: 44_100)
            let x = (0..<length).map { low[$0] + high[$0] }
            var out = [[Float]](repeating: [], count: 4)
            try StemPipeline(estimator: Split()).run(totalFrames: length, read: { o, c, l, r in
                for i in 0..<c { l[i] = x[o + i]; r[i] = -x[o + i] }; return c
            }, write: { s in for i in 0..<4 { out[i] += s[i][0]; XCTAssertEqual(s[i][0].count, s[i][1].count) } }, progress: { _ in })
            for o in out { XCTAssertEqual(o.count, length) }
            for i in stride(from: 0, to: length, by: 101) {
                XCTAssertEqual(out[0][i] + out[1][i] + out[2][i] + out[3][i], x[i], accuracy: 2e-4, "sum equals the mix at \(i)")
            }
            guard length > 100_000 else { continue }
            XCTAssertEqual(magnitude(out[2][44_100..<88_200], at: 80, rate: 44_100), 0.25, accuracy: 0.005)
            XCTAssertLessThan(magnitude(out[2][44_100..<88_200], at: 3_000, rate: 44_100), 1e-3)
            XCTAssertLessThan(magnitude(out[0][44_100..<88_200], at: 80, rate: 44_100), 1e-2)
        }
    }

    func testTimelineMapsLoopsToSource() {
        var t = PlaybackTimeline()
        for s in PlaybackTimeline.plan(from: 500, loop: 1_000..<2_000, total: 10_000, horizon: 3_000) { t.append(source: s.source, length: s.length) }
        XCTAssertEqual(t.position(atClock: 0), 500); XCTAssertEqual(t.position(atClock: 1_499), 1_999)
        XCTAssertEqual(t.position(atClock: 1_500), 1_000); XCTAssertEqual(t.position(atClock: 2_750), 1_250)
        XCTAssertGreaterThanOrEqual(t.end, 3_000)
        let past = PlaybackTimeline.plan(from: 5_000, loop: 1_000..<2_000, total: 10_000, horizon: 100)
        XCTAssertEqual(past.count, 1); XCTAssertEqual(past[0].length, 5_000)
        XCTAssertTrue(PlaybackTimeline.plan(from: 10_000, loop: nil, total: 10_000, horizon: 1).isEmpty)
    }
}
