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

/// Fades a page out and then keeps it ready beside the screen.
///
/// The system throws away the drawings of a page that is fully transparent and has to make all of them again when it returns, in the very
/// moment it should be moving. Out of sight but not transparent, they are kept and cost no drawing.
struct Parked: ViewModifier, Animatable {
    /// 0 is in place, 1 is away.
    var t: Double
    init(_ away: Bool) { t = away ? 1 : 0 }
    var animatableData: Double { get { t } set { t = newValue } }
    func body(content: Content) -> some View {
        let away = t >= 1 && !Lab.off.contains("park")
        content.opacity(away ? 1 : max(0, min(1, 1 - t))).modifier(Beside(away: away).ignoredByLayout())
    }
    private struct Beside: GeometryEffect {
        let away: Bool
        func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: away ? 20_000 : 0, y: 0)) }
    }
}

/// Knows when the screen was last touched, so that work nobody is waiting for does not get in the way of a finger.
@MainActor
final class Touches: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private static weak var watcher: Touches?
    private static var last = -Double.infinity, down = false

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
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) { Self.down = true }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent) { Self.left(); state = .failed }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent) { Self.left(); state = .failed }
    override func reset() { super.reset(); if Self.down { Self.left() } }
    private static func left() { down = false; last = CACurrentMediaTime() }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
}

/// How one page gives way to another in each world.
struct EntranceModifier: ViewModifier, Animatable {
    let kind: Entrance
    /// 0 is in place, 1 is away.
    var t: Double
    var animatableData: Double { get { t } set { t = newValue } }
    func body(content: Content) -> some View {
        // Never quite nothing: the system throws away the drawings of whatever is fully transparent.
        let k = max(1 - t, 0.002)
        switch kind {
        case .slide: content.offset(x: t * 420)
        case .pop: content.scaleEffect(0.6 + 0.4 * k, anchor: .bottom).opacity(min(1, k * 2))
        case .zoom: content.scaleEffect(1 + 0.18 * t).opacity(k)
        case .fade: content.opacity(k)
        case .rise: content.offset(y: t * 500).opacity(min(1, k * 1.6))
        case .drop: content.offset(y: -t * 620).rotationEffect(.degrees(t * -4))
        case .unfold: content.scaleEffect(x: 1, y: max(0.02, k), anchor: .top).opacity(min(1, k * 4))
        case .glitch: content.offset(x: t > 0 && t < 1 ? CGFloat((Int(t * 17) % 3) - 1) * 16 * t : 0).opacity(Int(t * 13) % 2 == 0 ? k : k * 0.5).saturation(1 + t * 3)
        case .wipe: content.mask { GeometryReader { g in Path { p in let w = (g.size.width + g.size.height * 0.5) * k; p.addLines([.zero, CGPoint(x: w, y: 0), CGPoint(x: w - g.size.height * 0.5, y: g.size.height), CGPoint(x: 0, y: g.size.height)]); p.closeSubpath() } }.ignoresSafeArea() }
        case .sweep: content.rotation3DEffect(.degrees(t * 72), axis: (0, 1, 0), anchor: .leading, perspective: 0.6).opacity(min(1, k * 2))
        case .drift: content.offset(x: t * 90, y: t * 130).rotationEffect(.degrees(t * 5)).opacity(k).blur(radius: t * 7)
        case .bloom: content.mask { GeometryReader { g in let d = hypot(g.size.width, g.size.height) * 1.1 * k; Circle().frame(width: d, height: d).position(x: g.size.width / 2, y: g.size.height / 2).blur(radius: 18 * t) }.ignoresSafeArea() }
        }
    }
}

extension World {
    func entrance(calm: Bool) -> AnyTransition { calm ? .opacity : .modifier(active: EntranceModifier(kind: motion.entrance, t: 1), identity: EntranceModifier(kind: motion.entrance, t: 0)) }
    func animation(calm: Bool) -> Animation { calm ? .easeInOut(duration: 0.2) : .spring(duration: motion.duration, bounce: motion.bounce) }
}
