import XCTest
@testable import StarDSP

typealias Stereo = (l: [Float], r: [Float])

enum Signal {
    static func sine(_ f: Double, amplitude: Double = 0.25, seconds: Double, rate: Double = 48_000) -> [Float] {
        (0..<Int(seconds * rate)).map { Float(amplitude * sin(2 * .pi * f * Double($0) / rate)) }
    }
    static func noise(_ n: Int, amplitude: Float = 0.3, seed: UInt64 = 1) -> [Float] {
        var s = seed &* 0x9E3779B97F4A7C15 | 1
        return (0..<n).map { _ in s ^= s << 13; s ^= s >> 7; s ^= s << 17; return (Float(s >> 40) / Float(1 << 23) - 1) * amplitude }
    }
    static func impulse(_ n: Int, _ a: Float = 0.1) -> [Float] { var x = [Float](repeating: 0, count: n); x[0] = a; return x }
}

/// Feeds audio through a chain in irregular block sizes, as a real host would.
func render(_ x: Stereo, chain: DSPChain, onBlock: ((Int) -> Void)? = nil) -> Stereo {
    var l = x.l, r = x.r, at = 0, i = 0
    let sizes = [512, 128, 471, 1024, 64, 333]
    l.withUnsafeMutableBufferPointer { l in
        r.withUnsafeMutableBufferPointer { r in
            while at < l.count {
                onBlock?(at)
                let n = min(sizes[i % sizes.count], l.count - at); i += 1
                chain.process(left: l.baseAddress! + at, right: r.baseAddress! + at, frames: n); at += n
            }
        }
    }
    return (l, r)
}

func render(_ mono: [Float], _ p: SoundProfile, rate: Double = 48_000) -> Stereo {
    let c = DSPChain(sampleRate: rate); c.apply(p); c.prepare(sampleRate: rate)
    return render((mono, mono), chain: c)
}

func rms(_ x: ArraySlice<Float>) -> Double { (x.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(max(x.count, 1))).squareRoot() }
func peak(_ x: [Float]) -> Float { x.reduce(0) { max($0, abs($1)) } }

/// Magnitude of one frequency in `x`, by correlation.
func magnitude(_ x: ArraySlice<Float>, at f: Double, rate: Double = 48_000) -> Double {
    var c = 0.0, s = 0.0
    for (i, v) in x.enumerated() { let p = 2 * .pi * f * Double(i) / rate; c += Double(v) * cos(p); s += Double(v) * sin(p) }
    return 2 * (c * c + s * s).squareRoot() / Double(x.count)
}

func transparent() -> SoundProfile { var p = SoundProfile(); p.limiter.enabled = false; p.equalizer.headroom = .off; return p }

extension DSPChain {
    convenience init(_ p: SoundProfile, rate: Double = 48_000) { self.init(sampleRate: rate); apply(p); prepare(sampleRate: rate) }
}
