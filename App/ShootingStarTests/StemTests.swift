import CoreML
import StarDSP
import XCTest
@testable import ShootingStar

final class StemTests: XCTestCase {
    /// The converted network must agree with the original one it was made from.
    func testModelMatchesItsReference() throws {
        var x = [Float](); x.reserveCapacity(2 * 512 * 1024)
        // The same voice-, drum- and bass-like spectrum as Tools/stems/reference.py.
        for _ in 0..<2 { for t in 0..<512 {
            let T = Double(t), f0 = 220 * (1 + 0.012 * sin(2 * .pi * 5.5 * T * 1024 / 44_100)) * (1 + 0.12 * sin(0.021 * T))
            let syllable = max(0, sin(0.12 * T)).squareRoot(), hit = 20 * exp(-Double(t % 22) / 3), note = 65 + 18 * Double((t / 43) % 3)
            for f in 0..<1024 {
                let hz = Double(f) * 44_100 / 4096, k = (hz / f0).rounded(.toNearestOrEven)
                func bump(_ c: Double, _ w: Double) -> Double { let u = (hz - c) / w; return exp(-u * u) }
                let d = (hz / f0 - k) * f0 / 12, comb = k > 0 ? exp(-d * d) : 0
                let voice = 60 * comb * (bump(600, 350) + 0.7 * bump(1500, 450) + 0.35 * bump(2800, 600)) * syllable
                x.append(Float(voice + hit * (3 * exp(-hz / 120) + 0.25) + 120 * bump(note, 14)))
            }
        } }
        let ref = try Data(contentsOf: fixture("stem_reference.f32")), n = ref.count / 4 / 4
        let want = ref.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        for (units, name) in [(MLComputeUnits.cpuAndNeuralEngine, "default"), (.cpuOnly, "CPU")] {
            let out = try CoreMLStemEstimator(units: units).estimate(x)
            for (s, stem) in Stem.allCases.enumerated() {
                let r = residual(want[(s * n)..<((s + 1) * n)], (0..<n).map { out[s][$0 * 257] }[...])
                print("stem model \(name) \(stem): \(r) dB")
                // Three of the four networks are stored with 8-bit weights, which costs a little accuracy.
                XCTAssertLessThan(r, -15, "\(name) \(stem.rawValue)")
            }
        }
    }

    func testStemsAddUpToTheSong() async throws {
        let box = try Sandbox(), n = 44_100 * 14
        let x = (0..<n).map { i -> Float in let t = Double(i) / 44_100; return Float(0.2 * sin(2 * .pi * 55 * t) + 0.1 * sin(2 * .pi * 440 * t) + (i % 22_050 < 900 ? 0.3 * sin(Double(i * i % 977)) : 0)) }
        let src = try box.write([x, x]), dir = box.paths.stems.appending(path: "x")
        let start = Date()
        try await Task.detached { try StemService.run(src, into: dir) { _ in } }.value
        print("stems: \(Date().timeIntervalSince(start)) s for 14 s of audio")
        var sum = [Float](repeating: 0, count: n)
        for s in Stem.allCases { let y = try read(dir.appending(path: s.rawValue + ".caf"))[0]; XCTAssertEqual(y.count, n); for i in 0..<min(n, y.count) { sum[i] += y[i] } }
        XCTAssertLessThan(residual(x[...], sum[...]), -60)
    }
}
