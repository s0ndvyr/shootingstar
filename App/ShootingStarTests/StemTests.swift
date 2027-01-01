import CoreML
import StarDSP
import XCTest
@testable import ShootingStar

final class StemTests: XCTestCase {
    /// The converted network must agree with the original one it was made from.
    func testModelMatchesItsReference() throws {
        let e = try CoreMLStemEstimator()
        var x = [Float](); x.reserveCapacity(2 * 512 * 1024)
        for c in 0..<2 { for t in 0..<512 { for f in 0..<1024 {
            let a = 30 * exp(-Double(f) / 150), b = 1 + sin(0.05 * Double(t) * Double(c + 1)), g = 0.5 + 0.5 * sin(0.3 * Double(f) + 0.02 * Double(t))
            x.append(Float(a * b * g))
        } } }
        let out = try e.estimate(x), ref = try Data(contentsOf: fixture("stem_reference.f32")), n = ref.count / 4 / 4
        let want = ref.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        for (s, stem) in Stem.allCases.enumerated() {
            let a = Array(want[s * n..<(s + 1) * n]), b = (0..<n).map { out[s][$0 * 257] }
            let r = residual(a[...], b[...])
            print("stem model \(stem): \(r) dB")
            XCTAssertLessThan(r, -18, stem.rawValue)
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
