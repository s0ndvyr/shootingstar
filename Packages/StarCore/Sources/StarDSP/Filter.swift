import Foundation

public enum FilterKind: Int, Codable, CaseIterable, Sendable {
    case bell, lowShelf, highShelf, lowPass, highPass, bandPass, notch

    public var usesGain: Bool { self == .bell || self == .lowShelf || self == .highShelf }
    public var isShelf: Bool { self == .lowShelf || self == .highShelf }
}

/// Trapezoidal state-variable filter coefficients (Andrew Simper's formulation).
///
/// Chosen over direct-form biquads because its state stays meaningful while coefficients
/// move, which is what makes a dragged EQ point sound smooth instead of zippering.
/// Its static response equals the usual bilinear-transform cookbook filter.
public struct SVFCoefficients: Equatable, Sendable {
    public var g, k, a1, a2, a3, m0, m1, m2: Double

    public static let identity = SVFCoefficients(g: 1, k: 1, m0: 1, m1: 0, m2: 0)

    init(g: Double, k: Double, m0: Double, m1: Double, m2: Double) {
        self.g = g; self.k = k
        a1 = 1 / (1 + g * (g + k))
        a2 = g * a1
        a3 = g * a2
        self.m0 = m0; self.m1 = m1; self.m2 = m2
    }

    public init(kind: FilterKind, frequency: Double, gain dB: Double, q: Double, sampleRate: Double) {
        let f = min(max(frequency, 10), sampleRate * 0.49)
        let w = tan(.pi * f / sampleRate)
        let q = max(q, 0.05)
        let a = pow(10, dB / 40)
        switch kind {
        case .bell:
            let k = 1 / (q * a)
            self.init(g: w, k: k, m0: 1, m1: k * (a * a - 1), m2: 0)
        case .lowShelf:
            let k = 1 / q
            self.init(g: w / a.squareRoot(), k: k, m0: 1, m1: k * (a - 1), m2: a * a - 1)
        case .highShelf:
            let k = 1 / q
            self.init(g: w * a.squareRoot(), k: k, m0: a * a, m1: k * (1 - a) * a, m2: 1 - a * a)
        case .lowPass:
            self.init(g: w, k: 1 / q, m0: 0, m1: 0, m2: 1)
        case .highPass:
            self.init(g: w, k: 1 / q, m0: 1, m1: -1 / q, m2: -1)
        case .bandPass:
            self.init(g: w, k: 1 / q, m0: 0, m1: 1 / q, m2: 0)
        case .notch:
            self.init(g: w, k: 1 / q, m0: 1, m1: -1 / q, m2: 0)
        }
    }

    struct Delta { var a1, a2, a3, m0, m1, m2: Double }

    func delta(from o: Self, over n: Double) -> Delta {
        Delta(a1: (a1 - o.a1) / n, a2: (a2 - o.a2) / n, a3: (a3 - o.a3) / n,
              m0: (m0 - o.m0) / n, m1: (m1 - o.m1) / n, m2: (m2 - o.m2) / n)
    }

    @inline(__always)
    mutating func advance(_ d: Delta) {
        a1 += d.a1; a2 += d.a2; a3 += d.a3; m0 += d.m0; m1 += d.m1; m2 += d.m2
    }

    /// Exact magnitude of the running filter at `frequency`, in dB. The EQ graph draws this.
    public func magnitudeDB(at frequency: Double, sampleRate: Double) -> Double {
        // v1 and v2 are the band- and low-pass outputs, evaluated at s = j·tan(w/2)/g.
        let s = tan(.pi * min(frequency, sampleRate * 0.4999) / sampleRate) / g
        let re = 1 - s * s, im = k * s
        let den = re * re + im * im
        let nr = m2, ni = m1 * s
        let hr = m0 + (nr * re + ni * im) / den
        let hi = (ni * re - nr * im) / den
        return 10 * log10(max(hr * hr + hi * hi, 1e-20))
    }
}

/// One stereo filter section; both channels share coefficients so the image never shifts.
struct StereoSVF {
    var c = SVFCoefficients.identity
    var ic1 = SIMD2<Double>.zero
    var ic2 = SIMD2<Double>.zero

    @inline(__always)
    mutating func tick(_ v0: SIMD2<Double>) -> SIMD2<Double> {
        let v3 = v0 - ic2
        let v1 = c.a1 * ic1 + c.a2 * v3
        let v2 = ic2 + c.a2 * ic1 + c.a3 * v3
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        return c.m0 * v0 + c.m1 * v1 + c.m2 * v2
    }

    mutating func reset() { ic1 = .zero; ic2 = .zero }
}

/// One-pole glide used for every continuous parameter.
struct Glide {
    var value: Double
    var target: Double

    init(_ v: Double) { value = v; target = v }

    @inline(__always) var isMoving: Bool { value != target }

    @inline(__always)
    mutating func step(_ k: Double) {
        let d = target - value
        if abs(d) < 1e-5 { value = target } else { value += d * k }
    }

    mutating func snap() { value = target }
}

@inline(__always) public func decibelsToGain(_ dB: Double) -> Double { pow(10, dB / 20) }
@inline(__always) public func gainToDecibels(_ g: Double) -> Double { 20 * log10(max(g, 1e-10)) }
