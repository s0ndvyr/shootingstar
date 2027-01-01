import AVFoundation
import CoreML
import Observation
import StarDSP
import UIKit

/// The bundled separation network.
final class CoreMLStemEstimator: StemEstimator {
    let frames = 512, bins = 1024
    private let model: MLModel, input: MLMultiArray

    /// Work continues in the background, where the GPU is off limits.
    init(units: MLComputeUnits = .cpuAndNeuralEngine) throws {
        guard let u = Bundle.main.url(forResource: "StemSeparator", withExtension: "mlmodelc") else { throw Problem("The separation model is missing from the app.") }
        let c = MLModelConfiguration()
        c.computeUnits = units
        model = try MLModel(contentsOf: u, configuration: c)
        input = try MLMultiArray(shape: [1, 2, NSNumber(value: frames), NSNumber(value: bins)], dataType: .float32)
    }

    func estimate(_ magnitude: [Float]) throws -> [[Float]] {
        precondition(magnitude.count == 2 * frames * bins)
        input.withUnsafeMutableBytes { raw, strides in
            let p = raw.bindMemory(to: Float.self).baseAddress!
            for c in 0..<2 { for t in 0..<frames {
                let o = (c * frames + t) * bins, d = c * strides[1] + t * strides[2]
                for f in 0..<bins { p[d + f * strides[3]] = magnitude[o + f] }
            } }
        }
        let out = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["magnitude": input]))
        return try Stem.allCases.map { s in
            guard let a = out.featureValue(for: s.rawValue)?.multiArrayValue else { throw Problem("The separation model returned no \(s.rawValue).") }
            return flatten(a)
        }
    }

    private func flatten(_ a: MLMultiArray) -> [Float] {
        var r = [Float](repeating: 0, count: 2 * frames * bins)
        let st = a.strides.map(\.intValue)
        func copy<T>(_ type: T.Type, _ f: (T) -> Float) {
            a.withUnsafeBytes { raw in
                let p = raw.baseAddress!.assumingMemoryBound(to: T.self)
                for c in 0..<2 { for t in 0..<frames {
                    let o = (c * frames + t) * bins, s = c * st[1] + t * st[2]
                    for k in 0..<bins { r[o + k] = f(p[s + k * st[3]]) }
                } }
            }
        }
        switch a.dataType {
        case .float32: copy(Float.self) { $0 }
        #if arch(arm64)
        case .float16: copy(Float16.self) { Float($0) }
        #endif
        case .double: copy(Double.self) { Float($0) }
        default: for i in 0..<r.count { r[i] = a[i].floatValue }
        }
        return r
    }
}

/// Separates songs into vocals, drums, bass and everything else, entirely on the device.
@MainActor @Observable
final class StemService {
    enum State: Equatable { case none, working(Double), ready, failed(String) }
    private(set) var states: [String: State] = [:]
    @ObservationIgnored private var jobs: [String: Task<Void, Never>] = [:]
    private let paths: Paths
    init(paths: Paths) { self.paths = paths }

    private func folder(_ hash: String) -> URL { paths.stems.appending(path: hash, directoryHint: .isDirectory) }
    func urls(_ hash: String) -> [URL]? {
        let u = Stem.allCases.map { folder(hash).appending(path: $0.rawValue + ".caf") }
        return u.allSatisfy { FileManager.default.fileExists(atPath: $0.path) } ? u : nil
    }

    func state(_ hash: String) -> State { states[hash] ?? (urls(hash) != nil ? .ready : .none) }

    func separate(_ url: URL, hash: String) {
        guard jobs[hash] == nil, urls(hash) == nil else { return }
        states[hash] = .working(0)
        let dest = folder(hash), work = paths.work.appending(path: "stems-\(UUID().uuidString)", directoryHint: .isDirectory)
        var bg = UIBackgroundTaskIdentifier.invalid
        bg = UIApplication.shared.beginBackgroundTask(withName: "Stem separation") { UIApplication.shared.endBackgroundTask(bg); bg = .invalid }
        jobs[hash] = Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try Self.run(url, into: work) { p in Task { @MainActor [weak self] in if case .working = self?.states[hash] { self?.states[hash] = .working(p) } } }
                }.cancellable()
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.moveItem(at: work, to: dest)
                states[hash] = .ready
            } catch {
                try? FileManager.default.removeItem(at: work)
                states[hash] = error is CancellationError ? State.none : .failed(error.localizedDescription)
            }
            jobs[hash] = nil
            if bg != .invalid { UIApplication.shared.endBackgroundTask(bg); bg = .invalid }
        }
    }

    func cancel(_ hash: String) { jobs[hash]?.cancel() }
    func remove(_ hash: String) { cancel(hash); try? FileManager.default.removeItem(at: folder(hash)); states[hash] = State.none }
    func removeAll() {
        jobs.values.forEach { $0.cancel() }; states = [:]
        try? FileManager.default.removeItem(at: paths.stems); try? paths.prepare()
    }

    nonisolated static func run(_ url: URL, into folder: URL, estimator: StemEstimator? = nil, progress: @escaping @Sendable (Double) -> Void) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let reader = try AudioReader(url, sampleRate: StemPipeline.sampleRate, channels: 2)
        // A rolling window: the pipeline asks for overlapping stretches in increasing order.
        var l: [Float] = [], r: [Float] = [], base = 0
        func fill(_ end: Int) throws {
            while base + l.count < end, let b = try reader.next() {
                let n = Int(b.frameLength), c = b.floatChannelData!
                l.append(contentsOf: UnsafeBufferPointer(start: c[0], count: n)); r.append(contentsOf: UnsafeBufferPointer(start: c[1], count: n))
            }
        }
        let format = AVAudioFormat(standardFormatWithSampleRate: StemPipeline.sampleRate, channels: 2)!
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatAppleLossless, AVSampleRateKey: StemPipeline.sampleRate, AVNumberOfChannelsKey: 2, AVEncoderBitDepthHintKey: 24]
        var files: [AVAudioFile]? = try Stem.allCases.map { try AVAudioFile(forWriting: folder.appending(path: $0.rawValue + ".caf"), settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false) }
        try StemPipeline(estimator: estimator ?? CoreMLStemEstimator()).run(totalFrames: reader.frames, read: { offset, count, a, b in
            try fill(offset + count)
            let drop = min(offset - base, l.count)
            if drop > 1 << 20 { l.removeFirst(drop); r.removeFirst(drop); base += drop }
            let from = offset - base, n = max(0, min(count, l.count - from))
            for i in 0..<n { a[i] = l[from + i]; b[i] = r[from + i] }
            return n
        }, write: { stems in
            for (s, channels) in stems.enumerated() {
                let n = channels[0].count
                guard n > 0, let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n)) else { continue }
                b.frameLength = AVAudioFrameCount(n)
                for c in 0..<2 { channels[c].withUnsafeBufferPointer { b.floatChannelData![c].update(from: $0.baseAddress!, count: n) } }
                try files![s].write(from: b)
            }
        }, progress: progress, isCancelled: { Task.isCancelled })
        files = nil
    }
}
