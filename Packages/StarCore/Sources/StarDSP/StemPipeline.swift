import Foundation

public enum Stem: String, Codable, CaseIterable, Sendable {
    case vocals, drums, bass, other
}

/// Anything that can estimate how much of each time-frequency cell belongs to each stem.
/// The app ships a Core ML implementation; a better model only has to satisfy this.
public protocol StemEstimator {
    /// Model geometry. `bins` counts from DC upward and may be fewer than the STFT's bins.
    var frames: Int { get }
    var bins: Int { get }
    /// `magnitude` is laid out [channel][frame][bin]. Returns one array of the same layout per stem,
    /// in `Stem.allCases` order.
    func estimate(_ magnitude: [Float]) throws -> [[Float]]
}

/// Masking-based separation: STFT → model → ratio masks → inverse STFT.
///
/// Masks for each cell sum to one, so the four stems always add back up to the original mix.
/// Works in fixed-size chunks; a whole album side needs no more memory than one chunk.
public final class StemPipeline {
    public static let sampleRate = 44_100.0
    static let size = 4096, hop = 1024
    /// Model frames shared by neighbouring chunks and crossfaded, which hides chunk boundaries.
    static let overlap = 32

    private let estimator: StemEstimator
    private let fft = RealFFT(size: size)
    private let window = RealFFT.hann(size)

    public init(estimator: StemEstimator) { self.estimator = estimator }

    /// `read` fills left/right with up to `count` frames starting at `offset` and returns how many
    /// it delivered. `write` receives consecutive output for all stems, [stem][channel].
    public func run(totalFrames: Int,
                    read: (_ offset: Int, _ count: Int, _ l: inout [Float], _ r: inout [Float]) throws -> Int,
                    write: (_ stems: [[[Float]]]) throws -> Void,
                    progress: (Double) -> Void,
                    isCancelled: () -> Bool = { false }) throws {
        let T = estimator.frames, F = estimator.bins, full = Self.size / 2 + 1, stems = Stem.allCases.count
        let advance = T - Self.overlap
        // One window of silence in front gives the first samples full overlap.
        let lead = Self.size - Self.hop
        let totalSTFT = (totalFrames + lead + Self.hop - 1) / Self.hop
        // Carry per stem/channel: output samples still missing overlap from the next chunk.
        var tail = [[[Float]]](repeating: [[Float]](repeating: [Float](repeating: 0, count: Self.size), count: 2), count: stems)
        var previousMasks: [[Float]]? = nil
        var re = [Float](repeating: 0, count: full), im = re, y = [Float](repeating: 0, count: Self.size), x = y
        var emitted = 0
        var start = 0
        while start < totalSTFT {
            if isCancelled() { throw CancellationError() }
            let need = (T - 1) * Self.hop + Self.size
            let from = start * Self.hop - lead
            var l = [Float](repeating: 0, count: need), r = l
            let skip = max(0, -from), want = min(need - skip, totalFrames - max(from, 0))
            if want > 0 {
                var tl = [Float](repeating: 0, count: want), tr = tl
                let got = try read(max(from, 0), want, &tl, &tr)
                for i in 0..<min(got, want) { l[skip + i] = tl[i]; r[skip + i] = tr[i] }
            }
            // Forward transform of every frame, both channels.
            var spec = [[Float]](repeating: [Float](repeating: 0, count: T * full), count: 4)
            var mag = [Float](repeating: 0, count: 2 * T * F)
            for c in 0..<2 {
                for t in 0..<T {
                    for i in 0..<Self.size { x[i] = (c == 0 ? l[t * Self.hop + i] : r[t * Self.hop + i]) * window[i] }
                    fft.forward(x, real: &re, imag: &im)
                    let o = t * full, m = (c * T + t) * F
                    for k in 0..<full { spec[c * 2][o + k] = re[k]; spec[c * 2 + 1][o + k] = im[k] }
                    for k in 0..<F { mag[m + k] = (re[k] * re[k] + im[k] * im[k]).squareRoot() }
                }
            }
            var masks = try estimator.estimate(mag)
            precondition(masks.count == stems)
            Self.normalise(&masks)
            if let previousMasks {
                for s in 0..<stems {
                    for c in 0..<2 {
                        for t in 0..<Self.overlap {
                            let a = (Float(t) + 0.5) / Float(Self.overlap), o = (c * T + t) * F, p = (c * T + t + advance) * F
                            for k in 0..<F { masks[s][o + k] = masks[s][o + k] * a + previousMasks[s][p + k] * (1 - a) }
                        }
                    }
                }
            }
            let last = start + advance >= totalSTFT
            let use = last ? min(T, totalSTFT - start) : advance
            var out = [[[Float]]](repeating: [[Float]](repeating: [Float](repeating: 0, count: use * Self.hop + Self.size), count: 2), count: stems)
            for s in 0..<stems {
                for c in 0..<2 {
                    for i in 0..<Self.size { out[s][c][i] = tail[s][c][i] }
                    for t in 0..<use {
                        let o = t * full, m = (c * T + t) * F
                        // The model stops at 11 kHz. Above that the mask continues with the average of
                        // its top band, so air and cymbals follow the stem that owns them just below.
                        var ext: Float = 0
                        let topStart = F * 3 / 4
                        for k in topStart..<F { ext += masks[s][m + k] }
                        ext /= Float(F - topStart)
                        for k in 0..<full {
                            let g = k < F ? masks[s][m + k] : ext
                            re[k] = spec[c * 2][o + k] * g; im[k] = spec[c * 2 + 1][o + k] * g
                        }
                        fft.inverse(real: re, imag: im, into: &y)
                        // Hann analysis and synthesis at 75 % overlap sum to 1.5.
                        for i in 0..<Self.size { out[s][c][t * Self.hop + i] += y[i] * window[i] / 1.5 }
                    }
                    for i in 0..<Self.size { tail[s][c][i] = out[s][c][use * Self.hop + i] }
                }
            }
            // Drop the lead-in, and never write past the source's length.
            let a = start == 0 ? lead : 0, b = use * Self.hop
            let n = min(b - a, totalFrames - emitted)
            if n > 0 { try write(out.map { $0.map { Array($0[a..<a + n]) } }); emitted += n }
            previousMasks = masks
            start += last ? totalSTFT : advance
            progress(min(1, Double(emitted) / Double(max(totalFrames, 1))))
        }
        // The very last window overlap can extend past the final full hop.
        if emitted < totalFrames {
            let n = min(totalFrames - emitted, Self.size)
            try write(tail.map { $0.map { Array($0[0..<n]) } })
        }
        progress(1)
    }

    /// Squared-ratio masks as in the model's reference implementation.
    static func normalise(_ m: inout [[Float]]) {
        let n = m[0].count, s = m.count, share = 1e-10 / Float(s)
        for i in 0..<n {
            var sum: Float = 1e-10
            for j in 0..<s { m[j][i] *= m[j][i]; sum += m[j][i] }
            for j in 0..<s { m[j][i] = (m[j][i] + share) / sum }
        }
    }
}
