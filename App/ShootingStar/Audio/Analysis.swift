import AVFoundation
import StarDSP

/// Turns audio into the waveforms, tempo and key the interface shows. Results are cached on disk.
actor Analysis {
    struct Result: Sendable { var waveform: Waveform; var bpm: Double?; var key: String? }
    private let paths: Paths
    private var memory: [String: Waveform] = [:], order: [String] = []
    private var running: [String: Task<Result, Error>] = [:]

    init(paths: Paths) { self.paths = paths }

    private func cacheURL(_ name: String) -> URL { paths.waveforms.appending(path: name + ".wave") }

    /// Shown instantly when already known.
    func cached(_ fileName: String) -> Waveform? {
        if let w = memory[fileName] { return w }
        guard let d = try? Data(contentsOf: cacheURL(fileName)), let w = Waveform(data: d) else { return nil }
        remember(fileName, w); return w
    }

    private func remember(_ k: String, _ w: Waveform) {
        if memory.updateValue(w, forKey: k) == nil { order.append(k) }
        while order.count > 24 { memory[order.removeFirst()] = nil }
    }

    func waveform(for url: URL) async throws -> Waveform {
        if let w = cached(url.lastPathComponent) { return w }
        return try await analyse(url, music: false).waveform
    }

    /// Reads the file once for everything.
    func analyse(_ url: URL, music: Bool) async throws -> Result {
        let key = url.lastPathComponent + (music ? "+" : "")
        if let t = running[key] { return try await t.value }
        let t = Task.detached(priority: music ? .utility : .userInitiated) { try Self.scan(url, music: music) }
        running[key] = t
        defer { running[key] = nil }
        let r = try await t.value
        remember(url.lastPathComponent, r.waveform)
        try? r.waveform.encoded().write(to: cacheURL(url.lastPathComponent), options: .atomic)
        return r
    }

    func forget(_ fileName: String) { memory[fileName] = nil; order.removeAll { $0 == fileName }; try? FileManager.default.removeItem(at: cacheURL(fileName)) }
    func clear() { memory = [:]; order = []; try? FileManager.default.removeItem(at: paths.waveforms); try? FileManager.default.createDirectory(at: paths.waveforms, withIntermediateDirectories: true) }

    private static func scan(_ url: URL, music: Bool) throws -> Result {
        let reader = try AudioReader(url)
        var wave = WaveformBuilder(sampleRate: reader.format.sampleRate)
        let analyser = music ? MusicAnalyzer(sampleRate: reader.format.sampleRate) : nil
        while let b = try reader.next() {
            try Task.checkCancellation()
            let ch = (0..<Int(b.format.channelCount)).map { UnsafePointer(b.floatChannelData![$0]) }
            wave.append(ch, frames: Int(b.frameLength))
            if let analyser, !analyser.isFull { analyser.append(ch, frames: Int(b.frameLength)) }
        }
        return Result(waveform: wave.finish(), bpm: analyser?.tempo(), key: analyser?.key())
    }
}
