import XCTest
final class UIProbe: XCTestCase {
    func testLaunch() {
        let app = XCUIApplication(); app.launch()
        let a = XCTAttachment(screenshot: app.screenshot()); a.lifetime = .keepAlways; add(a)
    }
}
