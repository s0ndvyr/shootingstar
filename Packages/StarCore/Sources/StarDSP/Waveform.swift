import Foundation

/// Peak and RMS summary of a whole file, computed from its decoded samples.
public struct Waveform: Equatable, Sendable {
    public static let framesPerBin = 512
    public let sampleRate: Double
    public let frames: Int
    public var low: [Int8] = []
    public var high: [Int8] = []
    public var rms: [UInt8] = []

    public var count: Int { high.count }
    public var duration: Double { sampleRate > 0 ? Double(frames) / sampleRate : 0 }

    public struct Column: Equatable, Sendable {
        public static let silent = Column(low: 0, high: 0, rms: 0)
        public var low: Float, high: Float, rms: Float
        public var magnitude: Float { max(-low, high) }
    }

    /// Reduces a time range (fractions of the whole) to `columns` bins without skipping any peak.
    public func columns(_ columns: Int, in range: ClosedRange<Double> = 0...1) -> [Column] {
        guard count > 0, columns > 0 else { return Array(repeating: .init(low: 0, high: 0, rms: 0), count: max(columns, 0)) }
        let a = range.lowerBound * Double(count), span = (range.upperBound - range.lowerBound) * Double(count)
        return (0..<columns).map { c in
            let i0 = min(max(Int(a + span * Double(c) / Double(columns)), 0), count - 1)
            let i1 = min(max(Int((a + span * Double(c + 1) / Double(columns)).rounded(.up)), i0 + 1), count)
            var lo: Int8 = 0, hi: Int8 = 0, sq: Float = 0
            for i in i0..<i1 {
                lo = min(lo, low[i]); hi = max(hi, high[i])
                let r = Float(rms[i]) / 255; sq += r * r
            }
            return .init(low: Float(lo) / 127, high: Float(hi) / 127, rms: (sq / Float(i1 - i0)).squareRoot())
        }
    }

    private static let magic: [UInt8] = Array("SWF1".utf8)

    public func encoded() -> Data {
        var d = Data(Self.magic)
        withUnsafeBytes(of: sampleRate.bitPattern.littleEndian) { d.append(contentsOf: $0) }
        withUnsafeBytes(of: UInt64(frames).littleEndian) { d.append(contentsOf: $0) }
        withUnsafeBytes(of: UInt32(count).littleEndian) { d.append(contentsOf: $0) }
        d.append(contentsOf: low.map { UInt8(bitPattern: $0) })
        d.append(contentsOf: high.map { UInt8(bitPattern: $0) })
        d.append(contentsOf: rms)
        return d
    }

    /// Returns nil for anything malformed so a damaged cache is regenerated, not trusted.
    public init?(data: Data) {
        let b = [UInt8](data)
        guard b.count >= 24, Array(b[0..<4]) == Self.magic else { return nil }
        func u(_ at: Int, _ n: Int) -> UInt64 { (0..<n).reduce(0) { $0 | UInt64(b[at + $1]) << UInt64(8 * $1) } }
        sampleRate = Double(bitPattern: u(4, 8)); frames = Int(clamping: u(12, 8))
        let n = Int(u(20, 4))
        guard sampleRate.isFinite, sampleRate > 0, b.count == 24 + 3 * n else { return nil }
        low = b[24..<24 + n].map { Int8(bitPattern: $0) }
        high = b[24 + n..<24 + 2 * n].map { Int8(bitPattern: $0) }
        rms = Array(b[(24 + 2 * n)...])
    }

    init(sampleRate: Double, frames: Int, low: [Int8], high: [Int8], rms: [UInt8]) {
        self.sampleRate = sampleRate; self.frames = frames; self.low = low; self.high = high; self.rms = rms
    }
}

/// Streaming builder, so files of any length are summarised in constant memory.
public struct WaveformBuilder {
    private var lo: Float = 0, hi: Float = 0, sq: Float = 0, n = 0, total = 0
    private var low: [Int8] = [], high: [Int8] = [], rms: [UInt8] = []
    private let sampleRate: Double

    public init(sampleRate: Double) { self.sampleRate = sampleRate }

    public mutating func append(_ channels: [UnsafePointer<Float>], frames: Int) {
        let scale = 1 / Float(channels.count)
        for i in 0..<frames {
            var s: Float = 0
            for c in channels { let v = c[i]; lo = min(lo, v); hi = max(hi, v); s += v * v }
            sq += s * scale; n += 1
            if n == Waveform.framesPerBin { flush() }
        }
        total += frames
    }

    private mutating func flush() {
        low.append(Int8(max(-127, min(127, (lo * 127).rounded(.down)))))
        high.append(Int8(max(-127, min(127, (hi * 127).rounded(.up)))))
        rms.append(UInt8(max(0, min(255, (sq / Float(n)).squareRoot() * 255))))
        lo = 0; hi = 0; sq = 0; n = 0
    }

    public mutating func finish() -> Waveform {
        if n > 0 { flush() }
        return Waveform(sampleRate: sampleRate, frames: total, low: low, high: high, rms: rms)
    }
}
