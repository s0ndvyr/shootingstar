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
}
