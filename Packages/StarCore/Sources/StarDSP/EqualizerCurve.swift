import Foundation

/// A set of bands written as plain numbers, so the graph can glide from one setting to the next. At rest it gives exactly
/// what `EqualizerResponse` gives for the same bands: the same coefficients the filters run on, never a likeness of them.
public struct EqualizerCurve: Equatable, Sendable {
    public let kinds: [FilterKind]
    /// Four for each band: the octave of its frequency, gain in dB, Q, and how much of it counts (1 on, 0 off).
    public var values: [Double]
    public let sampleRate: Double

    public init(_ bands: [EqualizerBand], on: Bool = true, sampleRate: Double) {
        kinds = bands.map(\.kind); self.sampleRate = sampleRate
        values = bands.flatMap { [log2($0.frequency), $0.gainDB, $0.q, on && $0.enabled ? 1 : 0] }
    }

    /// Only one of the bands.
    public func only(_ i: Int) -> EqualizerCurve { var c = self; for j in kinds.indices where j != i { c.values[j * 4 + 3] = 0 }; return c }

    public func gains(at frequencies: [Double]) -> [Double] {
        var out = [Double](repeating: 0, count: frequencies.count)
        for i in kinds.indices {
            let v = values[(i * 4)..<(i * 4 + 4)], a = v.startIndex, share = v[a + 3]
            guard share > 0, !(kinds[i].usesGain && v[a + 1] == 0) else { continue }
            let c = SVFCoefficients(kind: kinds[i], frequency: exp2(v[a]), gain: v[a + 1], q: v[a + 2], sampleRate: sampleRate)
            for j in frequencies.indices { out[j] += share * c.magnitudeDB(at: frequencies[j], sampleRate: sampleRate) }
        }
        return out
    }
    public func gainDB(at f: Double) -> Double { gains(at: [f])[0] }
}

/// Reads what people type for a frequency, a gain or a Q: "58", "1.2k", "1,2 kHz", "−6 dB", "+3".
public enum NumberEntry {
    public static func value(_ text: String) -> Double? {
        var s = text.lowercased().replacingOccurrences(of: "\u{2212}", with: "-").replacingOccurrences(of: ",", with: ".").filter { !$0.isWhitespace }
        for unit in ["hz", "db", "q:", "q"] { s = s.replacingOccurrences(of: unit, with: "") }
        var scale = 1.0
        if s.hasSuffix("k") { s.removeLast(); scale = 1_000 }
        guard !s.isEmpty, s.allSatisfy({ $0.isASCII && ($0.isNumber || "+-.".contains($0)) }), let v = Double(s), v.isFinite else { return nil }
        return v * scale
    }
}
