import XCTest
@testable import StarThemes

final class SceneTests: XCTestCase {
    private let sizes = [(393.0, 852.0), (320, 568), (440, 956)]

    private func points(_ ops: [Op]) -> [Point] {
        ops.flatMap { $0.path.flatMap { s -> [Point] in
            switch s {
            case .move(let a), .line(let a): [a]
            case .quad(let a, let b): [a, b]
            case .curve(let a, let b, let c): [a, b, c]
            case .close: []
            case .ellipse(let x, let y, let w, let h), .rect(let x, let y, let w, let h, _): [Point(x, y), Point(x + w, y + h)]
            }
        } }
    }

    func testEverySceneDrawsFiniteGeometryAtEverySize() {
        for id in WorldID.allCases { for (w, h) in sizes {
            let s = Scene.of(id), base = s.baseOps(w, h)
            XCTAssertGreaterThan(base.count, id.isStyle ? 0 : 9, "\(id)")
            XCTAssertTrue(points(base).allSatisfy { $0.x.isFinite && $0.y.isFinite }, "\(id)")
            for t in [0.0, 1.3, 47, 3_600, 86_400] { XCTAssertTrue(points(s.liveOps(w, h, time: t)).allSatisfy { $0.x.isFinite && $0.y.isFinite }, "\(id) at \(t)") }
        } }
    }

    func testScenesAreDeterministicAndAlive() {
        for id in WorldID.allCases {
            let s = Scene.of(id)
            XCTAssertEqual(s.baseOps(393, 852), s.baseOps(393, 852)); XCTAssertEqual(s.liveOps(393, 852, time: 5), s.liveOps(393, 852, time: 5))
            // The styles are still on purpose, and say so, so that no clock runs for them.
            XCTAssertEqual(s.still, id.isStyle); if s.still { XCTAssertTrue(s.liveOps(393, 852, time: 5).isEmpty); continue }
            XCTAssertNotEqual(s.liveOps(393, 852, time: 5), s.liveOps(393, 852, time: 6.5), "\(id) must move")
        }
    }

    /// The moving layer is redrawn every frame, so its size is a performance budget.
    func testLiveLayersStayWithinBudget() {
        for id in WorldID.allCases {
            let s = Scene.of(id); var most = 0
            for t in stride(from: 0.0, to: 40, by: 1.7) { most = max(most, s.liveOps(393, 852, time: t).count) }
            XCTAssertLessThanOrEqual(most, 170, "\(id): \(most) operations")
            XCTAssertTrue(s.liveOps(393, 852, time: 3).filter { $0.blur > 2 }.isEmpty, "\(id): blurs belong in the base layer")
        }
    }

    func testFiguresStayInsideTheirBounds() {
        let all: [Figure] = [.rect, .rounded(12), .capsule, .circle, .oval, .chamfer(9), .notched(3), .hexagon, .octagon, .diamond, .arch, .leaf, .blob(3), .heart, .star(5), .flower(6), .scallop(12), .shard, .slant(10), .cloud, .ticket, .wave, .plaque(8)]
        for f in all { for p in points([Op(path: f.path(w: 100, h: 60), paint: .solid(.white))]) { XCTAssertTrue((-9...109).contains(p.x) && (-9...69).contains(p.y), "\(f) \(p)") } }
    }

    /// `STAR_PREVIEW_DIR=/some/dir swift test --filter testWritePreviews` renders every scene as SVG.
    func testWritePreviews() throws {
        guard let dir = ProcessInfo.processInfo.environment["STAR_PREVIEW_DIR"] else { throw XCTSkip("previews are written on request") }
        for id in WorldID.allCases { let s = Scene.of(id); try SVG.document(s.baseOps(393, 852) + s.liveOps(393, 852, time: 12), width: 393, height: 852).write(toFile: "\(dir)/\(id.rawValue).svg", atomically: true, encoding: .utf8) }
    }
}

final class WorldTests: XCTestCase {
    func testTwentyFourWorldsInOrder() {
        XCTAssertEqual(World.all.map(\.id), WorldID.worlds); XCTAssertEqual(World.all.count, 24)
        XCTAssertEqual(Set(World.all.map(\.name)).count, 24); XCTAssertTrue(World.all.allSatisfy { $0.collection != .style })
        XCTAssertEqual(Set(WorldCollection.worlds), Set(World.all.map(\.collection)), "Every world can be found")
    }

    /// WCAG AA for body text and controls, with translucent surfaces composited over the scene.
    func testTextIsReadableEverywhere() {
        for w in World.all + World.styles + Accent.allCases.map({ World.named(.vivid, accent: $0) }) {
            let p = w.palette
            func stops(_ m: Material) -> [RGBA] { switch m.fill { case .solid(let c): [c]; case .linear(let s, _, _), .radial(let s, _, _): s.map(\.color) } }
            for s in stops(w.panel.material) {
                let bg = s.over(p.backdrop)
                XCTAssertGreaterThanOrEqual(p.panelInk.contrast(with: bg), 4.5, "\(w.name) panel text")
                XCTAssertGreaterThanOrEqual(p.panelSoft.contrast(with: bg), 4.5, "\(w.name) secondary text")
                XCTAssertGreaterThanOrEqual(p.accent.contrast(with: bg), 3, "\(w.name) accent on panel")
            }
            XCTAssertGreaterThanOrEqual(p.ink.contrast(with: w.veil.over(p.backdrop)), 4.5, "\(w.name) text on scene")
            XCTAssertGreaterThanOrEqual(p.accentInk.contrast(with: p.accent), 4.5, "\(w.name) accent label")
            for (n, c) in [("button", w.button), ("primary", w.primary), ("tile", w.tile), ("selected tab", w.nav.selected)] + (w.nav.item.map { [("tab", $0)] } ?? []) {
                XCTAssertGreaterThanOrEqual(c.ink.contrast(with: c.material.fill.average.over(p.backdrop)), 3, "\(w.name) \(n)")
            }
        }
    }

    /// A world is more than a palette: no two may share their structure.
    func testWorldsDifferInStructureNotJustColour() {
        for set in [World.all, World.styles] { for (i, a) in set.enumerated() { for b in set[(i + 1)...] {
            var d = 0
            if a.type.display.family != b.type.display.family { d += 1 }; if a.panel.figure != b.panel.figure { d += 1 }; if a.button.figure != b.button.figure { d += 1 }
            if a.frame.figure != b.frame.figure { d += 1 }; if a.nav.place != b.nav.place || a.nav.arrange != b.nav.arrange || a.nav.labels != b.nav.labels { d += 1 }
            if a.home != b.home { d += 1 }; if a.wave.kind != b.wave.kind { d += 1 }; if a.player != b.player { d += 1 }; if a.eq.handle != b.eq.handle { d += 1 }
            if a.icons.overrides != b.icons.overrides { d += 1 }; if a.motion.entrance != b.motion.entrance { d += 1 }; if a.slider.thumb != b.slider.thumb { d += 1 }
            XCTAssertGreaterThanOrEqual(d, 6, "\(a.name) and \(b.name) are too alike")
        } } }
    }

    func testThreeStyles() {
        XCTAssertEqual(World.styles.map(\.id), WorldID.styles); XCTAssertEqual(WorldID.styles.count, 3); XCTAssertEqual(WorldID.allCases.count, 27)
        XCTAssertEqual(Set(World.styles.map(\.home)).count, 3); XCTAssertEqual(Set(World.styles.map(\.row)).count, 3); XCTAssertEqual(Set(World.styles.map(\.wave.kind)).count, 3)
        XCTAssertTrue(World.all.allSatisfy { w in !World.styles.contains { $0.home == w.home } }, "Their pages are their own")
    }

    /// Views are skipped when nothing they hold has changed. If two accents counted as the same world, the old colour would stay on screen.
    func testAnotherAccentIsAnotherWorld() {
        let all = Accent.allCases.map { World.named(.vivid, accent: $0) }
        XCTAssertEqual(Set(all).count, Accent.allCases.count); XCTAssertEqual(Set(all.map(\.look)).count, Accent.allCases.count)
        for (a, w) in zip(Accent.allCases, all) {
            XCTAssertTrue(w === World.named(.vivid, accent: a), "Made once and shared"); XCTAssertEqual(w.palette.accent, a.color)
            for other in all where other !== w { XCTAssertNotEqual(w, other); XCTAssertNotEqual(w.scene.baseOps(393, 852), other.scene.baseOps(393, 852)) }
            // Everything that can be on, chosen or played carries it.
            func has(_ p: Paint) -> Bool { switch p { case .solid(let c): c == a.color; case .linear(let s, _, _), .radial(let s, _, _): s.contains { $0.color == a.color } } }
            for p in [w.nav.selected.material.fill, w.primary.material.fill, w.slider.fill, w.wave.played, w.eq.line] { XCTAssertTrue(has(p), a.rawValue) }
            XCTAssertEqual(w.tile.ink, a.color)
        }
        XCTAssertTrue(World.named(.studio, accent: .blue) === World.named(.studio))
    }

    /// Every view holds the current world. When it held 3.3 KB instead of a reference, the first screen ran out of stack on iPhones.
    func testViewsCarryAReferenceToTheWorld() {
        XCTAssertEqual(MemoryLayout<World>.size, MemoryLayout<Int>.size)
        let w = World.named(.retroTech), l = w.lettered(ink: RGBA(0xd8fff0), accent: RGBA(0xb8ff5e))
        XCTAssertNotEqual(l, w, "Other lettering has to be drawn"); XCTAssertEqual(l.id, w.id); XCTAssertEqual(l.covers, w.palette, "Songs keep their pictures"); XCTAssertEqual(l.palette.ink, RGBA(0xd8fff0)); XCTAssertEqual(l.palette.accent, RGBA(0xb8ff5e)); XCTAssertEqual(l.palette.panelInk, w.palette.panelInk); XCTAssertEqual(l.slider, w.slider)
        XCTAssertNotEqual(w.palette.ink, l.palette.ink, "The original is untouched")
    }
    func testPanelsLeaveRoomForContent() { for w in World.all + World.styles { XCTAssertTrue(w.panel.figure.isPanelSafe || w.panel.figure == .leaf, w.name) } }

    func testPixelGlyphsAreSquare() { for g in Glyph.allCases { if let p = g.pixels { XCTAssertEqual(p.count, 13, "\(g)"); XCTAssertTrue(p.allSatisfy { $0.count == 13 }, "\(g)") } } }
}
