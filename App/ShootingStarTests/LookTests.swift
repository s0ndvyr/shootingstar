import StarThemes
import SwiftUI
import XCTest
@testable import ShootingStar

/// Names in the theme data that only the device can confirm.
@MainActor
final class LookTests: XCTestCase {
    func testEveryTypefaceExists() {
        Fonts.register()
        for w in World.all { for f in [w.type.display, w.type.body, w.type.numeral] { if let n = f.family { XCTAssertFalse(UIFont.fontNames(forFamilyName: n).isEmpty && UIFont(name: n, size: 12) == nil, "\(w.name): \(n)") } } }
    }
    func testEverySymbolExists() { for g in Glyph.allCases { XCTAssertNotNil(UIImage(systemName: g.symbol), "\(g): \(g.symbol)") } }

    /// Shadows are painted once instead of blurred live. They must look the same as the blur they stand in for, in every world.
    func testPaintedShadowsMatchALiveBlur() throws {
        struct Live: View {
            let v: Shade
            var body: some View {
                let f = FigureShape(v.figure)
                f.fill(v.color.color).blur(radius: v.sigma).offset(x: v.x, y: v.y)
                    .mask { Rectangle().padding(-80).overlay { if v.hollow { f.fill(.black).blendMode(.destinationOut) } }.compositingGroup() }
            }
        }
        func pixels<V: View>(_ v: V, _ s: CGSize) throws -> [UInt8] {
            let r = ImageRenderer(content: ZStack { Color(white: 0.6); v.frame(width: s.width, height: s.height) }.frame(width: s.width + 160, height: s.height + 160)); r.scale = 2
            let i = try XCTUnwrap(r.cgImage), w = i.width, h = i.height; var b = [UInt8](repeating: 0, count: w * h * 4)
            let c = try XCTUnwrap(CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return b
        }
        var seen = Set<String>(), worst = (0.0, 0, "")
        for w in World.all {
            var all: [(Figure, Shadow?, Bool, Double, CGSize)] = [(w.panel.figure, w.panel.material.shadow, w.panel.material.fill.average.a < 0.98, 0.5, CGSize(width: 340, height: 210))]
            for c in [w.button, w.primary, w.tile] { all.append((c.figure, c.material.shadow, c.material.fill.average.a < 0.98, 0.5, CGSize(width: 54, height: 54))) }
            all.append((w.frame.figure, w.frame.shadow, false, 0.35, CGSize(width: 138, height: 138)))
            for (f, s, hollow, k, size) in all {
                guard let s, seen.insert("\(f)\(s)\(hollow)\(size)").inserted else { continue }
                let v = Shade(figure: f, color: s.color, sigma: s.radius * k, x: s.x * (k < 0.5 ? 0.5 : 1), y: s.y * (k < 0.5 ? 0.5 : 1), hollow: hollow)
                let a = try pixels(Live(v: v), size), b = try pixels(v.environment(\.displayScale, 2), size); XCTAssertEqual(a.count, b.count)
                let d = zip(a, b).map { abs(Int($0) - Int($1)) }, mean = Double(d.reduce(0, +)) / Double(d.count)
                if mean > worst.0 { worst = (mean, d.max()!, "\(w.name) \(f) \(s)") }
                XCTAssertLessThan(mean, 1.5, "\(w.name) \(f) \(s), largest \(d.max()!)")
            }
        }
        XCTAssertGreaterThan(seen.count, 30)
        print("stem shadows: \(seen.count) compared, worst average difference \(worst.0) of 255, largest \(worst.1), in \(worst.2)")
    }
}
