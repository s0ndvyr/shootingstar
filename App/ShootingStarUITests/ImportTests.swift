import XCTest

/// Importing the way a person does it: through the Files picker, into the real library of a release build.
/// Tools/ci/import_check.sh puts the songs into "On My iPhone" first.
final class ImportTests: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }
    private func id(_ s: String) -> XCUIElement { app.descendants(matching: .any)[s].firstMatch }
    private func see(_ e: XCUIElement, _ t: Double = 20, _ why: String = "", line: UInt = #line) {
        if !e.waitForExistence(timeout: t) { shot("import-stuck"); print("NOTE screen\n\(app.debugDescription)"); XCTFail("\(why) \(e)", line: line) }
    }
    private func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    private func file(_ n: String) -> XCUIElement { app.cells.matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", n, n)).firstMatch }

    /// Opens the picker, walks to "On My iPhone" and then into `folder`, if one is given.
    private func openPicker(_ folder: String? = nil, whole: Bool = false) {
        if whole { id("nav-home").tap(); see(id("home-more")); id("home-more").tap(); see(app.buttons["Import Folder"].firstMatch); app.buttons["Import Folder"].firstMatch.tap() } else { id("nav-library").tap(); see(id("import")); id("import").tap() }
        // Files starts as a program of its own and remembers the folder it was in last. Walk from wherever it is to "On My iPhone".
        let browse = app.buttons.matching(NSPredicate(format: "label == 'Browse'")).firstMatch; see(browse, 60, "The picker opens"); Thread.sleep(forTimeInterval: 2); shot("import-picker")
        for _ in 0..<8 where !file("Picker One").exists {
            if file("On My iPhone").exists { file("On My iPhone").tap() } else if back.exists { back.tap() } else { browse.tap() }
            Thread.sleep(forTimeInterval: 1.5)
        }
        see(file("Picker One"), 20, "The songs in Files")
        if let folder { file(folder).tap(); see(file("Deep A"), 20, "Inside the folder"); Thread.sleep(forTimeInterval: 1) }
    }
    private var back: XCUIElement { app.navigationBars.buttons.matching(NSPredicate(format: "identifier == 'BackButton' OR label IN {'Back', 'Browse', 'On My iPhone'}")).firstMatch }
    private func open(_ names: [String]) {
        for n in names { see(file(n), 10); file(n).tap(); Thread.sleep(forTimeInterval: 0.6); let c = file(n); print("NOTE tapped \(n), selected \(c.isSelected), value \(c.value ?? "-")") }
        shot("import-chosen-\(names.count)-\(names[0].suffix(3))"); let b = app.buttons["Open"].firstMatch; see(b); b.tap()
    }

    /// The app's own account of what happened, then back to the library.
    private func outcome(_ lines: [String], _ name: String) {
        see(app.staticTexts["Import Finished"].firstMatch, 60, "The app says what happened"); shot(name)
        for l in lines { see(app.staticTexts[l].firstMatch, 5, l) }
        id("sheet-done").tap()
        if !app.staticTexts["Import Finished"].firstMatch.waitForNonExistence(timeout: 30) { shot("import-stuck"); print("NOTE screen\n\(app.debugDescription)"); XCTFail("Done closes the sheet") }
    }
    private func songs(_ n: Int) { see(app.buttons.matching(NSPredicate(format: "identifier == 'tile-Songs' AND label == 'Songs, \(n)'")).firstMatch, 15, "\(n) songs in the library") }

    func test1OneSong() {
        app.launch(); see(id("nav-library"), 90); openPicker(); open(["Picker One"])
        outcome(["1 song added"], "import-one"); songs(1)
        id("tile-Songs").tap(); let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Picker One' AND label CONTAINS '20 seconds'")).firstMatch; see(row, 15); row.tap()
        see(id("mini-player"), 15, "The imported song plays"); XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 10)); shot("import-playing")
    }

    func test2EveryFormatAtOnceAndABrokenFile() {
        app.launch(); see(id("nav-library"), 90); openPicker(); open(["Picker mp3", "Picker flac", "Picker aac", "Picker alac", "Picker caf", "Picker raw", "Picker broken"])
        outcome(["6 songs added", "1 file could not be added"], "import-many"); songs(7)
    }

    func test3SongsStayAndAreNotAddedTwice() {
        for _ in 0..<2 { app.launch(); see(id("nav-library"), 90); id("nav-library").tap(); songs(7); app.terminate() }
        app.launch(); see(id("nav-library"), 90); openPicker(); open(["Picker One", "Picker Two"])
        outcome(["1 song added", "1 file already in your library"], "import-again"); songs(8)
    }

    func test4FromAnotherFolder() {
        app.launch(); see(id("nav-library"), 90); openPicker("Picker Folder"); open(["Deep A"]); outcome(["1 song added"], "import-deep"); songs(9)
    }

    /// Files cannot hand over a folder as a copy, so folders have an entry of their own.
    func test5AWholeFolder() {
        app.launch(); see(id("nav-library"), 90); openPicker("Picker Folder", whole: true); Thread.sleep(forTimeInterval: 2); shot("import-folder")
        let b = app.buttons["Open"].firstMatch; see(b); XCTAssertTrue(b.isEnabled, "A folder can be chosen"); b.tap()
        // Now and then iOS refuses to hand a folder over. Nothing may hang then: the app has to say so, and a second try, as it suggests, has to work.
        let wrong = app.staticTexts["Something went wrong"].firstMatch, end = Date.now + 60
        while !wrong.exists, !app.staticTexts["Import Finished"].firstMatch.exists, Date.now < end { Thread.sleep(forTimeInterval: 1) }
        if wrong.exists {
            print("NOTE iOS refused the folder and the app said so"); shot("import-folder-refused"); app.buttons["OK"].firstMatch.tap(); openPicker("Picker Folder", whole: true); Thread.sleep(forTimeInterval: 2)
            see(b); b.tap()
        }
        outcome(["1 song added", "1 file already in your library"], "import-folder-done"); id("nav-library").tap(); songs(10)
        see(app.buttons["tile-Folders"].firstMatch); XCTAssertEqual(app.buttons["tile-Folders"].firstMatch.label, "Folders, 2", "Its structure is kept")
    }

    func test6CancellingChangesNothing() {
        app.launch(); see(id("nav-library"), 90); openPicker(); app.buttons.matching(NSPredicate(format: "label IN {'Cancel', 'Close'}")).firstMatch.tap()
        Thread.sleep(forTimeInterval: 4); XCTAssertFalse(app.staticTexts["Import Finished"].exists); XCTAssertFalse(app.staticTexts["Something went wrong"].exists); songs(10)
    }

    func test7StorageCountsTheMusic() {
        app.launch(); see(id("nav-library"), 90); id("nav-library").tap(); let link = app.buttons["Storage"].firstMatch
        for _ in 0..<5 where !link.exists || !link.isHittable { app.swipeUp() }
        link.tap(); let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Music, '")).firstMatch; see(row, 15); shot("import-storage")
        XCTAssertTrue(row.label.contains("MB"), "About 7 MB were imported, the page says: \(row.label)")
    }
}
