import StarThemes
import SwiftUI
import XCTest
@testable import ShootingStar

/// Names in the theme data that only the device can confirm.
@MainActor
final class LookTests: XCTestCase {
    /// Worlds change at once beneath a picture of the old one, and the picture goes away by itself, also when changes overlap.
    func testDissolveChangesAtOnceAndLeavesNothingBehind() async throws {
        let w = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first), before = w.subviews.count
        var done = 0
        for n in 1...3 { Dissolve.over(0.2) { done += 1 }; XCTAssertEqual(done, n); XCTAssertLessThanOrEqual(w.subviews.count, before + 1, "Pictures do not pile up") }
        XCTAssertFalse(Dissolve.cover?.isUserInteractionEnabled ?? true, "Touches reach the new world during the change")
        for _ in 0..<300 where w.subviews.count > before { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(w.subviews.count, before); XCTAssertNil(Dissolve.cover)
    }

    /// The scenery slows down only while pictures keep coming late, and recovers by itself.
    func testSceneryStepsBackOnlyWhenTheAppFallsBehind() {
        let p = Pace(); var t = 100.0, b = false
        func go(_ n: Int, _ gap: Double) { for _ in 0..<n { t += gap; b = p.behind(t, now: b) } }
        go(200, 1.0 / 30); XCTAssertFalse(b); go(1, 0.1); XCTAssertFalse(b, "One late picture is chance"); go(5, 1.0 / 30); XCTAssertFalse(b)
        go(3, 0.1); XCTAssertTrue(b)
        // From here on the pictures come as asked for: half as many while behind, all of them afterwards.
        for _ in 0..<10 { go(1, b ? 1.0 / 15 : 1.0 / 30) }; XCTAssertTrue(b); for _ in 0..<30 { go(1, b ? 1.0 / 15 : 1.0 / 30) }; XCTAssertFalse(b, "Back to normal after a second")
        go(1, 60); XCTAssertFalse(b, "Coming back from the background is not being slow")
    }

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
        var seen = Set<String>(), worst = (0.0, 0, "")
        for w in World.all {
            var all: [(Figure, Shadow?, Bool, Double, CGSize)] = []
            func clear(_ m: StarThemes.Material) -> Bool { m.fill.average.a < 0.98 }
            all.append((w.panel.figure, w.panel.material.shadow, clear(w.panel.material), 0.5, CGSize(width: 340, height: 210)))
            for c in [w.button, w.primary, w.tile] { all.append((c.figure, c.material.shadow, clear(c.material), 0.5, CGSize(width: 54, height: 54))) }
            all.append((w.frame.figure, w.frame.shadow, false, 0.35, CGSize(width: 138, height: 138)))
            for (f, s, hollow, k, size) in all {
                guard let s, seen.insert("\(f)\(s)\(hollow)\(size)").inserted else { continue }
                let v = Shade(figure: f, color: s.color, sigma: s.radius * k, x: s.x * (k < 0.5 ? 0.5 : 1), y: s.y * (k < 0.5 ? 0.5 : 1), hollow: hollow)
                let a = try pixels(Live(v: v), size), b = try pixels(v.environment(\.displayScale, 2), size); XCTAssertEqual(a.count, b.count)
                var total = 0, most = 0; for k in a.indices { let d = abs(Int(a[k]) - Int(b[k])); total += d; most = max(most, d) }
                let mean = Double(total) / ((size.width + 2 * v.reach) * (size.height + 2 * v.reach) * 16)
                if mean > worst.0 { worst = (mean, most, "\(w.name) \(f) \(s)") }
                XCTAssertLessThan(mean, 2, "\(w.name) \(f) \(s), largest \(most)")
            }
        }
        XCTAssertGreaterThan(seen.count, 30)
        print("stem shadows: \(seen.count) compared, worst average difference \(worst.0) of 255, largest \(worst.1), in \(worst.2)")
    }

    /// Covers of songs without artwork are painted once and shown as pictures. They must be the same pictures, in every world.
    func testPaintedCoversMatchTheirDrawing() throws {
        var worst = (0.0, ""), spent = 0.0, n = 0
        for w in World.all { for (seed, side, big) in [("Night Bus", 138.0, true), ("Paper Moons", 46.0, false), ("Hours", 138.0, true), ("Ferris", 300.0, true)] {
            let s = CGSize(width: side, height: side)
            // Some patterns reach past the edge. The app always cuts covers to their frame, so both are cut here.
            let a = try pixels(CoverDrawing(seed: seed, glyph: .song, big: big).frame(width: side, height: side).clipped().environment(\.world, w), s); Pictures.clear()
            let t = CACurrentMediaTime()
            XCTAssertNotNil(Pictures.picture("x", 3, opaque: true) { CoverDrawing(seed: seed, glyph: .song, big: big).frame(width: side, height: side).environment(\.world, w) })
            if side < 50 { spent += CACurrentMediaTime() - t; n += 1 }
            let b = try pixels(GeneratedCover(seed: seed, glyph: .song, big: big).clipped().environment(\.world, w).environment(\.displayScale, 2), s); XCTAssertEqual(a.count, b.count)
            var d = 0; for k in a.indices { d += abs(Int(a[k]) - Int(b[k])) }
            let mean = Double(d) / (side * side * 16)
            if mean > worst.0 { worst = (mean, "\(w.name) \(seed)") }
            XCTAssertLessThan(mean, 2, "\(w.name) \(seed)")
        } }
        print("stem covers: worst average difference \(worst.0) of 255 in \(worst.1); a small one takes \(spent / Double(n) * 1000) ms")
    }

    private func pixels<V: View>(_ v: V, _ s: CGSize) throws -> [UInt8] {
        let r = ImageRenderer(content: ZStack { Color(white: 0.6); v.frame(width: s.width, height: s.height) }.frame(width: s.width + 160, height: s.height + 160)); r.scale = 2
        let i = try XCTUnwrap(r.cgImage), w = i.width, h = i.height; var b = [UInt8](repeating: 0, count: w * h * 4)
        let c = try XCTUnwrap(CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return b
    }

    /// Texture and gloss are filled into their shape instead of being masked by it. The result must be the same picture.
    func testSurfacesLookAsTheyDidWithMasks() throws {
        struct Masked: View {
            let figure: Figure, m: StarThemes.Material
            var body: some View {
                let shape = FigureShape(figure)
                ZStack {
                    shape.fill(m.fill.style)
                    if let t = TextureTile.image(m.texture) { Rectangle().fill(ImagePaint(image: t, scale: 0.5)).clipShape(shape) }
                    switch m.gloss {
                    case .top(let a):
                        GeometryReader { g in
                            let s = g.size
                            Ellipse().fill(LinearGradient(colors: [.white.opacity(a), .white.opacity(a * 0.12)], startPoint: .top, endPoint: .bottom))
                                .frame(width: s.width * 1.04, height: min(s.height * 0.56, 90)).offset(x: -s.width * 0.02, y: -min(s.height * 0.09, 14))
                        }.clipShape(FigureShape(figure, inset: max(1, m.edgeWidth)))
                    case .half(let a): GeometryReader { g in Rectangle().fill(.white.opacity(a)).frame(height: g.size.height / 2) }.clipShape(FigureShape(figure, inset: m.edgeWidth))
                    case .diagonal(let a): shape.fill(LinearGradient(stops: [.init(color: .white.opacity(a), location: 0), .init(color: .white.opacity(a * 0.25), location: 0.38), .init(color: .clear, location: 0.385), .init(color: .clear, location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    case .edge(let a): FigureShape(figure, inset: m.edgeWidth + 0.5).strokeBorder(LinearGradient(colors: [.white.opacity(a), .clear], startPoint: .top, endPoint: .center), lineWidth: 1.5)
                    case .none: EmptyView()
                    }
                    if let e = m.edge { shape.strokeBorder(e.style, lineWidth: m.edgeWidth) }
                }
            }
        }
        var most = 0.0
        for w in World.all {
            var all: [(Figure, StarThemes.Material, CGSize)] = []
            all.append((w.panel.figure, w.panel.material, CGSize(width: 340, height: 210)))
            all.append((w.button.figure, w.button.material, CGSize(width: 54, height: 54)))
            all.append((w.primary.figure, w.primary.material, CGSize(width: 64, height: 64)))
            all.append((w.tile.figure, w.tile.material, CGSize(width: 38, height: 38)))
            for (f, m, s) in all {
                var m = m; m.shadow = nil; m.blur = false
                let a = try pixels(Masked(figure: f, m: m), s), b = try pixels(SurfaceView(f, m).environment(\.world, w), s); XCTAssertEqual(a.count, b.count)
                var d = 0; for k in a.indices { d += abs(Int(a[k]) - Int(b[k])) }
                // Per colour value within the surface itself, so that small buttons count in full.
                let mean = Double(d) / (s.width * s.height * 16)
                most = max(most, mean); XCTAssertLessThan(mean, 2, "\(w.name) \(f)")
            }
        }
        print("stem surfaces: worst average difference \(most) of 255")
    }
}
