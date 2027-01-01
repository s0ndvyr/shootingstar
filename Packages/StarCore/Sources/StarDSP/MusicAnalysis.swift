import Foundation

/// Streaming tempo and key estimation. Both return nil rather than guess when the evidence is thin.
public final class MusicAnalyzer {
    private let decimation: Int
    private let rate: Double
    private var pending: [Float] = []
    private var acc: Float = 0, accN = 0
    private static let hop = 256, size = 1024
    private let onsetFFT = RealFFT(size: 1024), window = RealFFT.hann(1024)
    private var previous = [Float](repeating: 0, count: 513)
    private var onset: [Float] = []
    private let keyFFT = RealFFT(size: 8192), keyWindow = RealFFT.hann(8192)
    private var keyBuffer: [Float] = []
    private var chroma = [Double](repeating: 0, count: 12)
    private var bassChroma = [Double](repeating: 0, count: 12)
    private var re = [Float](repeating: 0, count: 4097), im = [Float](repeating: 0, count: 4097)
    private let limit: Int
    private var seen = 0

    /// Analyses at most `maxSeconds`, which bounds the cost of very long recordings.
    public init(sampleRate: Double, maxSeconds: Double = 240) {
        decimation = max(1, Int((sampleRate / 22_050).rounded()))
        rate = sampleRate / Double(decimation)
        limit = Int(maxSeconds * rate)
    }

    public var isFull: Bool { seen >= limit }

    public func append(_ channels: [UnsafePointer<Float>], frames: Int) {
        guard !isFull else { return }
        let scale = 1 / Float(channels.count * decimation)
        for i in 0..<frames {
            for c in channels { acc += c[i] }
            accN += 1
            if accN == decimation { let v = acc * scale; pending.append(v); keyBuffer.append(v); acc = 0; accN = 0; seen += 1 }
        }
        drainOnsets(); drainKey()
    }

    private func drainOnsets() {
        var at = 0
        var x = [Float](repeating: 0, count: Self.size)
        while pending.count - at >= Self.size {
            for i in 0..<Self.size { x[i] = pending[at + i] * window[i] }
            onsetFFT.forward(x, real: &re, imag: &im)
            var flux: Float = 0
            for k in 1..<513 {
                let m = log1p(100 * (re[k] * re[k] + im[k] * im[k]).squareRoot() / 256)
                flux += max(0, m - previous[k]); previous[k] = m
            }
            onset.append(flux); at += Self.hop
        }
        pending.removeFirst(at)
    }

    private func drainKey() {
        var at = 0
        var x = [Float](repeating: 0, count: 8192)
        while keyBuffer.count - at >= 8192 {
            for i in 0..<8192 { x[i] = keyBuffer[at + i] * keyWindow[i] }
            keyFFT.forward(x, real: &re, imag: &im)
            var frame = [Double](repeating: 0, count: 12), low = frame
            let hz = rate / 8192
            for k in Int(60 / hz)..<min(4096, Int(2_200 / hz)) {
                let m = (re[k] * re[k] + im[k] * im[k]).squareRoot()
                // Only spectral peaks vote; broadband drums would otherwise smear the chroma.
                let l = (re[k - 1] * re[k - 1] + im[k - 1] * im[k - 1]).squareRoot()
                let r = (re[k + 1] * re[k + 1] + im[k + 1] * im[k + 1]).squareRoot()
                guard m > l, m >= r, m > 1e-3 else { continue }
                let off = Double(0.5 * (l - r) / (l - 2 * m + r))
                let f = (Double(k) + off) * hz
                let note = 69 + 12 * log2(f / 440)
                let pc = ((Int(note.rounded()) % 12) + 12) % 12
                let tune = 1 - 2 * abs(note - note.rounded())
                frame[pc] += Double(m).squareRoot() * tune
                if f < 220 { low[pc] += Double(m).squareRoot() * tune }
            }
            let s = frame.reduce(0, +), ls = low.reduce(0, +)
            if s > 0 { for i in 0..<12 { chroma[i] += frame[i] / s } }
            if ls > 0 { for i in 0..<12 { bassChroma[i] += low[i] / ls } }
            at += 8192
        }
        keyBuffer.removeFirst(at)
    }

    public func tempo() -> Double? {
        let fps = rate / Double(Self.hop), n = onset.count
        guard Double(n) > fps * 6 else { return nil }
        // Remove the slow trend so loudness changes do not look like rhythm.
        let w = Int(fps * 0.4)
        var prefix = [Float](repeating: 0, count: n + 1)
        for i in 0..<n { prefix[i + 1] = prefix[i] + onset[i] }
        let o = (0..<n).map { i -> Float in
            let a = max(0, i - w), b = min(n, i + w + 1)
            return max(0, onset[i] - (prefix[b] - prefix[a]) / Float(b - a))
        }
        let energy = o.reduce(0) { $0 + $1 * $1 }
        guard energy > 1e-3 else { return nil }
        let maxLag = min(n / 2, Int(fps * 60 / 50 * 4) + 2)
        var ac = [Float](repeating: 0, count: maxLag + 1)
        for lag in 1...maxLag {
            var s: Float = 0
            for i in 0..<(n - lag) { s += o[i] * o[i + lag] }
            ac[lag] = s / energy * Float(n) / Float(n - lag)
        }
        func at(_ x: Double) -> Double {
            let i = Int(x); guard i + 1 <= maxLag else { return 0 }
            return Double(ac[i]) + (x - Double(i)) * Double(ac[i + 1] - ac[i])
        }
        var best = (score: 0.0, bpm: 0.0), b = 55.0
        while b <= 200 {
            let lag = 60 / b * fps
            let harmonic = at(lag) + 0.6 * at(2 * lag) + 0.4 * at(4 * lag) + 0.3 * at(lag / 2)
            let prior = exp(-0.5 * pow(log2(b / 118) / 0.75, 2))
            if harmonic * prior > best.score { best = (harmonic * prior, b) }
            b += 0.25
        }
        guard best.bpm > 0, at(60 / best.bpm * fps) > 0.12 else { return nil }
        // Refine on the four-beat lag, where a fraction of a frame matters four times less.
        let coarse = 60 / best.bpm * fps * 4
        guard coarse + 4 < Double(maxLag) else { return (best.bpm * 10).rounded() / 10 }
        let centre = (Int(coarse) - 3...Int(coarse) + 4).max { ac[$0] < ac[$1] }!
        let l = Double(ac[centre - 1]), m = Double(ac[centre]), r = Double(ac[centre + 1]), d = l - 2 * m + r
        let peak = Double(centre) + (abs(d) > 1e-9 ? max(-0.5, min(0.5, 0.5 * (l - r) / d)) : 0)
        return (60 * fps * 4 / peak * 10).rounded() / 10
    }

    public static let noteNames = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]

    /// Krumhansl-Schmuckler profile correlation, with the bass helping to settle relative keys.
    public func key() -> String? {
        let total = chroma.reduce(0, +)
        guard total > 4 else { return nil }
        let major = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
        let minor = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]
        func correlation(_ p: [Double], _ root: Int) -> Double {
            let mp = p.reduce(0, +) / 12, mc = total / 12
            var n = 0.0, a = 0.0, b = 0.0
            for i in 0..<12 {
                let x = p[i] - mp, y = chroma[(i + root) % 12] - mc
                n += x * y; a += x * x; b += y * y
            }
            return b > 0 ? n / (a * b).squareRoot() : 0
        }
        let bassTotal = max(bassChroma.reduce(0, +), 1e-9)
        var scores: [(String, Double)] = []
        for r in 0..<12 {
            let lift = 0.25 * bassChroma[r] / bassTotal
            scores.append((Self.noteNames[r], correlation(major, r) + lift))
            scores.append((Self.noteNames[r] + "m", correlation(minor, r) + lift))
        }
        scores.sort { $0.1 > $1.1 }
        return scores[0].1 > 0.5 ? scores[0].0 : nil
    }
}
