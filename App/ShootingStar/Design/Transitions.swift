import StarThemes
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// One world dissolving into the next.
///
/// Animating the change itself would lay out and draw the whole page again for every frame of it. Instead a picture of the old world stays
/// on top while the new one is built once beneath it, and then fades. The fade is carried out by the system, so it stays even while the
/// app is busy.
@MainActor
enum Dissolve {
    private(set) static weak var cover: UIView?

    static func over(_ seconds: Double, _ change: () -> Void) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let w = scenes.compactMap(\.keyWindow).first, let c = w.snapshotView(afterScreenUpdates: false) else { change(); return }
        Touches.watch(w)
        // A change during a change: the new picture already shows the old one half gone.
        let last = cover
        c.isUserInteractionEnabled = false; c.accessibilityElementsHidden = true; c.frame = w.bounds; c.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        w.addSubview(c); last?.removeFromSuperview(); cover = c
        var t = Transaction(); t.disablesAnimations = true; withTransaction(t, change)
        Task {
            // Two frames later the new world is on screen, however long it took to build.
            await Frames.pass(2)
            UIView.animate(withDuration: seconds, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) { c.alpha = 0 } completion: { _ in c.removeFromSuperview() }
        }
    }
}

/// Waits for the screen to be drawn a number of times.
@MainActor
final class Frames: NSObject {
    private var left: Int, done: CheckedContinuation<Void, Never>?
    private init(_ n: Int) { left = n }
    static func pass(_ n: Int) async {
        let f = Frames(n)
        await withCheckedContinuation { c in f.done = c; CADisplayLink(target: f, selector: #selector(tick)).add(to: .main, forMode: .common) }
    }
    @objc private func tick(_ l: CADisplayLink) { left -= 1; if left <= 0 { l.invalidate(); done?.resume(); done = nil } }
}

/// Knows when the screen was last touched, so that work nobody is waiting for does not get in the way of a finger.
@MainActor
final class Touches: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private static weak var watcher: Touches?
    private static var last = -Double.infinity, down = false
    /// The first touches of a launch go into the startup log. If a tap ever does nothing, that tells whether it reached the app at all.
    private static var told = 0
    private static func tell(_ s: String) { if told < 12 { told += 1; StartupLog.note("touch: \(s)") } }

    /// Starts watching the window on screen.
    static func begin() { if let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first { watch(w) } }

    static func watch(_ w: UIWindow) {
        guard watcher?.view !== w else { return }
        let t = Touches(target: nil, action: nil); t.cancelsTouchesInView = false; t.delaysTouchesBegan = false; t.delaysTouchesEnded = false; t.delegate = t
        w.addGestureRecognizer(t); watcher = t
    }
    /// Returns after `seconds`, or later if the screen has not been left alone for a second by then.
    static func calm(_ seconds: Double) async {
        let end = CACurrentMediaTime() + seconds
        while !Task.isCancelled {
            let now = CACurrentMediaTime(), rest = max(end - now, down ? 0.3 : last + 1 - now)
            if rest <= 0 { return }
            try? await Task.sleep(for: .seconds(rest))
        }
    }
    // Only ever listens: it never recognises anything and never stands in another gesture's way.
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) { Self.down = true; Self.tell("down") }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent) { Self.tell("up"); Self.left(); state = .failed }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent) { Self.tell("cancelled by the system"); Self.left(); state = .failed }
    override func reset() { super.reset(); if Self.down { Self.left() } }
    private static func left() { down = false; last = CACurrentMediaTime() }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
}

/// How one page gives way to another in each world.
///
/// Every movement goes through the same chain of modifiers. With a branch for each kind, SwiftUI took the page for another page whenever
/// the world changed: it threw away all pages visited so far, with their scroll positions, and built them again at once.
private struct Moves: ViewModifier {
    let kind: Entrance, t: Double
    func body(content: Content) -> some View {
        let k = 1 - t
        var x = 0.0, y = 0.0, wide = 1.0, tall = 1.0, from = UnitPoint.center, spin = 0.0, turn = 0.0, alpha = 1.0, blur = 0.0, colour = 1.0
        switch kind {
        case .slide: x = t * 420
        case .pop: wide = 0.6 + 0.4 * k; tall = wide; from = .bottom; alpha = k * 2
        case .zoom: wide = 1 + 0.18 * t; tall = wide; alpha = k
        case .fade: alpha = k
        case .rise: y = t * 500; alpha = k * 1.6
        case .drop: y = -t * 620; spin = t * -4
        case .unfold: tall = max(0.02, k); from = .top; alpha = k * 4
        case .glitch: x = t > 0 && t < 1 ? Double((Int(t * 17) % 3) - 1) * 16 * t : 0; alpha = Int(t * 13) % 2 == 0 ? k : k * 0.5; colour = 1 + t * 3
        case .sweep: turn = t * 72; alpha = k * 2
        case .drift: x = t * 90; y = t * 130; spin = t * 5; alpha = k; blur = t * 7
        case .wipe, .bloom: break
        }
        return content.scaleEffect(x: wide, y: tall, anchor: from).offset(x: x, y: y).rotationEffect(.degrees(spin))
            .rotation3DEffect(.degrees(turn), axis: (0, 1, 0), anchor: .leading, perspective: 0.6)
            .saturation(colour).blur(radius: max(0, blur)).opacity(max(0, min(1, alpha)))
    }
}

/// The opening through which a page comes into view, in the worlds that uncover pages instead of moving them.
private struct Opening: View {
    let kind: Entrance, t: Double
    static func has(_ k: Entrance) -> Bool { k == .wipe || k == .bloom }
    var body: some View {
        let k = 1 - t
        GeometryReader { g in
            if kind == .wipe {
                Path { p in let w = (g.size.width + g.size.height * 0.5) * k; p.addLines([.zero, CGPoint(x: w, y: 0), CGPoint(x: w - g.size.height * 0.5, y: g.size.height), CGPoint(x: 0, y: g.size.height)]); p.closeSubpath() }
            } else {
                let d = max(0, hypot(g.size.width, g.size.height) * 1.1 * k)
                Circle().frame(width: d, height: d).position(x: g.size.width / 2, y: g.size.height / 2).blur(radius: max(0, 18 * t))
            }
        }.ignoresSafeArea()
    }
}

/// For pages that are added and removed.
struct EntranceModifier: ViewModifier, Animatable {
    let kind: Entrance
    /// 0 is in place, 1 is away.
    var t: Double
    var animatableData: Double { get { t } set { t = newValue } }
    func body(content: Content) -> some View {
        if Opening.has(kind) { content.mask { Opening(kind: kind, t: t) } } else { content.modifier(Moves(kind: kind, t: t)) }
    }
}

/// For the five main pages, which stay when they are out of sight and when the world changes. Their content ends, softly, below the status
/// bar and where the mini player and navigation begin, so nothing shows through those. An opening is part of the same mask.
struct PageEntrance: ViewModifier, Animatable {
    let kind: Entrance
    var t: Double
    /// Hard edges, for the world that has nothing soft.
    let hard: Bool
    var animatableData: Double { get { t } set { t = newValue } }
    func body(content: Content) -> some View {
        content.modifier(Moves(kind: kind, t: t)).opacity(max(0, min(1, 1 - t))).mask {
            if Opening.has(kind), t != 0 { edges.mask { Opening(kind: kind, t: t) } } else { edges }
        }
    }
    private var edges: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: hard ? 0 : 8)
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: hard ? 0 : 14)
        }.ignoresSafeArea(edges: .horizontal)
    }
}

extension World {
    func entrance(calm: Bool) -> AnyTransition { calm ? .opacity : .modifier(active: EntranceModifier(kind: motion.entrance, t: 1), identity: EntranceModifier(kind: motion.entrance, t: 0)) }
    func animation(calm: Bool) -> Animation { calm ? .easeInOut(duration: 0.2) : .spring(duration: motion.duration, bounce: motion.bounce) }
}
