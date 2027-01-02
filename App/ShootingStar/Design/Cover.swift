import StarLibrary
import StarThemes
import SwiftUI

/// A song's cover in the sizes that effects need: sharp, as a soft-edged haze, and as a field of its colours.
@MainActor
final class Cover {
    let image: UIImage
    private(set) lazy var haze = Self.draw(Self.draw(image, 20, inset: 5), 120)
    private(set) lazy var field = Self.draw(Self.draw(Self.draw(image, 5), 20), 90)
    /// Its one colour, dark enough for white lettering to be read on it.
    private(set) lazy var tone: Color = {
        var p = [UInt8](repeating: 0, count: 4)
        let c = CGContext(data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        c?.interpolationQuality = .high; if let i = Self.draw(image, 5).cgImage { c?.draw(i, in: CGRect(x: 0, y: 0, width: 1, height: 1)) }
        let v = p.prefix(3).map { Double($0) / 255 }, k = min(1, 0.42 / max(0.01, v.max() ?? 1))
        return RGBA(v[0] * k, v[1] * k, v[2] * k, 1).color
    }()
    init(_ i: UIImage) { image = i }

    /// Scaling down and up again is a blur that costs nothing later.
    private static func draw(_ i: UIImage, _ n: Double, inset: Double = 0) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: n, height: n), format: f).image { c in c.cgContext.interpolationQuality = .high; i.draw(in: CGRect(x: inset, y: inset, width: n - 2 * inset, height: n - 2 * inset)) }
    }
}

/// Finds the cover of a song. Songs without one have the picture made from their name.
struct CoverPicture<Content: View>: View {
    let track: Track?
    /// Without the symbol, for a disc that has its hub there.
    var plain = false
    @ViewBuilder let content: (Cover?) -> Content
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @State private var cover: Cover?
    var body: some View {
        content(cover).task(id: "\(track?.artwork ?? "") \(track?.title ?? "") \(w.look) \(plain)") {
            guard let track else { cover = nil; return }
            var i: UIImage?
            if let n = track.artwork { i = app.artwork.cached(n, .card); if i == nil { i = await app.artwork.image(n, .card) } }
            if Task.isCancelled { return }
            if i == nil { i = Pictures.picture("cover \(track.title) \(w.look) \(plain)", 2, opaque: true) { CoverDrawing(seed: track.title, glyph: plain ? nil : track.source == .recording ? .mic : .song, big: true).frame(width: 260, height: 260).environment(\.world, w) } }
            cover = i.map { Cover($0) }
        }
    }
}

/// The colours of the song behind its player: a field of them in Vivid, a single one from above in Pulse.
struct PlayerBackdrop: View {
    let track: Track
    @Environment(\.world) private var w
    var body: some View {
        CoverPicture(track: track) { c in
            ZStack {
                w.palette.backdrop.color
                if let c {
                    Group {
                        if w.id == .pulse { LinearGradient(stops: [.init(color: c.tone, location: 0), .init(color: c.tone.opacity(0.45), location: 0.38), .init(color: .clear, location: 0.72)], startPoint: .top, endPoint: .bottom) } else {
                            Image(uiImage: c.field).resizable().interpolation(.high).saturation(1.35)
                            LinearGradient(colors: [.black.opacity(0.5), .black.opacity(0.58), w.palette.backdrop.alpha(0.9).color], startPoint: .top, endPoint: .bottom)
                        }
                    }.id(ObjectIdentifier(c)).transition(.opacity)
                }
            }.animation(.easeInOut(duration: 0.7), value: c.map { ObjectIdentifier($0) })
        }.ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
    }
}
