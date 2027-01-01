import AVFoundation
import StarDSP
import UniformTypeIdentifiers

/// Formats iOS can really encode. MP3 is missing because there is no MP3 encoder on the system.
enum ExportFormat: String, CaseIterable, Codable, Identifiable, Sendable {
    case wav, aiff, flac, alac, aac, caf
    var id: String { rawValue }
    var name: String { switch self { case .wav: "WAV"; case .aiff: "AIFF"; case .flac: "FLAC"; case .alac: "Apple Lossless"; case .aac: "AAC"; case .caf: "CAF" } }
    var fileExtension: String { switch self { case .wav: "wav"; case .aiff: "aiff"; case .flac: "flac"; case .alac, .aac: "m4a"; case .caf: "caf" } }
    var summary: String {
        switch self {
        case .wav: "Uncompressed, opens everywhere"
        case .aiff: "Uncompressed, common on the Mac"
        case .flac: "Lossless, about half the size"
        case .alac: "Lossless, native to Apple devices"
        case .aac: "Small files for sharing"
        case .caf: "Uncompressed, for Apple audio tools"
        }
    }
    var depths: [Int] { switch self { case .wav, .caf: [16, 24, 32]; case .aiff, .flac, .alac: [16, 24]; case .aac: [] } }
    var rates: [Double] { self == .aac ? [44_100, 48_000] : [44_100, 48_000, 88_200, 96_000] }
    var bitRates: [Int] { self == .aac ? [128, 192, 256, 320] : [] }
}

struct ExportSettings: Codable, Equatable, Sendable {
    var format = ExportFormat.wav
    var sampleRate = 44_100.0
    var bitDepth = 24
    var kbps = 256

    /// The nearest combination the format supports.
    var resolved: ExportSettings {
        var s = self
        if !format.rates.contains(s.sampleRate) { s.sampleRate = format.rates.last { $0 <= sampleRate } ?? format.rates[0] }
        if !format.depths.isEmpty, !format.depths.contains(s.bitDepth) { s.bitDepth = format.depths.last! }
        return s
    }

    var fileSettings: [String: Any] {
        var d: [String: Any] = [AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2]
        switch format {
        case .wav, .aiff, .caf:
            d[AVFormatIDKey] = kAudioFormatLinearPCM
            d[AVLinearPCMBitDepthKey] = bitDepth; d[AVLinearPCMIsFloatKey] = bitDepth == 32
            d[AVLinearPCMIsBigEndianKey] = format == .aiff; d[AVLinearPCMIsNonInterleaved] = false
        case .flac: d[AVFormatIDKey] = kAudioFormatFLAC; d[AVEncoderBitDepthHintKey] = bitDepth
        case .alac: d[AVFormatIDKey] = kAudioFormatAppleLossless; d[AVEncoderBitDepthHintKey] = bitDepth
        case .aac: d[AVFormatIDKey] = kAudioFormatMPEG4AAC; d[AVEncoderBitRateKey] = kbps * 1000; d[AVEncoderAudioQualityKey] = AVAudioQuality.max.rawValue
        }
        return d
    }

    func estimatedBytes(_ seconds: Double) -> Int64 {
        switch format {
        case .aac: Int64(seconds * Double(kbps) * 125)
        case .flac, .alac: Int64(seconds * sampleRate * 2 * Double(bitDepth) / 8 * 0.62)
        default: Int64(seconds * sampleRate * 2 * Double(bitDepth) / 8)
        }
    }
}

/// A complete description of a bounce. Nothing in it touches the original file.
struct RenderRequest: Sendable {
    var sources: [URL]
    var gains: [Float] = [1]
    /// Parts of the source to keep, in order, in seconds. Empty keeps everything.
    var keep: [ClosedRange<Double>] = []
    var fadeIn = 0.0, fadeOut = 0.0
    /// nil leaves the sound untouched: no effects and no limiter.
    var sound: SoundProfile?
    var gainDB = 0.0, bpm: Double?
    var speed = 1.0, cents = 0.0
    /// Extra time at the end for echoes to fade.
    var tail = 0.0
    var output = ExportSettings()
}

/// Renders faster than real time through the same units playback uses.
enum Renderer {
    static func render(_ r: RenderRequest, to url: URL, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        try await Task.detached(priority: .userInitiated) {
            do { try run(r, to: url, progress: progress) } catch {
                try? FileManager.default.removeItem(at: url)
                throw error
            }
        }.cancellable()
    }

    private static func run(_ r: RenderRequest, to url: URL, progress: (Double) -> Void) throws {
        let out = r.output.resolved
        let files = try r.sources.map { try PlaybackEngine.open($0) }
        guard let first = files.first else { throw Problem("There is nothing to export.") }
        let total = Double(first.length) / first.processingFormat.sampleRate
        let keep = (r.keep.isEmpty ? [0...total] : r.keep).map { max(0, $0.lowerBound)...min(max($0.upperBound, $0.lowerBound), total) }.filter { $0.upperBound - $0.lowerBound > 0.001 }
        let seconds = keep.reduce(0) { $0 + $1.upperBound - $1.lowerBound } / r.speed
        guard seconds > 0 else { throw Problem("The selection is empty.") }
        let wanted = out.estimatedBytes(seconds + r.tail)
        guard Paths.freeSpace == 0 || Paths.freeSpace > wanted + 20_000_000 else { throw Problem("There isn’t enough free space. This export needs about \(Format.bytes(wanted)).") }

        let format = AVAudioFormat(standardFormatWithSampleRate: out.sampleRate, channels: 2)!
        let engine = AVAudioEngine()
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        // See PlaybackEngine.Deck: mono sits 3 dB low in a mixer.
        let mono = files.contains { $0.processingFormat.channelCount == 1 }, gainDB = r.gainDB + (mono ? 10 * log10(2) : 0)
        let bus = AVAudioMixerNode(), stretch = AVAudioUnitTimePitch(), fx = EffectUnit.make()
        let players = files.map { _ in AVAudioPlayerNode() }
        ([bus, stretch, fx.node] + players).forEach(engine.attach)
        for (f, p) in zip(files, players) { engine.connect(p, to: bus, fromBus: 0, toBus: bus.nextAvailableInputBus, format: f.processingFormat) }
        var skip = 0
        let stretched = abs(r.speed - 1) > 0.0005 || abs(r.cents) > 0.5
        var last: AVAudioNode = bus
        if stretched { stretch.rate = Float(r.speed); stretch.pitch = Float(r.cents); engine.connect(last, to: stretch, format: format); last = stretch }
        if let sound = r.sound {
            fx.unit.chain.apply(sound, trackGainDB: gainDB, bpm: r.bpm)
            engine.connect(last, to: fx.node, format: format); last = fx.node
        }
        engine.connect(last, to: engine.mainMixerNode, format: format)
        // Mixer volumes stop at unity, so a plain gain is applied to the samples themselves.
        let plain = r.sound == nil ? Float(decibelsToGain(gainDB)) : 1
        engine.prepare(); try engine.start()
        if stretched { skip += Int(stretch.auAudioUnit.latency * out.sampleRate) }
        if r.sound != nil { skip += fx.unit.chain.latencyFrames }
        for (i, (f, p)) in zip(files, players).enumerated() {
            p.volume = (i < r.gains.count ? r.gains[i] : 1) * (mono && f.processingFormat.channelCount == 2 ? Float(0.5).squareRoot() : 1)
            let sr = f.processingFormat.sampleRate
            for k in keep {
                let a = AVAudioFramePosition((k.lowerBound * sr).rounded()), b = min(AVAudioFramePosition((k.upperBound * sr).rounded()), f.length)
                if b > a { p.scheduleSegment(f, startingFrame: a, frameCount: AVAudioFrameCount(b - a), at: nil) }
            }
            p.play()
        }

        let body = Int((seconds * out.sampleRate).rounded()), frames = body + Int(r.tail * out.sampleRate)
        let inN = Int(r.fadeIn * out.sampleRate), outN = Int(r.fadeOut * out.sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
        var written = 0, noise = SystemRandomNumberGenerator()
        var file: AVAudioFile? = try AVAudioFile(forWriting: url, settings: out.fileSettings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let lsb = out.format != .aac && out.bitDepth == 16 ? Float(1) / 32_768 : 0
        while written < frames {
            try Task.checkCancellation()
            let want = min(4096, frames - written + skip)
            switch try engine.renderOffline(AVAudioFrameCount(want), to: buffer) {
            case .success: break
            case .insufficientDataFromInputNode, .cannotDoInCurrentContext: continue
            case .error: throw Problem("The audio system could not render this export.")
            @unknown default: throw Problem("The audio system could not render this export.")
            }
            var n = Int(buffer.frameLength)
            guard n > 0 else { break }
            let ch = buffer.floatChannelData!
            if skip > 0 {
                let d = min(skip, n); skip -= d; n -= d
                for c in 0..<2 { memmove(ch[c], ch[c] + d, n * 4) }
                if n == 0 { continue }
            }
            n = min(n, frames - written)
            for i in 0..<n {
                let t = written + i
                var g = plain
                if t < inN { let x = Float(t) / Float(inN); g *= x * x * (3 - 2 * x) }
                if outN > 0, t >= body - outN { let x = max(0, Float(body - t) / Float(outN)); g *= x * x * (3 - 2 * x) }
                for c in 0..<2 {
                    if g != 1 { ch[c][i] *= g }
                    // Triangular dither keeps quiet 16-bit passages free of distortion.
                    if lsb > 0 { ch[c][i] += (Float.random(in: 0..<1, using: &noise) - Float.random(in: 0..<1, using: &noise)) * lsb }
                }
            }
            buffer.frameLength = AVAudioFrameCount(n)
            do { try file!.write(from: buffer) } catch { throw Problem(Paths.freeSpace < 5_000_000 ? "The device ran out of space while exporting." : "The export could not be written.") }
            written += n
            progress(Double(written) / Double(frames))
        }
        engine.stop()
        file = nil
    }

    /// Adds title, artist and artwork to an MPEG-4 file without re-encoding it.
    static func tag(_ url: URL, title: String, artist: String, album: String, artwork: Data?) async {
        guard url.pathExtension == "m4a", let s = AVAssetExportSession(asset: AVURLAsset(url: url), presetName: AVAssetExportPresetPassthrough) else { return }
        func item(_ id: AVMetadataIdentifier, _ v: (NSCopying & NSObjectProtocol)?) -> AVMetadataItem? {
            guard let v else { return nil }
            let m = AVMutableMetadataItem(); m.identifier = id; m.value = v; m.extendedLanguageTag = "und"; return m
        }
        s.metadata = [item(.commonIdentifierTitle, title as NSString), item(.commonIdentifierArtist, artist.isEmpty ? nil : artist as NSString),
                      item(.commonIdentifierAlbumName, album.isEmpty ? nil : album as NSString), item(.commonIdentifierArtwork, artwork as NSData?)].compactMap { $0 }
        let tmp = url.deletingPathExtension().appendingPathExtension("tagged.m4a")
        try? FileManager.default.removeItem(at: tmp)
        s.outputURL = tmp; s.outputFileType = .m4a
        await s.export()
        if s.status == .completed { _ = try? FileManager.default.replaceItemAt(url, withItemAt: tmp) } else { try? FileManager.default.removeItem(at: tmp) }
    }
}

extension Task where Failure == Error {
    /// Waits for a detached task and passes cancellation on to it.
    func cancellable() async throws -> Success {
        try await withTaskCancellationHandler { try await value } onCancel: { cancel() }
    }
}
