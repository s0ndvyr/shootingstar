import StarThemes
import SwiftUI

/// The world behind everything: a base painted once and a light layer that lives.
struct SceneView: View {
    let world: World
    @Environment(\.calm) private var calm
    @Environment(\.scenePhase) private var phase
    /// Scenery rests in Low Power Mode.
    @State private var saving = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// Set while frames come late. The scenery then asks for half as many, so that what the listener is doing comes first.
    @State private var behind = false
    @State private var pace = Pace()

    var body: some View {
        ZStack {
            SceneBase(world: world)
            if !Lab.off.contains("live") {
                TimelineView(.animation(minimumInterval: behind ? 1.0 / 15 : 1.0 / 30, paused: calm || saving || phase != .active)) { t in
                    Canvas(rendersAsynchronously: true) { c, s in c.play(world.scene.liveOps(s.width, s.height, time: calm ? 3 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600))) }
                        .onChange(of: t.date) { if !Lab.off.contains("pace") { let b = pace.behind(t.date.timeIntervalSinceReferenceDate, now: behind); if b != behind { behind = b } } }
                }
            }
        }
        .ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in saving = ProcessInfo.processInfo.isLowPowerModeEnabled }
    }
}

/// Tells from the gaps between pictures whether the app is keeping up.
@MainActor
final class Pace {
    private var last = 0.0, late = 0, until = 0.0
    /// Two late pictures in a row mean trouble, one may be chance. Calm again after a second without any.
    func behind(_ t: Double, now: Bool) -> Bool {
        let gap = t - last; last = t
        // A long pause is the app coming back, not the app being slow.
        guard gap < 2 else { late = 0; return now }
        if gap > (now ? 2.0 / 15 : 2.0 / 30) * 0.95 { late += 1; if late >= 2 || now { until = t + 1 } } else { late = 0 }
        return t < until
    }
}

/// Redrawn only when the world or the size changes.
struct SceneBase: View, Equatable {
    let world: World
    nonisolated static func == (a: Self, b: Self) -> Bool { a.world.id == b.world.id }
    var body: some View { Canvas(opaque: true) { c, s in c.play(world.scene.baseOps(s.width, s.height)) }.drawingGroup(opaque: true) }
}

/// A postcard of a world: the whole scene, scaled down.
struct ScenePostcard: View, Equatable {
    let world: World
    nonisolated static func == (a: Self, b: Self) -> Bool { a.world.id == b.world.id }
    var body: some View {
        Canvas(opaque: true, rendersAsynchronously: true) { c, s in
            let k = s.width / 393
            c.scaleBy(x: k, y: k)
            c.play(world.scene.baseOps(393, s.height / k)); c.play(world.scene.liveOps(393, s.height / k, time: 3))
        }.accessibilityHidden(true)
    }
}
