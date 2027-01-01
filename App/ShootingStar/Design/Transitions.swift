import StarThemes
import SwiftUI

/// How one page gives way to another in each world.
struct EntranceModifier: ViewModifier, Animatable {
    let kind: Entrance
    /// 0 is in place, 1 is away.
    var t: Double
    var animatableData: Double { get { t } set { t = newValue } }
    func body(content: Content) -> some View {
        let k = 1 - t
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
