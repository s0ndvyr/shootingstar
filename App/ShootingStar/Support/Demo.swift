import AVFoundation
import StarDSP
import StarLibrary
import StarThemes
import UIKit

/// A throwaway library of synthesised songs for UI tests and screenshots. Compiled out of release builds.
enum Demo {
    #if DEBUG
    private static func argument(_ n: String) -> String? { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: n).flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil } }
    private static var active: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    @MainActor static func model() throws -> AppModel? {
        guard active else { return nil }
        let r = URL.temporaryDirectory.appending(path: "demo", directoryHint: .isDirectory)
        if !ProcessInfo.processInfo.arguments.contains("-keep") { try? FileManager.default.removeItem(at: r) }
        let d = UserDefaults(suiteName: "demo")!
        if !ProcessInfo.processInfo.arguments.contains("-keep") { d.removePersistentDomain(forName: "demo") }
        let m = try AppModel(paths: Paths(root: r.appending(path: "root", directoryHint: .isDirectory), caches: r.appending(path: "caches", directoryHint: .isDirectory)), defaults: d)
        if let w = argument("-world").flatMap(WorldID.init(rawValue:)) { m.settings.world = w }
        return m
    }

    private static let songs: [(String, String, String, Double)] = [
        ("Glasshouse", "Mira Vale", "Soft Machines", 92), ("Night Bus", "Mira Vale", "Soft Machines", 104), ("Paper Moons", "Mira Vale", "Soft Machines", 78),
        ("Tidal", "Ocean Motel", "Low Season", 110), ("Vacancy", "Ocean Motel", "Low Season", 96), ("Pool Lights", "Ocean Motel", "Low Season", 120),
        ("Static Bloom", "Kit Arden", "", 128), ("Hours", "Juno Park", "", 84), ("Ferris", "Juno Park", "", 140), ("Small Gods", "The Quiet Parade", "", 72),
    ]

    @MainActor static func prepare(_ m: AppModel) async {
        guard active else { return }
        if argument("-empty") == nil, m.library.snapshot.songs.isEmpty {
            let paths = m.paths, store = m.library.store, art = m.artwork
            let ids: [UUID] = await Task.detached {
                var out: [UUID] = []
                for (i, s) in songs.enumerated() {
                    let u = paths.work.appending(path: "\(s.0).wav")
                    guard (try? synth(u, bpm: s.3, root: 41 + Double(i * 5 % 12), seconds: 24)) != nil, case .added(let id)? = try? await Importer.ingest(u, folder: nil, paths: paths, store: store, artwork: art) else { continue }
                    _ = try? await store.update([id]) { t in t.title = s.0; t.artist = s.1; t.album = s.2; t.trackNumber = s.2.isEmpty ? nil : i % 3 + 1; t.bpm = s.3; t.genre = "Electronic"; t.isFavorite = i % 4 == 0; t.year = 2026 }
                    for d in 0..<(i % 4 + 1) { try? await store.record(PlayEvent(trackID: id, startedAt: Date().addingTimeInterval(-86_400 * Double(d * 2 + i % 3)), seconds: 24, completed: true)) }
                    out.append(id)
                }
                return out
            }.value
            await m.library.refresh()
            await m.library.create(.playlist, "Late Drive", with: Array(ids.prefix(5))); await m.library.create(.project, "Second Album", with: Array(ids.suffix(4)))
            if let f = await m.library.create(.folder, "Demos", with: Array(ids.suffix(2))) { await m.library.create(.folder, "Old Ideas", in: f) }
            await m.library.create(.smart, "Favorites", query: SmartQuery.builtIn[1].query)
        }
        if argument("-playing") != nil { m.player.play(m.library.snapshot.songs.filter { $0.album == "Soft Machines" }); m.player.seek(9) }
        switch argument("-screen") {
        case "player": m.playerShown = true
        case "library": m.section = .library
        case "studio": m.section = .studio; m.player.sound.edit { $0.equalizer.bass = 0.45; $0.equalizer.treble = 0.25; $0.equalizer.mid = -0.15 }
        case "worlds": m.section = .worlds
        case "record": m.section = .record
        case "songs": m.section = .library; m.stacks[.library] = [.songs]
        case let t?: if let tab = StudioTab(rawValue: t) { m.section = .studio; m.studioTab = tab }
        case nil: break
        }
    }

    /// Drums, bass and a few chords: enough structure for waveforms, meters and visualizers to show something real.
    private static func synth(_ u: URL, bpm: Double, root: Double, seconds: Double) throws {
        let sr = 44_100.0, n = Int(seconds * sr), beat = 60 / bpm
        let f = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!, b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(n))!
        b.frameLength = AVAudioFrameCount(n)
        let l = b.floatChannelData![0], r = b.floatChannelData![1], chords: [[Double]] = [[0, 7, 15, 19], [-4, 8, 12, 15], [3, 10, 15, 19], [-2, 5, 14, 17]]
        var noise: UInt32 = 1
        for i in 0..<n {
            let t = Double(i) / sr, p = t / beat, k = p - p.rounded(.down), part = t / seconds, c = chords[Int(p / 4) % 4]
            func hz(_ s: Double) -> Double { 440 * pow(2, (root + s - 69) / 12) }
            let kick = part > 0.12 ? sin(2 * .pi * (48 * k * beat + 9 * (1 - exp(-k * beat * 30)))) * exp(-k * beat * 9) : 0
            noise = noise &* 1_664_525 &+ 1_013_904_223; let h = (p * 2).truncatingRemainder(dividingBy: 1), hat = part > 0.25 ? (Double(noise >> 8) / 8_388_608 - 1) * exp(-h * 14) * 0.12 : 0
            let bass = part > 0.12 ? tanh(1.6 * sin(2 * .pi * hz(c[0]) * t)) * 0.3 * (1 - exp(-k * beat * 12)) : 0
            var a = 0.0, d = 0.0
            for (j, s) in c.dropFirst().enumerated() { a += sin(2 * .pi * hz(s + 12) * t + 0.4 * sin(t * 5 + Double(j))) * 0.085; d += sin(2 * .pi * hz(s + 12) * 1.003 * t + Double(j)) * 0.085 }
            let swell = 0.45 + 0.55 * pow(sin(.pi * min(1, part * 1.1)), 2), fade = min(1, (seconds - t) / 1.5)
            l[i] = Float((kick * 0.55 + hat + bass + a * swell) * fade); r[i] = Float((kick * 0.55 - hat * 0.5 + bass + d * swell) * fade)
        }
        try AVAudioFile(forWriting: u, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sr, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]).write(from: b)
    }
    #else
    @MainActor static func model() throws -> AppModel? { nil }
    @MainActor static func prepare(_ m: AppModel) async {}
    #endif
}
