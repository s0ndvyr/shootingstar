import XCTest
final class Probe: XCTestCase { func testHost() { XCTAssertNotNil(Bundle.main.bundleIdentifier) } }
