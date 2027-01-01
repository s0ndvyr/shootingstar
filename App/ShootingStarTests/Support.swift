import AVFoundation
import StarDSP
import StarLibrary
import XCTest
@testable import ShootingStar

typealias Signal = [[Float]]

func noise(_ n: Int, seed: UInt64 = 7, level: Float = 0.3) -> [Float] {
    var s = seed
    return (0..<n).map { _ in s ^= s << 13; s ^= s >> 7; s ^= s << 17; return (Float(s >> 40) / Float(1 << 24) * 2 - 1) * level }
}
func sine(_ f: Double, _ n: Int, rate: Double, level: Double = 0.25) -> [Float] { (0..<n).map { Float(sin(2 * .pi * f * Double($0) / rate) * level) } }
func rms(_ x: ArraySlice<Float>) -> Double { (x.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(max(x.count, 1))).squareRoot() }
func dB(_ x: Double) -> Double { 20 * log10(max(x, 1e-12)) }

/// Level of one frequency by correlation.
func tone(_ x: ArraySlice<Float>, _ f: Double, rate: Double) -> Double {
    var a = 0.0, b = 0.0
    for (i, v) in x.enumerated() { let w = 2 * .pi * f * Double(i) / rate; a += Double(v) * cos(w); b += Double(v) * sin(w) }
    return 2 * (a * a + b * b).squareRoot() / Double(x.count)
}

/// Residual of b against a, in dB relative to a.
func residual(_ a: ArraySlice<Float>, _ b: ArraySlice<Float>) -> Double {
    let d = zip(a, b).map { $0 - $1 }
    return dB(rms(d[...]) / max(rms(a), 1e-12))
}

final class Sandbox {
    let paths: Paths
    init() throws {
        let r = FileManager.default.temporaryDirectory.appending(path: "tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        paths = Paths(root: r.appending(path: "root", directoryHint: .isDirectory), caches: r.appending(path: "caches", directoryHint: .isDirectory))
        try paths.prepare()
    }
    deinit { try? FileManager.default.removeItem(at: paths.root.deletingLastPathComponent()) }

    func write(_ s: Signal, rate: Double = 44_100, _ name: String = UUID().uuidString) throws -> URL {
        let u = paths.root.appending(path: name + ".wav")
        let f = AVAudioFormat(standardFormatWithSampleRate: rate, channels: AVAudioChannelCount(s.count))!
        let file = try AVAudioFile(forWriting: u, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: s.count, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true], commonFormat: .pcmFormatFloat32, interleaved: false)
        let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(s[0].count))!
        b.frameLength = b.frameCapacity
        for (c, x) in s.enumerated() { for i in x.indices { b.floatChannelData![c][i] = x[i] } }
        try file.write(from: b)
        return u
    }
}

func read(_ u: URL, rate: Double? = nil) throws -> Signal {
    let r = try AudioReader(u, sampleRate: rate, channels: 2)
    var s: Signal = [[], []]
    while let b = try r.next() { for c in 0..<2 { s[c] += UnsafeBufferPointer(start: b.floatChannelData![c], count: Int(b.frameLength)) } }
    return s
}

func fixture(_ name: String) throws -> URL {
    let n = name as NSString
    return try XCTUnwrap(Bundle(for: EngineTests.self).url(forResource: n.deletingPathExtension, withExtension: n.pathExtension), name)
}

extension PlaybackEngine {
    /// Pulls audio out of an offline engine, giving callbacks a chance to run between blocks.
    func render(_ frames: Int) async throws -> Signal {
        let b = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 1024)!
        var out: Signal = [[], []]
        while out[0].count < frames {
            let s = try engine.renderOffline(AVAudioFrameCount(min(1024, frames - out[0].count)), to: b)
            guard s == .success else { throw Problem("render status \(s.rawValue)") }
            for c in 0..<2 { out[c] += UnsafeBufferPointer(start: b.floatChannelData![c], count: Int(b.frameLength)) }
            await Task.yield()
        }
        return out
    }
}
