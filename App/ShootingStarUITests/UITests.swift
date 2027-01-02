import XCTest

/// Drives the real app over a synthesised library (`-demo`, debug builds only).
class AppCase: XCTestCase {
    let app = XCUIApplication()
    private static var seeded = false

    override func setUp() { continueAfterFailure = false }

    @discardableResult
    func launch(_ world: String = "spatialGlass", _ extra: [String] = [], fresh: Bool = false) -> XCUIApplication {
        // The first launch builds the demo songs; later ones reuse them.
        app.launchArguments = ["-demo", "-world", world] + (Self.seeded && !fresh ? ["-keep"] : []) + extra
        app.launch(); Self.seeded = !fresh
        return app
    }
    func id(_ s: String) -> XCUIElement { app.descendants(matching: .any)[s].firstMatch }
    func see(_ e: XCUIElement, _ t: Double = 15, _ why: String = "", line: UInt = #line) { XCTAssertTrue(e.waitForExistence(timeout: t), "\(why) \(e)", line: line) }
    /// Waits until something has come to rest. A page that is still sliding in reports places where its buttons no longer are a moment later.
    func still(_ e: XCUIElement, _ t: Double = 10) {
        var last = e.frame; let end = Date.now + t
        while Date.now < end { Thread.sleep(forTimeInterval: 0.3); let f = e.frame; if f == last, !f.isEmpty { return }; last = f }
    }
    func shot(_ n: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
}

final class FlowTests: AppCase {
    func testEveryDestinationOpens() {
        launch(); see(id("nav-library"), 60)
        for (n, title) in [("library", "Library"), ("studio", "Studio"), ("record", "Record"), ("worlds", "Themes")] { id("nav-\(n)").tap(); see(app.staticTexts[title].firstMatch, 5, n) }
    }

    func testBrowsePlayAndControl() {
        launch(); see(id("nav-library"), 60); id("nav-library").tap(); see(id("tile-Songs")); id("tile-Songs").tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Night Bus, Mira Vale'")).firstMatch; see(row); row.tap()
        see(id("mini-player"), 5); XCTAssertTrue(id("mini-player").label.contains("Night Bus")); id("mini-player").tap()
        let play = id("player-play"); see(play, 5); XCTAssertEqual(play.label, "Pause"); play.tap(); expect(play, "Play")
        // The demo songs last 24 seconds. On a slow machine one can end before this point, so go by the song that is paused now.
        let order = ["Night Bus", "Paper Moons", "Pool Lights", "Small Gods", "Static Bloom", "Tidal", "Vacancy"], now = order.firstIndex { app.staticTexts[$0].exists } ?? order.count
        XCTAssertLessThan(now, order.count - 1, "A known song is on screen")
        app.buttons["Next"].firstMatch.tap(); see(app.staticTexts[order[min(now + 1, order.count - 1)]].firstMatch, 10, "The next song follows \(order[min(now, order.count - 1)])")
        app.buttons["Favorite"].firstMatch.tap(); see(app.buttons["Remove favorite"].firstMatch, 5)
        id("player-close").tap(); see(id("mini-player"), 5)
    }
    private func expect(_ e: XCUIElement, _ label: String) { let x = expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: e); wait(for: [x], timeout: 5) }

    func testCreatePlaylistAndAddSongs() {
        launch(fresh: true); see(id("nav-library"), 60); id("nav-library").tap(); see(id("tile-Playlists")); id("tile-Playlists").tap()
        see(id("new-container")); id("new-container").tap(); let f = id("name-field"); see(f); f.tap(); f.typeText("Morning"); id("sheet-done").tap()
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Morning'")).firstMatch; see(card, 5); card.tap()
        app.buttons["Choose Songs"].firstMatch.tap()
        let song = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ferris'")).firstMatch; see(song, 5); song.tap(); id("sheet-done").tap()
        see(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ferris'")).firstMatch, 5)
    }

    func testSearch() {
        launch(); see(id("nav-library"), 60); id("nav-library").tap(); see(id("tile-Songs")); still(id("tile-Songs")); let b = app.buttons["Search"].firstMatch; still(b); b.tap(); let f = id("search-field"); see(f); f.tap(); f.typeText("tidal")
        see(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tidal'")).firstMatch, 5); XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Night Bus'")).firstMatch.waitForNonExistence(timeout: 5), "Other songs leave the results")
    }

    func testChangingWorldKeepsPlaying() {
        launch("spatialGlass", ["-playing", "1", "-screen", "worlds"]); let w = id("world-bliss"); see(w, 60); w.tap()
        see(id("nav-start"), 8, "The new world brings its own navigation"); XCTAssertTrue(app.buttons["Pause"].firstMatch.exists, "Music goes on")
    }

    /// A new world changes how a page looks, not where the listener is on it.
    func testChangingWorldKeepsThePlaceOnThePage() {
        launch("spatialGlass", ["-screen", "worlds"]); see(id("world-bliss"), 60); let w = id("world-liminal")
        for _ in 0..<25 where !(w.exists && w.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(w.isHittable, "The last worlds can be reached"); w.tap()
        let chosen = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: w); wait(for: [chosen], timeout: 20)
        Thread.sleep(forTimeInterval: 2); shot("place-kept"); XCTAssertTrue(w.isHittable, "The list is still where it was")
    }

    func testEmptyLibraryOffersAWayIn() { launch("aurora", ["-empty", "1"], fresh: true); see(app.buttons["Import Music"].firstMatch, 30); shot("empty"); app.buttons["Import Music"].firstMatch.tap(); see(app.navigationBars.firstMatch, 10, "The file browser opens") }

    /// A finger often rests for a moment. Every kind of button has to work then too, not only after a tap as short as a test makes it.
    func testASlowTapIsStillATap() {
        launch("spatialGlass", ["-playing", "1", "-screen", "studio"]); see(id("slider-Bass"), 60); var lost: [String] = []
        func press(_ e: XCUIElement, _ name: String, _ shows: XCUIElement) {
            see(e, 15, name); still(e)
            for t in [0.2, 0.4] {
                e.press(forDuration: t)
                let worked = shows.waitForExistence(timeout: 8), menu = app.buttons["Play Next"].firstMatch
                // A busy machine can stretch a press until it is long enough for the menu of a song, which then rightly opens. Close it and go on.
                if menu.exists {
                    print("NOTE \(name) was held long enough for its menu at \(t) s")
                    for _ in 0..<3 where menu.exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap(); _ = menu.waitForNonExistence(timeout: 5) }
                    XCTAssertFalse(menu.exists, "The menu closes"); if worked { return }; continue
                }
                if worked { print("NOTE \(name) worked at \(t) s"); return }
                lost.append("\(name) at \(t) s"); print("NOTE \(name) LOST at \(t) s")
            }
            e.tap(); see(shows, 8, name)
        }
        press(app.buttons["Effects"].firstMatch, "chip", id("Compressor"))
        press(id("nav-library"), "navigation", id("tile-Songs"))
        press(id("tile-Songs"), "tile", app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ferris, '")).firstMatch)
        press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ferris, '")).firstMatch, "song", app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'mini-player' AND label CONTAINS 'Ferris'")).firstMatch)
        press(id("mini-player"), "mini player", id("player-play"))
        XCTAssertEqual(lost, [], "Presses that did nothing")
    }

    /// The three styles, one after the other and in another colour, with music playing. The worlds are one step further in.
    func testStylesAndAccents() {
        launch("studio", ["-playing", "1", "-screen", "themes"]); see(id("world-studio"), 60); still(id("world-studio")); XCTAssertTrue(id("world-studio").isSelected); shot("themes-studio")
        func clear(_ e: XCUIElement) { for _ in 0..<8 where !e.exists || e.frame.maxY > id("mini-player").frame.minY - 8 { app.swipeUp(velocity: .slow) }; for _ in 0..<8 where e.frame.minY < 90 { app.swipeDown(velocity: .slow) }; still(e) }
        func chosen(_ n: String) { let x = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: id(n)); wait(for: [x], timeout: 15) }
        clear(id("world-vivid")); id("world-vivid").tap(); chosen("world-vivid"); shot("themes-vivid")
        clear(id("accent-blue")); id("accent-blue").tap(); chosen("accent-blue"); Thread.sleep(forTimeInterval: 1); shot("themes-vivid-blue")
        clear(id("world-pulse")); id("world-pulse").tap(); chosen("world-pulse"); XCTAssertFalse(id("world-vivid").isSelected); shot("themes-pulse")
        XCTAssertTrue(app.buttons["Pause"].firstMatch.exists, "Music goes on")
        for n in ["home", "library", "studio", "record"] { id("nav-\(n)").tap(); Thread.sleep(forTimeInterval: 0.8); shot("pulse-page-\(n)") }
        id("nav-worlds").tap(); clear(id("open-worlds")); id("open-worlds").tap(); see(id("world-frutigerAero"), 15, "All worlds are still there"); still(id("world-frutigerAero")); id("world-frutigerAero").tap(); chosen("world-frutigerAero")
        XCTAssertTrue(app.buttons["Pause"].firstMatch.exists, "Music goes on")
    }

    /// From the library to a playing song, in each style. The row has to be where the system believes it is.
    func testASongCanBeTappedInEachStyle() {
        for w in ["studio", "vivid", "pulse"] {
            launch(w); see(id("nav-library"), 60, w); id("nav-library").tap(); see(id("tile-Songs"), 15, w); id("tile-Songs").tap()
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ferris, '")).firstMatch; see(row, 15, w); Thread.sleep(forTimeInterval: 1); XCTAssertTrue(row.isHittable, "\(w) \(row.frame)"); row.tap()
            see(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'mini-player' AND label CONTAINS 'Ferris'")).firstMatch, 15, w)
        }
    }

    /// Questions are asked in the app's own dress, and no means no.
    func testAQuestionIsAskedBeforeDeleting() {
        launch("studio", ["-screen", "storage"]); let b = app.buttons["Delete All Separated Stems…"].firstMatch; see(b, 60); for _ in 0..<6 where !b.isHittable { app.swipeUp(velocity: .slow) }; still(b); b.tap()
        see(id("question-yes")); shot("question"); id("question-no").tap(); XCTAssertTrue(id("question-yes").waitForNonExistence(timeout: 5))
    }

    /// The three points of the equalizer under a finger, with music playing and across pages.
    func testEqualizerPointsMoveWhileMusicPlays() {
        launch("spatialGlass", ["-playing", "1", "-screen", "equalizer"]); let reset = id("eq-reset-all"), bar = id("mini-player"); see(id("eq-point-0"), 60); see(bar)
        func value(_ e: XCUIElement) -> String { e.value as? String ?? "" }
        func becomes(_ e: XCUIElement, _ text: String, _ why: String) { let x = expectation(for: NSPredicate(format: "value CONTAINS %@", text), evaluatedWith: e); wait(for: [x], timeout: 8); print("NOTE \(why): \(value(e))") }
        for _ in 0..<6 where !reset.exists || reset.frame.maxY > bar.frame.minY - 12 { app.swipeUp(velocity: .slow) }
        reset.tap(); for i in 0..<3 { becomes(id("eq-point-\(i)"), "0 dB", "point \(i) reset") }
        for _ in 0..<6 where id("eq-graph").frame.minY < 120 { app.swipeDown(velocity: .slow) }
        shot("eq-flat"); let g = id("eq-graph"); still(g)
        for (i, dx) in [(0, 30.0), (1, -30), (2, -24)] {
            let p = id("eq-point-\(i)"), before = value(p), c = p.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            c.press(forDuration: 0.1, thenDragTo: c.withOffset(CGVector(dx: dx, dy: i == 1 ? 50 : -70)), withVelocity: .slow, thenHoldForDuration: 0.1)
            becomes(p, i == 1 ? "-" : "+", "point \(i) moved"); XCTAssertNotEqual(value(p).split(separator: ",").first, before.split(separator: ",").first, "Sideways changes the frequency")
        }
        shot("eq-moved")
        // Exact numbers, below the graph. Swipes start at the edge, where no point can be caught.
        func reach(_ e: XCUIElement) {
            for _ in 0..<8 where !e.exists || e.frame.maxY > bar.frame.minY - 12 { let c = app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.6)); c.press(forDuration: 0.05, thenDragTo: c.withOffset(CGVector(dx: 0, dy: -160)), withVelocity: .slow, thenHoldForDuration: 0.1) }
            still(e)
        }
        reach(id("eq-section-0")); id("eq-section-0").tap(); let f = id("eq-number-Frequency"); see(f); reach(f); f.tap(); f.typeText("58\n"); becomes(id("eq-point-0"), "58 Hz", "typed frequency")
        let gain = id("eq-number-Gain"); reach(gain); gain.tap(); gain.typeText("12\n"); becomes(id("eq-point-0"), "+12.0 dB", "typed gain"); shot("eq-typed")
        reach(id("eq-section-on")); id("eq-section-on").tap(); becomes(id("eq-point-0"), "Off", "section off"); id("eq-section-on").tap()
        // Other pages and back: the sound stays and so does the music.
        for n in ["library", "home", "studio"] { id("nav-\(n)").tap(); Thread.sleep(forTimeInterval: 0.6) }
        see(id("eq-point-0"), 8); becomes(id("eq-point-0"), "58 Hz, +12.0 dB", "after other pages"); XCTAssertTrue(app.buttons["Pause"].firstMatch.exists, "Music goes on")
        reach(id("eq-section-reset")); id("eq-section-reset").tap(); becomes(id("eq-point-0"), "90 Hz, 0 dB", "one section reset"); XCTAssertFalse(value(id("eq-point-1")).contains(", 0 dB"), "The others stay")
    }

    func testStudioTabs() {
        launch("spatialGlass", ["-playing", "1", "-screen", "studio"]); see(id("slider-Bass"), 60)
        for (t, shows) in [("Effects", "Compressor"), ("Adjust", "Loop"), ("Stems", "Separate this song"), ("Edit", "Trim and cut"), ("Export", "Format")] { let b = app.buttons[t].firstMatch; if !b.isHittable { app.buttons["Adjust"].firstMatch.swipeLeft() }; b.tap(); see(id(shows), 8, t); Thread.sleep(forTimeInterval: 0.8); shot("studio-\(t)") }
        // The mini player covers the foot of the page, so the button has to be clear of it before it can be tapped.
        let go = id("export-start"), bar = id("mini-player").frame.minY
        for _ in 0..<8 where !go.exists || go.frame.maxY > bar - 12 { app.swipeUp(velocity: .slow) }
        shot("studio-Export-end"); XCTAssertLessThan(go.frame.maxY, bar, "The export button can be reached")
        go.tap(); let ready = id("Ready").waitForExistence(timeout: 60)
        XCTAssertTrue(ready, "The song is rendered to a file. On screen: \(app.staticTexts.allElementsBoundByIndex.prefix(40).map(\.label))"); shot("studio-Exported")
    }
}

/// Pictures of every world for people to look at, and a check that each one can be used at all.
final class WorldTour: AppCase {
    private static let worlds = ["frutigerAero", "bliss", "y2kCyber", "spatialGlass", "dreamcore", "aurora", "deepSpace", "kawaii", "abyss", "solarpunk", "aquatica", "goldenAutumn", "frostbite", "wildwood",
                                 "aeroGlass", "retroTech", "analogDreams", "macintosh", "celestia", "enchanted", "cottagecore", "surrealism", "rococo", "liminal"]
    func tour(_ part: Int) {
        continueAfterFailure = true
        for w in Self.worlds.enumerated().filter({ $0.offset % 3 == part }).map(\.element) {
            launch(w, ["-playing", "1"]); let m = id("mini-player"); see(m, 60, w); Thread.sleep(forTimeInterval: 1); shot("\(w)-1-home")
            m.tap()
            // On an overloaded runner SpringBoard can stall for seconds and swallow a touch before the app may act on it.
            // A second tap is what a person would do; it is reported, and a button that never works still fails.
            if !id("player-play").waitForExistence(timeout: 8) { print("NOTE \(w): the first tap on the mini player had no effect"); if m.isHittable { m.tap() } }
            see(id("player-play"), 15, w); Thread.sleep(forTimeInterval: 1.2); shot("\(w)-2-player")
            launch(w, ["-playing", "1", "-screen", "studio"]); see(id("slider-Bass"), 20, w); shot("\(w)-3-studio")
            launch(w, ["-playing", "1", "-screen", "songs"]); see(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Night Bus'")).firstMatch, 20, w); shot("\(w)-4-songs")
        }
    }
    /// The three styles on every kind of page, and Vivid in a second colour.
    func testStyles() {
        continueAfterFailure = true
        for (w, more) in [("studio", []), ("vivid", []), ("pulse", []), ("vivid", ["-accent", "blue"])] {
            let n = more.isEmpty ? w : "vividblue"
            launch(w, ["-playing", "1"] + more); let m = id("mini-player"); see(m, 60, w); Thread.sleep(forTimeInterval: 1); shot("\(n)-1-home"); app.swipeUp(); Thread.sleep(forTimeInterval: 1); shot("\(n)-1-home-below")
            let pages = [("player", "player-play"), ("equalizer", "eq-graph"), ("effects", "Compressor"), ("songs", "mini-player"), ("themes", "world-studio")] + (more.isEmpty ? [("library", "tile-Songs"), ("stems", "mini-player"), ("adjust", "mini-player"), ("edit", "mini-player"), ("export", "mini-player"), ("record", "mini-player"), ("settings", "mini-player"), ("storage", "mini-player"), ("stats", "mini-player"), ("album", "mini-player"), ("queue", "Queue"), ("details", "nav-library")] : [])
            for (i, (p, shows)) in pages.enumerated() { launch(w, ["-playing", "1", "-screen", p] + more); see(id(shows), 25, "\(n) \(p)"); Thread.sleep(forTimeInterval: 1.2); shot("\(n)-\(i + 2)-\(p)") }
        }
        for v in ["echoes", "disc"] { launch("studio", ["-playing", "1", "-screen", "visual", "-visual", v]); see(id("player-play"), 25, v); Thread.sleep(forTimeInterval: 1.5); shot("studio-visual-\(v)") }
        for w in ["studio", "vivid", "pulse"] { launch(w, ["-empty", "1"], fresh: true); see(app.buttons["Import Music"].firstMatch, 40, w); shot("\(w)-empty") }
    }
    func testWorlds1() { tour(0) }
    func testWorlds2() { tour(1) }
    func testWorlds3() { tour(2) }
    func testWorldPicker() { launch("dreamcore", ["-screen", "worlds"]); see(id("world-frutigerAero"), 60); Thread.sleep(forTimeInterval: 1); shot("picker") }
}
