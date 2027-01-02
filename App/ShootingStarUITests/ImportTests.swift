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
    private func openPicker(_ folder: String? = nil) {
        id("nav-library").tap(); see(id("import")); id("import").tap()
        see(app.navigationBars.firstMatch, 30, "The picker opens"); Thread.sleep(forTimeInterval: 2); shot("import-picker")
        if !file("Picker ").waitForExistence(timeout: 5) {
            let browse = app.tabBars.buttons["Browse"].firstMatch
            for _ in 0..<3 where !file("On My iPhone").exists && browse.exists { browse.tap(); Thread.sleep(forTimeInterval: 1) }
            if file("On My iPhone").exists { file("On My iPhone").tap() }
        }
        see(file("Picker "), 20, "The songs in Files")
        if let folder { file(folder).tap(); Thread.sleep(forTimeInterval: 1.5) }
    }
    private func open(_ names: [String]) {
        for n in names { see(file(n), 10); file(n).tap() }
        shot("import-chosen"); let b = app.buttons["Open"].firstMatch; see(b); b.tap()
    }

    func test1OneSong() {
        app.launch(); see(id("nav-library"), 90); openPicker(); open(["Picker One"])
        Thread.sleep(forTimeInterval: 2); shot("import-after-2s")
        see(app.staticTexts["Import Finished"].firstMatch, 30, "The app says what happened"); shot("import-finished")
        see(app.staticTexts["1 song added"].firstMatch, 5)
    }
}
