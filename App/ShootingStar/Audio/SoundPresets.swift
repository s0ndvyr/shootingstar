import Foundation
import StarDSP
import StarLibrary

/// Starting points. Equalizer presets change only the equalizer; sound presets set the whole chain.
struct SoundPreset: Identifiable {
    enum Kind: String { case equalizer = "eq", sound = "sound" }
    var id: String { name }
    let name: String, detail: String, kind: Kind, profile: SoundProfile

    private init(_ n: String, _ d: String, _ k: Kind, _ f: (inout SoundProfile) -> Void) { name = n; detail = d; kind = k; var p = SoundProfile(); f(&p); profile = p }

    private static func bands(_ g: [Double]) -> EqualizerSettings { var e = EqualizerSettings(); e.advanced = true; for i in g.indices { e.bands[i].gainDB = g[i] }; return e }

    static let builtIn: [SoundPreset] = [
        .init("Deep Bass", "Weight under 60 Hz, clean low middle", .equalizer) { $0.equalizer = bands([4, 2.5, -0.5, -1, 0, 0, 0, 0.5]) },
        .init("Punch", "Kick drums step forward", .equalizer) { $0.equalizer = bands([0, 3.5, 0.5, -2, 0, 1, 0, 0]) },
        .init("Warm", "Fuller and softer", .equalizer) { $0.equalizer = bands([1, 1, 2, 1, 0, -1, -1.5, -2]) },
        .init("Clear Voice", "Less mud, more words", .equalizer) { $0.equalizer = bands([-3, -2, -1, -2, 1, 2.5, 1.5, 0.5]) },
        .init("Air", "Open and light", .equalizer) { $0.equalizer = bands([0, 0, 0, -0.5, 0, 0.5, 1.5, 3.5]) },
        .init("Late Night", "Less rumble for quiet rooms", .equalizer) { $0.equalizer = bands([-5, -3, -1, 0, 0.5, 0.5, -0.5, -2]) },
        .init("Small Speaker", "Skips bass a phone can’t play", .equalizer) { $0.equalizer = bands([-8, -3, 2, 1, 0, -1, 0.5, 1]); $0.equalizer.headroom = .full },

        .init("Glue", "Gentle compression and tape", .sound) { $0.compressor.enabled = true; $0.compressor.thresholdDB = -18; $0.compressor.ratio = 2; $0.compressor.attackMS = 25; $0.compressor.makeupDB = 2; $0.saturation.enabled = true; $0.saturation.drive = 0.15; $0.saturation.mix = 0.6 },
        .init("Cassette", "Worn tape with a slow wobble", .sound) { $0.saturation.enabled = true; $0.saturation.drive = 0.5; $0.saturation.toneHz = 7000; $0.chorus.enabled = true; $0.chorus.rateHz = 0.35; $0.chorus.depth = 0.18; $0.chorus.mix = 0.25; $0.equalizer = bands([-4, 0, 1, 1, 0, 0, -1, -5]) },
        .init("Slow Hall", "Everything from the back row", .sound) { $0.reverb.enabled = true; $0.reverb.space = .hall; $0.reverb.decay = 3.2; $0.reverb.mix = 0.35; $0.reverb.preDelayMS = 28; $0.width.enabled = true; $0.width.width = 1.25 },
        .init("Next Room", "A party behind the wall", .sound) { $0.filter.enabled = true; $0.filter.kind = .lowPass; $0.filter.cutoff = 420; $0.filter.resonance = 0.8; $0.reverb.enabled = true; $0.reverb.space = .room; $0.reverb.mix = 0.3 },
        .init("Telephone", "Narrow, mono, a little broken", .sound) { $0.filter.enabled = true; $0.filter.kind = .bandPass; $0.filter.cutoff = 1400; $0.filter.resonance = 0.7; $0.distortion.enabled = true; $0.distortion.drive = 0.3; $0.width.enabled = true; $0.width.width = 0 },
        .init("Dub Echo", "Repeats that bounce and darken", .sound) { $0.delay.enabled = true; $0.delay.sync = .dottedEighth; $0.delay.feedback = 0.55; $0.delay.mix = 0.32; $0.delay.toneHz = 2600; $0.delay.pingPong = true },
        .init("Wide Screen", "Broader sides, steady bass", .sound) { $0.width.enabled = true; $0.width.width = 1.5; $0.width.monoBelowHz = 140; $0.equalizer = bands([1, 0.5, 0, -1, 0, 0, 1, 1.5]) },
    ]

    @MainActor func apply(to d: SoundDesk) { Self.apply(profile, kind, to: d) }
    @MainActor static func apply(_ p: SoundProfile, _ k: Kind, to d: SoundDesk) {
        d.edit { if k == .equalizer { let h = $0.equalizer.headroom; $0.equalizer = p.equalizer; if p.equalizer.headroom == .balanced { $0.equalizer.headroom = h } } else { let l = $0.limiter; $0 = p; $0.limiter = l } }
    }
}
