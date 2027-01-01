import StarThemes
import SwiftUI

/// The world behind everything: a base painted once and a light layer that lives.
struct SceneView: View {
    let world: World
    @Environment(\.calm) private var calm
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            SceneBase(world: world)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm || phase != .active)) { t in
                Canvas { c, s in c.play(world.scene.liveOps(s.width, s.height, time: calm ? 3 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600))) }
            }
        }
        .ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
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
