import CoreText
import StarThemes
import SwiftUI

enum Fonts {
    /// Registers the bundled typefaces. Called once, before the first screen.
    static func register() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
    }
}

enum Voice {
    case hero, title, heading, body, label, caption, numeral, clock
    var size: Double { switch self { case .hero: 34; case .title: 25; case .heading: 18; case .body: 16; case .label: 14; case .caption: 12; case .numeral: 13; case .clock: 44 } }
    func face(_ t: Typography) -> Face { switch self { case .hero, .title, .heading: t.display; case .body, .label, .caption: t.body; case .numeral, .clock: t.numeral } }
}

extension Face {
    func font(_ size: Double) -> Font {
        let s = size * scale
        let w: Font.Weight = switch weight { case ..<150: .ultraLight; case ..<250: .thin; case ..<350: .light; case ..<450: .regular; case ..<550: .medium; case ..<650: .semibold; case ..<750: .bold; case ..<850: .heavy; default: .black }
        if let family { return .custom(family, fixedSize: s).weight(w) }
        let d: Font.Design = switch design { case .standard: .default; case .rounded: .rounded; case .serif: .serif; case .mono: .monospaced }
        return .system(size: s, weight: w, design: d)
    }
}

/// Sets type in the world's hand, and grows with the reader's text size.
private struct VoiceModifier: ViewModifier {
    let voice: Voice
    var size: Double?
    @Environment(\.world) private var w
    @ScaledMetric(relativeTo: .body) private var unit = 1.0
    func body(content: Content) -> some View {
        let f = voice.face(w.type), big = voice == .hero || voice == .clock
        content.font(f.font((size ?? voice.size) * (big ? min(unit, 1.35) : unit))).tracking(f.tracking * (voice == .hero ? 1 : 0.7))
            .textCase(f.letterCase == .upper ? .uppercase : f.letterCase == .lower ? .lowercase : nil)
            .monospacedDigitIf(voice == .numeral || voice == .clock).opacity(Lab.off.contains("text") ? 0 : 1)
    }
}
private extension View {
    @ViewBuilder func monospacedDigitIf(_ on: Bool) -> some View { if on { monospacedDigit() } else { self } }
}
extension View {
    func voice(_ v: Voice, size: Double? = nil) -> some View { modifier(VoiceModifier(voice: v, size: size)) }
}

/// Primary and secondary text colours for wherever the text is.
struct Inked: ViewModifier {
    enum Tone { case ink, soft, accent }
    let tone: Tone
    @Environment(\.world) private var w
    @Environment(\.ground) private var g
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        content.foregroundStyle(tone == .ink || (tone == .soft && contrast == .increased) ? w.ink(g) : tone == .soft ? w.soft(g) : w.accent(g))
    }
}
extension View { func inked(_ t: Inked.Tone = .ink) -> some View { modifier(Inked(tone: t)) } }

/// A glyph drawn the way the world draws its icons.
struct Icon: View {
    let glyph: Glyph
    var size: Double
    @Environment(\.world) private var w
    @ScaledMetric(relativeTo: .body) private var unit = 1.0
    init(_ g: Glyph, size: Double = 18) { glyph = g; self.size = size }
    var body: some View {
        let s = size * min(unit, 1.5)
        Group {
            if w.icons.family == .pixel, let p = glyph.pixels { PixelIcon(rows: p).frame(width: s * 1.1, height: s * 1.1) } else {
                let own = w.icons.overrides[glyph]
                Image(systemName: own ?? glyph.symbol).symbolVariant(w.icons.filled && own == nil && glyph.canFill ? .fill : .none)
                    .symbolRenderingMode(w.icons.multicolor ? .hierarchical : .monochrome)
                    .font(.system(size: s, weight: Face(weight: w.icons.weight).symbolWeight))
            }
        }.accessibilityHidden(true)
    }
}
private extension Face { var symbolWeight: Font.Weight { switch weight { case ..<250: .thin; case ..<350: .light; case ..<450: .regular; case ..<550: .medium; case ..<650: .semibold; case ..<750: .bold; default: .heavy } } }
private extension Glyph { var canFill: Bool { [.library, .studio, .album, .artist, .folder, .project, .collection, .record, .stats, .storage, .preset, .notes, .settings, .timer, .lock, .sound].contains(self) } }

private struct PixelIcon: View, Equatable {
    let rows: [String]
    var body: some View {
        Canvas { c, s in
            let u = s.width / 13; var p = Path()
            for (y, r) in rows.enumerated() { for (x, ch) in r.enumerated() where ch == "#" { p.addRect(CGRect(x: Double(x) * u, y: Double(y) * u, width: u + 0.15, height: u + 0.15)) } }
            c.fill(p, with: .foreground)
        }
    }
}
