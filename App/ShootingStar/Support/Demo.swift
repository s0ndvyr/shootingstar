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
        if let a = argument("-accent").flatMap(Accent.init(rawValue:)) { m.settings.accent = a }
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
        if let n = argument("-many").flatMap(Int.init), m.library.snapshot.songs.count < n { try? await crowd(m, n) }
        if argument("-playing") != nil { m.player.play(m.library.snapshot.songs.filter { $0.album == "Soft Machines" }); m.player.seek(9) }
        switch argument("-screen") {
        case "player": m.playerShown = true
        case "library": m.section = .library
        case "studio": m.section = .studio; m.player.sound.edit { $0.equalizer.mode = .simple; $0.equalizer.bass = 0.45; $0.equalizer.treble = 0.25; $0.equalizer.mid = -0.15 }
        case "equalizer": m.section = .studio; m.studioTab = .sound; m.player.sound.edit { $0.equalizer.sections[0].gainDB = 9; $0.equalizer.sections[1].gainDB = -4; $0.equalizer.sections[2].gainDB = 5 }
        case "worlds": m.section = .worlds; m.stacks[.worlds] = [.worlds]
        case "themes": m.section = .worlds
        case "record": m.section = .record
        case "settings": m.section = .home; m.stacks[.home] = [.settings]
        case "storage": m.section = .home; m.stacks[.home] = [.storage]
        case "stats": m.section = .home; m.stacks[.home] = [.stats]
        case "album": m.section = .library; if let a = m.library.shelves.albums.first { m.stacks[.library] = [.album(a.id)] }
        case "queue": m.playerShown = true; m.sheet = .queue
        case "details": m.section = .library; if let t = m.library.snapshot.songs.first { m.sheet = .edit([t.id]) }
        case "visual": m.playerShown = true; m.settings.showVisualizer = true; m.settings.visualizer = argument("-visual").flatMap(VisualizerKind.init(rawValue:))
        case "songs": m.section = .library; m.stacks[.library] = [.songs]
        case let t?: if let tab = StudioTab(rawValue: t) { m.section = .studio; m.studioTab = tab }
        case nil: break
        }
        if argument("-measure") != nil {
            try? await Task.sleep(for: .seconds(3))
            // Without this the music ends halfway on a slow build, whose player then looks cheap because it stands still.
            m.player.repeatMode = .all
            StartupLog.note("measure: begins")
            let u = URL.documentsDirectory.appending(path: "Smoothness.json")
            let save = { (r: Smoothness.Report) -> Void in _ = try? JSONEncoder().encode(r).write(to: u, options: .atomic) }
            save(await Smoothness.run(m) { save($0) })
            try? Data("1".utf8).write(to: URL.documentsDirectory.appending(path: "Smoothness.done"))
        }
    }

    /// Fills the library with entries that have covers but no audio, to see how long lists behave.
    @MainActor private static func crowd(_ m: AppModel, _ n: Int) async throws {
        let art = m.artwork, store = m.library.store
        try await Task.detached {
            let covers = try (0..<40).map { i in
                try art.save(UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 1000), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).jpegData(withCompressionQuality: 0.9) { c in
                    UIColor(hue: Double(i) / 40, saturation: 0.6, brightness: 0.8, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 1000, height: 1000))
                    UIColor.white.withAlphaComponent(0.5).setFill(); for k in 0..<9 { c.cgContext.fillEllipse(in: CGRect(x: k * 97 + i * 5, y: k * 83, width: 260, height: 260)) }
                })
            }
            try await store.save((0..<n).map { i in
                var t = Track(title: "Track \(i) of a long list", artist: "Artist \(i % 37)", album: "Album \(i % 61)", duration: 180 + Double(i % 90))
                t.artwork = i % 5 == 0 ? nil : covers[i % 40]; t.format = "MP3"; t.fileName = "\(t.id.uuidString).mp3"; t.contentHash = t.id.uuidString; t.fileSize = 5_000_000; t.isFavorite = i % 9 == 0; t.bpm = 90 + Double(i % 60)
                return t
            })
        }.value
        await m.library.refresh()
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
