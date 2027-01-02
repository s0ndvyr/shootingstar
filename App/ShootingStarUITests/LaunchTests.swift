import XCTest

/// The app exactly as someone opens it after installing: no arguments and no demo songs. CI runs these on a Release build whose
/// main thread is as small as an iPhone's. See Tools/ci/launch_check.sh, which runs them in order and adds songs in between.
final class LaunchTests: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }
    private func id(_ s: String) -> XCUIElement { app.descendants(matching: .any)[s].firstMatch }
    private func see(_ e: XCUIElement, _ t: Double = 20, _ why: String = "", line: UInt = #line) {
        if e.waitForExistence(timeout: t) { return }
        // Tells a tap that got lost from a page that is slow to come.
        let on = ["home", "library", "studio", "record", "worlds"].filter { id("nav-\($0)").exists && id("nav-\($0)").isSelected }
        print("NOTE \(Date()) selected: \(on), came late: \(e.exists)"); shot("launch-stuck")
        XCTFail("\(why) \(e). App state \(app.state.rawValue), selected \(on), came late \(e.exists)", line: line)
    }
    private func shot(_ n: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    private func stays(_ seconds: Double, line: UInt = #line) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { XCTAssertEqual(app.state, .runningForeground, "The app closed", line: line); Thread.sleep(forTimeInterval: 2) }
    }
    private func tour() {
        for (n, title) in [("library", "Library"), ("studio", "Studio"), ("record", "Record"), ("worlds", "Worlds")] { id("nav-\(n)").tap(); see(app.staticTexts[title].firstMatch, 15, n); shot("launch-\(n)") }
        id("nav-home").tap()
    }

    func test1FreshInstallOpensAndStaysOpen() {
        app.launch(); see(id("nav-library"), 90, "The first screen appears"); shot("launch-first"); stays(60); tour(); stays(5)
        XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 3); app.activate(); see(id("nav-library")); stays(5)
    }

    func test2KeepsWhatWasMadeAndReopens() {
        app.launch(); see(id("nav-library"), 90); id("nav-library").tap(); see(id("tile-Playlists")); id("tile-Playlists").tap()
        see(id("new-container")); id("new-container").tap(); let f = id("name-field"); see(f); f.tap(); f.typeText("Morning"); id("sheet-done").tap()
        see(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Morning'")).firstMatch, 10)
        for _ in 0..<3 { app.terminate(); app.launch(); see(id("nav-library"), 60, "Opens again after being closed by force"); stays(4) }
        id("nav-library").tap(); see(id("tile-Playlists")); id("tile-Playlists").tap(); see(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Morning'")).firstMatch, 10, "The playlist is still there")
    }

    func test3OpensWithSongsAndPlays() {
        app.launch(); see(id("nav-library"), 90); id("nav-library").tap(); see(id("tile-Songs")); id("tile-Songs").tap()
        // Home shows the same songs as cards, so wait for the one that can be touched here.
        let songs = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Recovered song' OR label BEGINSWITH 'Launch Tone'")); see(songs.firstMatch, 30, "Songs on disk are in the library")
        var row: XCUIElement?
        for _ in 0..<15 where row == nil { row = songs.allElementsBoundByIndex.first { $0.isHittable }; if row == nil { Thread.sleep(forTimeInterval: 1) } }
        guard let row else { return XCTFail("No song can be tapped") }
        row.tap()
        see(id("mini-player"), 15, "Playing sets up the audio hardware"); stays(10); id("mini-player").tap(); see(id("player-play"), 20); shot("launch-player"); stays(5)
        app.terminate(); app.launch(); see(id("mini-player"), 60, "The last session comes back"); stays(10)
    }
}
