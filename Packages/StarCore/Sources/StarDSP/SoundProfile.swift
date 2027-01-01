import Foundation

/// Everything a listener can change about the sound. Saved per track, globally, and as presets.
public struct SoundProfile: Codable, Equatable, Sendable {
    public var equalizer = EqualizerSettings()
    public var filter = FilterSettings()
    public var compressor = CompressorSettings()
    public var saturation = DriveSettings(shape: .tape)
    public var distortion = DriveSettings(shape: .hard)
    public var chorus = ChorusSettings()
    public var width = WidthSettings()
    public var delay = DelaySettings()
    public var reverb = ReverbSettings()
    public var limiter = LimiterSettings()
    /// Output trim after the effects, before the limiter.
    public var gainDB = 0.0
    /// When true the chain passes the source through untouched, apart from output protection.
    public var bypassed = false

    public init() {}

    /// Older saved profiles may miss newer fields; missing values fall back to defaults.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? d }
        equalizer = get(.equalizer, .init())
        filter = get(.filter, .init())
        compressor = get(.compressor, .init())
        saturation = get(.saturation, .init(shape: .tape))
        distortion = get(.distortion, .init(shape: .hard))
        chorus = get(.chorus, .init())
        width = get(.width, .init())
        delay = get(.delay, .init())
        reverb = get(.reverb, .init())
        limiter = get(.limiter, .init())
        gainDB = get(.gainDB, 0)
        bypassed = get(.bypassed, false)
    }
}

public struct EqualizerBand: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: FilterKind
    public var frequency: Double
    public var gainDB: Double
    public var q: Double
    public var enabled: Bool

    public init(id: Int, kind: FilterKind, frequency: Double, gainDB: Double = 0, q: Double = 0.9, enabled: Bool = true) {
        self.id = id; self.kind = kind; self.frequency = frequency
        self.gainDB = gainDB; self.q = q; self.enabled = enabled
    }
}

/// Which part of the low end the simple Bass control reaches for.
public enum BassVoice: String, Codable, CaseIterable, Sendable {
    case kick, sub, warm
}

public enum HeadroomMode: String, Codable, CaseIterable, Sendable {
    /// No level change; the limiter handles whatever exceeds the ceiling.
    case off
    /// Gives back half of the curve's peak boost, so boosts stay audible without leaning on the limiter.
    case balanced
    /// Gives back the full peak boost; the EQ alone can never push a full-scale signal over.
    case full

    var share: Double { self == .off ? 0 : self == .balanced ? 0.5 : 1 }
}

public struct EqualizerSettings: Codable, Equatable, Sendable {
    public static let bandCount = 8
    public static let gainRange = -15.0...15.0
    public static let frequencyRange = 20.0...20_000.0
    public static let qRange = 0.2...8.0

    public var enabled = true
    public var advanced = false
    /// Simple mode: knob positions in -1...1.
    public var bass = 0.0
    public var mid = 0.0
    public var treble = 0.0
    public var bassVoice = BassVoice.kick
    public var bands = EqualizerSettings.defaultBands
    public var headroom = HeadroomMode.balanced

    public init() {}

    public static let defaultBands: [EqualizerBand] = [
        .init(id: 0, kind: .lowShelf, frequency: 45, q: 0.7),
        .init(id: 1, kind: .bell, frequency: 65, q: 1.0),
        .init(id: 2, kind: .bell, frequency: 140, q: 0.9),
        .init(id: 3, kind: .bell, frequency: 320, q: 0.9),
        .init(id: 4, kind: .bell, frequency: 900, q: 0.8),
        .init(id: 5, kind: .bell, frequency: 2_600, q: 0.8),
        .init(id: 6, kind: .bell, frequency: 6_000, q: 0.9),
        .init(id: 7, kind: .highShelf, frequency: 11_000, q: 0.7),
    ]

    /// Knob travel to dB. Slightly expanded around the centre: the first tenth of the travel
    /// covers about half a dB, a quarter covers two, and the ends reach ±12 dB.
    public static func gain(forPosition x: Double) -> Double {
        let m = min(abs(x), 1)
        return (x < 0 ? -12 : 12) * pow(m, 1.3)
    }

    public static func position(forGain dB: Double) -> Double {
        let m = min(abs(dB) / 12, 1)
        return (dB < 0 ? -1 : 1) * pow(m, 1 / 1.3)
    }

    /// The filters that actually run. Simple mode is voiced out of the same parametric bands.
    public var activeBands: [EqualizerBand] {
        guard !advanced else { return bands.filter { $0.enabled } }
        let b = Self.gain(forPosition: bass), m = Self.gain(forPosition: mid), t = Self.gain(forPosition: treble)
        var out: [EqualizerBand] = []
        // A boost is focused and clears a little low-mid mud; a cut is broad and leaves it alone.
        switch bassVoice {
        case .kick:
            out.append(.init(id: 0, kind: .bell, frequency: 62, gainDB: b, q: b > 0 ? 1.05 : 0.7))
            out.append(.init(id: 1, kind: .bell, frequency: 270, gainDB: b > 0 ? -0.22 * b : 0, q: 0.9))
        case .sub:
            out.append(.init(id: 0, kind: .lowShelf, frequency: 52, gainDB: b, q: 0.75))
            out.append(.init(id: 1, kind: .bell, frequency: 190, gainDB: b > 0 ? -0.15 * b : 0, q: 0.8))
        case .warm:
            out.append(.init(id: 0, kind: .lowShelf, frequency: 150, gainDB: b * 0.8, q: 0.6))
            out.append(.init(id: 1, kind: .bell, frequency: 420, gainDB: b > 0 ? -0.18 * b : 0, q: 0.9))
        }
        out.append(.init(id: 2, kind: .bell, frequency: 1_500, gainDB: m * 0.85, q: 0.55))
        out.append(.init(id: 3, kind: .highShelf, frequency: 6_500, gainDB: t * 0.9, q: 0.6))
        return out
    }

    /// Copies the simple voicing into the parametric bands so it can be refined by hand.
    public mutating func expandToParametric() {
        guard !advanced else { return }
        let active = activeBands
        var next = Self.defaultBands
        let slots = [1, 3, 4, 7]
        for (slot, band) in zip(slots, active) {
            next[slot] = .init(id: slot, kind: band.kind, frequency: band.frequency, gainDB: band.gainDB, q: band.q)
        }
        bands = next
        advanced = true
    }

    public var isFlat: Bool { !enabled || activeBands.allSatisfy { $0.kind.usesGain && abs($0.gainDB) < 0.005 } }
}

public struct FilterSettings: Codable, Equatable, Sendable {
    public var enabled = false
    public var kind = FilterKind.lowPass
    public var cutoff = 1_200.0
    public var resonance = 0.9
    public init() {}
}

public struct CompressorSettings: Codable, Equatable, Sendable {
    public var enabled = false
    public var thresholdDB = -20.0
    public var ratio = 3.0
    public var attackMS = 12.0
    public var releaseMS = 140.0
    public var kneeDB = 6.0
    public var makeupDB = 0.0
    public init() {}

    /// Static curve: how many dB of gain the compressor applies to a steady level.
    public func gainChangeDB(forLevel x: Double) -> Double {
        let over = x - thresholdDB, slope = 1 / max(ratio, 1) - 1
        if 2 * over < -kneeDB { return 0 }
        if kneeDB > 0, 2 * abs(over) <= kneeDB {
            let t = over + kneeDB / 2
            return slope * t * t / (2 * kneeDB)
        }
        return slope * over
    }
}

public enum DriveShape: Int, Codable, CaseIterable, Sendable { case tape, tube, hard, fold }

public struct DriveSettings: Codable, Equatable, Sendable {
    public var enabled = false
    public var shape: DriveShape
    /// 0...1, mapped to 0...30 dB of level-compensated drive.
    public var drive = 0.35
    public var toneHz = 12_000.0
    public var mix = 1.0
    public init(shape: DriveShape) { self.shape = shape }
}

public struct ChorusSettings: Codable, Equatable, Sendable {
    public var enabled = false
    public var rateHz = 0.6
    public var depth = 0.45
    public var mix = 0.4
    public init() {}
}

public struct WidthSettings: Codable, Equatable, Sendable {
    public var enabled = false
    /// 0 is mono, 1 untouched, 2 twice the side level.
    public var width = 1.3
    /// Keeps everything below this frequency centred; 0 switches it off.
    public var monoBelowHz = 110.0
    public init() {}
}

public enum NoteDivision: String, Codable, CaseIterable, Sendable {
    case half, dottedQuarter, quarter, dottedEighth, eighth, tripletEighth, sixteenth

    public var beats: Double {
        switch self {
        case .half: 2
        case .dottedQuarter: 1.5
        case .quarter: 1
        case .dottedEighth: 0.75
        case .eighth: 0.5
        case .tripletEighth: 1.0 / 3
        case .sixteenth: 0.25
        }
    }
}

public struct DelaySettings: Codable, Equatable, Sendable {
    public static let maximumSeconds = 2.0
    public var enabled = false
    public var timeMS = 380.0
    public var feedback = 0.35
    public var mix = 0.25
    public var toneHz = 5_500.0
    public var pingPong = false
    public var sync: NoteDivision?
    public init() {}

    public func seconds(bpm: Double?) -> Double {
        if let sync, let bpm, bpm > 20 { return min(60 / bpm * sync.beats, Self.maximumSeconds) }
        return min(max(timeMS / 1000, 0.001), Self.maximumSeconds)
    }
}

public enum ReverbSpace: Int, Codable, CaseIterable, Sendable {
    case booth, room, plate, hall, cathedral

    /// Scales the delay network; bigger spaces have sparser, later reflections.
    var size: Double { [0.35, 0.6, 0.8, 1.25, 1.9][rawValue] }
    var dampingHz: Double { [5_500, 7_000, 11_000, 6_500, 4_800][rawValue] }
    public var suggestedDecay: Double { [0.35, 0.8, 1.6, 2.6, 5.5][rawValue] }
}

public struct ReverbSettings: Codable, Equatable, Sendable {
    public var enabled = false
    public var space = ReverbSpace.room
    public var decay = 1.2
    public var preDelayMS = 12.0
    public var mix = 0.22
    public init() {}
}

public struct LimiterSettings: Codable, Equatable, Sendable {
    public var enabled = true
    public var ceilingDB = -0.5
    public var releaseMS = 90.0
    public init() {}
}

/// The curve the EQ graph draws, evaluated from the running coefficients.
public struct EqualizerResponse: Sendable {
    public let sampleRate: Double
    private let sections: [SVFCoefficients]

    public init(_ settings: EqualizerSettings, sampleRate: Double) {
        self.sampleRate = sampleRate
        sections = !settings.enabled ? [] : settings.activeBands.prefix(EqualizerSettings.bandCount).map {
            SVFCoefficients(kind: $0.kind, frequency: $0.frequency, gain: $0.gainDB, q: $0.q, sampleRate: sampleRate)
        }
    }

    public func gainDB(at frequency: Double) -> Double {
        sections.reduce(0) { $0 + $1.magnitudeDB(at: frequency, sampleRate: sampleRate) }
    }

    public func curve(points: Int) -> [(frequency: Double, gainDB: Double)] {
        (0..<points).map {
            let f = 20 * pow(1000, Double($0) / Double(max(points - 1, 1)))
            return (f, gainDB(at: f))
        }
    }

    public var peakGainDB: Double { max(0, curve(points: 160).map(\.gainDB).max() ?? 0) }
}

extension EqualizerSettings {
    /// Level given back ahead of the EQ according to the headroom mode.
    public func headroomDB(sampleRate: Double = 48_000) -> Double {
        guard enabled, headroom != .off, !isFlat else { return 0 }
        return -EqualizerResponse(self, sampleRate: sampleRate).peakGainDB * headroom.share
    }
}
