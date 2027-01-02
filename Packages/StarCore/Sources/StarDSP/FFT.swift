import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// Real-input FFT producing `size/2 + 1` bins. Uses vDSP on Apple platforms and a portable
/// radix-2 transform elsewhere; both share the textbook scaling (forward unscaled, inverse 1/N).
public final class RealFFT {
    public let size: Int
    public var bins: Int { size / 2 + 1 }

    #if canImport(Accelerate)
    private let setup: FFTSetup
    private let log2n: vDSP_Length
    private var sr: [Float], si: [Float]
    #else
    private var re: [Float], im: [Float]
    private let cosT: [Float], sinT: [Float]
    private let reversed: [Int]
    #endif

    public init(size: Int) {
        precondition(size >= 8 && size & (size - 1) == 0)
        self.size = size
        #if canImport(Accelerate)
        log2n = vDSP_Length(size.trailingZeroBitCount)
        setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        sr = .init(repeating: 0, count: size / 2); si = sr
        #else
        re = .init(repeating: 0, count: size); im = re
        cosT = (0..<size / 2).map { Float(cos(2 * Double.pi * Double($0) / Double(size))) }
        sinT = (0..<size / 2).map { Float(-sin(2 * Double.pi * Double($0) / Double(size))) }
        let bits = size.trailingZeroBitCount
        reversed = (0..<size).map { i in
            var r = 0; for b in 0..<bits where i & (1 << b) != 0 { r |= 1 << (bits - 1 - b) }; return r
        }
        #endif
    }

    deinit {
        #if canImport(Accelerate)
        vDSP_destroy_fftsetup(setup)
        #endif
    }

    public func forward(_ x: UnsafePointer<Float>, real: UnsafeMutablePointer<Float>, imag: UnsafeMutablePointer<Float>) {
        #if canImport(Accelerate)
        let half = size / 2
        sr.withUnsafeMutableBufferPointer { r in
            si.withUnsafeMutableBufferPointer { i in
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                x.withMemoryRebound(to: DSPComplex.self, capacity: half) { vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half)) }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
                // zrip packs Nyquist into imag[0] and returns twice the true values.
                var s: Float = 0.5
                vDSP_vsmul(r.baseAddress!, 1, &s, real, 1, vDSP_Length(half))
                vDSP_vsmul(i.baseAddress!, 1, &s, imag, 1, vDSP_Length(half))
                real[half] = imag[0]; imag[half] = 0; imag[0] = 0
            }
        }
        #else
        for i in 0..<size { re[i] = x[reversed[i]]; im[i] = 0 }
        transform()
        for i in 0...size / 2 { real[i] = re[i]; imag[i] = im[i] }
        #endif
    }

    public func inverse(real: UnsafePointer<Float>, imag: UnsafePointer<Float>, into y: UnsafeMutablePointer<Float>) {
        #if canImport(Accelerate)
        let half = size / 2
        sr.withUnsafeMutableBufferPointer { r in
            si.withUnsafeMutableBufferPointer { i in
                r.baseAddress!.update(from: real, count: half); i.baseAddress!.update(from: imag, count: half)
                i[0] = real[half]
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Inverse))
                y.withMemoryRebound(to: DSPComplex.self, capacity: half) { vDSP_ztoc(&split, 1, $0, 2, vDSP_Length(half)) }
                var s = 1 / Float(size)
                vDSP_vsmul(y, 1, &s, y, 1, vDSP_Length(size))
            }
        }
        #else
        // Conjugate in, forward transform, scale: the result is real so no second conjugate.
        for i in 0..<size {
            let j = reversed[i], k = j <= size / 2 ? j : size - j
            re[i] = real[k]; im[i] = j <= size / 2 ? -imag[k] : imag[k]
        }
        transform()
        let s = 1 / Float(size)
        for i in 0..<size { y[i] = re[i] * s }
        #endif
    }

    #if !canImport(Accelerate)
    private func transform() {
        re.withUnsafeMutableBufferPointer { re in
            im.withUnsafeMutableBufferPointer { im in
                cosT.withUnsafeBufferPointer { c in
                    sinT.withUnsafeBufferPointer { s in
                        var len = 2
                        while len <= size {
                            let half = len / 2, step = size / len
                            var i = 0
                            while i < size {
                                var t = 0
                                for j in i..<i + half {
                                    let wr = c[t], wi = s[t], q = j + half
                                    let xr = re[q] * wr - im[q] * wi, xi = re[q] * wi + im[q] * wr
                                    re[q] = re[j] - xr; im[q] = im[j] - xi
                                    re[j] += xr; im[j] += xi
                                    t += step
                                }
                                i += len
                            }
                            len <<= 1
                        }
                    }
                }
            }
        }
    }
    #endif

    public static func hann(_ n: Int) -> [Float] {
        (0..<n).map { Float(0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(n))) }
    }
}

/// Turns the chain's output tap into smoothed, logarithmically spaced bars for visualizers.
public final class SpectrumAnalyzer {
    private let fft = RealFFT(size: 4096)
    private let window = RealFFT.hann(4096)
    private var input = [Float](repeating: 0, count: 4096), re = [Float](repeating: 0, count: 2049), im = [Float](repeating: 0, count: 2049)
    public private(set) var bars: [Float]
    public private(set) var waveform = [Float](repeating: 0, count: 256)
    public private(set) var bass: Float = 0

    public init(bars: Int = 48) { self.bars = .init(repeating: 0, count: bars) }

    /// Each bar is 0...1 over a 66 dB range, rising quickly and falling smoothly.
    public func update(from chain: DSPChain, sampleRate: Double, dt: Double) {
        chain.copyTap(into: &input)
        update(samples: input, sampleRate: sampleRate, dt: dt)
    }

    public func update(samples: [Float], sampleRate: Double, dt: Double) {
        precondition(samples.count == 4096)
        for i in 0..<256 { waveform[i] = samples[4096 - 1024 + i * 4] }
        var x = samples
        for i in 0..<4096 { x[i] *= window[i] }
        fft.forward(x, real: &re, imag: &im)
        let n = bars.count, fall = Float(1 - exp(-dt / 0.16))
        for b in 0..<n {
            let lo = 32 * pow(500, Double(b) / Double(n)), hi = 32 * pow(500, Double(b + 1) / Double(n))
            let i0 = max(1, Int(lo / sampleRate * 4096)), i1 = min(2048, max(i0, Int(hi / sampleRate * 4096)))
            var p: Float = 0
            for i in i0...i1 { p = max(p, re[i] * re[i] + im[i] * im[i]) }
            // A full-scale sine peaks at N/4 under a Hann window. Tilt compensates music's falling spectrum.
            let dB = 10 * log10(p / (1024 * 1024) + 1e-12) + 3 * Float(log2(lo / 250))
            let v = min(max((dB + 66) / 66, 0), 1)
            bars[b] = v > bars[b] ? bars[b] + (v - bars[b]) * 0.7 : bars[b] + (v - bars[b]) * fall
        }
        bass = bars.prefix(max(1, n / 6)).reduce(0, +) / Float(max(1, n / 6))
    }
}

/// The sound that is playing as one line over frequency, in dB, for drawing behind the equalizer's curve.
public final class SpectrumTrace {
    public static let silence: Float = -96
    private static let size = 8_192
    private let fft = RealFFT(size: size), window = RealFFT.hann(size)
    private var input = [Float](repeating: 0, count: size), re = [Float](repeating: 0, count: size / 2 + 1), im = [Float](repeating: 0, count: size / 2 + 1)
    /// One level for each point, evenly spaced from 20 Hz to 20 kHz on a logarithmic scale. A full-scale tone reads 0 dB.
    public private(set) var levels: [Float]

    public init(points: Int = 120) { levels = .init(repeating: Self.silence, count: points) }

    public static func frequency(_ i: Int, of points: Int) -> Double { 20 * pow(1_000, Double(i) / Double(points - 1)) }

    public func update(from chain: DSPChain, dt: Double) { chain.copyTap(into: &input); measure(chain.sampleRate, dt) }
    public func update(samples: [Float], sampleRate: Double, dt: Double) { precondition(samples.count == Self.size); input = samples; measure(sampleRate, dt) }

    private func measure(_ rate: Double, _ dt: Double) {
        for i in 0..<Self.size { input[i] *= window[i] }
        fft.forward(input, real: &re, imag: &im)
        let n = levels.count, last = Self.size / 2, rise = Float(1 - exp(-dt / 0.03)), fall = Float(1 - exp(-dt / 0.22)), half = pow(1_000, 0.5 / Double(n - 1))
        func power(_ i: Int) -> Float { let i = min(max(i, 1), last); return re[i] * re[i] + im[i] * im[i] }
        for k in 0..<n {
            let f = Self.frequency(k, of: n) / rate * Double(Self.size), lo = f / half, hi = f * half
            var p: Float
            if hi - lo < 1.5 { // Between two bins down low: glide from one to the next in place of drawing steps.
                let i = Int(f), t = Float(f - Double(i)); p = power(i) + (power(i + 1) - power(i)) * t
            } else { p = 0; for i in Int(lo.rounded())...max(Int(lo.rounded()), Int(hi.rounded())) { p = max(p, power(i)) } }
            if f >= Double(last) { p = 0 }
            let full = Float(Self.size) / 4, dB = max(10 * log10(p / (full * full) + 1e-12), Self.silence)
            levels[k] += (dB - levels[k]) * (dB > levels[k] ? rise : fall)
        }
    }
}
