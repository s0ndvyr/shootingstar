import AVKit
import StarDSP
import StarLibrary
import StarThemes
import SwiftUI

struct PlayerScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @Environment(\.calm) private var calm
    @Environment(\.dynamicTypeSize) private var type
    @State private var pull = 0.0

    private var order: PlayerOrder {
        switch app.settings.player { case .world: w.player.order; case .artFirst: .artFirst; case .titleFirst: .titleFirst; case .waveFirst: .waveFirst; case .controlsFirst: .controlsFirst }
    }

    var body: some View {
        GeometryReader { g in
            let tight = g.size.height < 700 || type.isAccessibilitySize
            ScrollView {
                VStack(spacing: tight ? 12 : 18) {
                    bar
                    if let t = app.player.current {
                        switch order {
                        case .artFirst: art(t, g.size, tight); title(t); wave(t); deck(t)
                        case .titleFirst: title(t); art(t, g.size, tight); wave(t); deck(t)
                        case .waveFirst: wave(t, tall: true); title(t); art(t, g.size, true); deck(t)
                        case .controlsFirst: title(t); transport; art(t, g.size, tight); wave(t); extras(t)
                        }
                    } else { EmptyState(.song, "Nothing playing", "Choose a song from your library.") }
                }
                .padding(.horizontal, 20).padding(.bottom, 16).frame(minHeight: g.size.height, alignment: .top)
            }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        }
        .background { if w.id == .vivid || w.id == .pulse, let t = app.player.current { PlayerBackdrop(track: t) } }
        .offset(y: pull)
        .simultaneousGesture(DragGesture(minimumDistance: 24).onChanged { d in if d.startLocation.y < 130, d.translation.height > 0 { pull = d.translation.height } }.onEnded { d in
            if pull > 110 { app.withWorldAnimation { app.playerShown = false } }
            withAnimation(.spring(duration: 0.3)) { pull = 0 }
        })
        .accessibilityAction(.escape) { close() }.accessibilityIdentifier("player")
    }
    private func close() { app.withWorldAnimation { app.playerShown = false } }

    private var bar: some View {
        HStack {
            GlyphButton(.close, "Close player", size: 40) { close() }.accessibilityIdentifier("player-close")
            Spacer()
            if app.player.comparison != nil { TextButton("End comparison", .compare) { app.player.endComparison() } } else { sleepLabel }
            Spacer()
            if let t = app.player.current {
                Menu {
                    TrackActions(tracks: [t])
                    Divider()
                    Picker("Player layout", selection: Bindable(app).settings.player) { ForEach(PlayerChoice.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.menu)
                    Picker("Visualizer", selection: Bindable(app).settings.visualizer) { Text("Theme’s own").tag(VisualizerKind?.none); ForEach(VisualizerKind.allCases) { Text($0.rawValue.capitalized).tag(Optional($0)) } }.pickerStyle(.menu)
                } label: { Icon(.more, size: 15).foregroundStyle(w.button.ink.color).frame(width: 40, height: 40).background { SurfaceView(w.button.figure, w.button.material) }.frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("More")
            }
        }.padding(.top, 4)
    }
    @ViewBuilder private var sleepLabel: some View {
        switch app.player.sleep {
        case .off: EmptyView()
        case .endOfSong: TextButton("After this song", .timer) { app.sheet = .sleep }
        case .at(let d): Button { app.sheet = .sleep } label: { HStack(spacing: 6) { Icon(.timer, size: 13); Text(d, style: .timer).voice(.numeral).fixedSize() }.inked() }.buttonStyle(.plain)
        }
    }

    // MARK: Artwork

    private func art(_ t: Track, _ s: CGSize, _ tight: Bool) -> some View {
        let edge = min(s.width * w.player.artSize, s.height * (tight ? 0.27 : 0.4))
        return ZStack {
            if app.settings.showVisualizer {
                VisualizerView(kind: app.settings.visualizer ?? w.visualizer, player: app.player).frame(width: min(s.width - 40, edge * 1.25), height: edge)
            } else {
                MovingArt(motion: calm ? .still : w.player.motion, playing: app.player.isPlaying, player: app.player) { ArtworkView(name: t.artwork, seed: t.title, glyph: t.source == .recording ? .mic : .song, look: .hero) }
                    .frame(width: edge, height: edge)
                if w.player.ring { ProgressRing().frame(width: edge + 30, height: edge + 30) }
            }
        }
        .frame(maxWidth: .infinity).offset(x: app.settings.showVisualizer ? 0 : s.width * w.player.artOffset)
        .frame(height: edge + (w.player.ring ? 32 : 10) + (w.frame.reflection && !app.settings.showVisualizer ? 14 : 0), alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { Haptics.tap(); withAnimation(.easeInOut(duration: 0.3)) { app.settings.showVisualizer.toggle() } }
        .gesture(DragGesture(minimumDistance: 30).onEnded { d in
            guard abs(d.translation.width) > abs(d.translation.height) * 1.5 else { return }
            if d.translation.width < -60 { app.player.next() } else if d.translation.width > 60 { app.player.previous() }
        })
        .accessibilityElement().accessibilityLabel(app.settings.showVisualizer ? "Visualizer" : "Artwork").accessibilityHint("Switches between artwork and visualizer").accessibilityAddTraits(.isButton)
        .accessibilityAction { app.settings.showVisualizer.toggle() }
    }

    private func title(_ t: Track) -> some View {
        HStack(spacing: 10) {
            if !w.player.leading { BareButton(.queue, "Queue") { app.sheet = .queue } }
            VStack(alignment: w.player.leading ? .leading : .center, spacing: 3) {
                Text(t.title).voice(.title, size: w.player.order == .titleFirst ? 30 : nil).inked().lineLimit(2).minimumScaleFactor(0.55)
                Text(t.album.isEmpty ? t.displayArtist : "\(t.displayArtist) — \(t.album)").voice(.body).inked(.soft).lineLimit(1)
                if !t.versionLabel.isEmpty { Text(t.versionLabel).voice(.caption).inked(.accent) }
            }.multilineTextAlignment(w.player.leading ? .leading : .center).frame(maxWidth: .infinity, alignment: w.player.leading ? .leading : .center)
            BareButton(t.isFavorite ? .favoriteFilled : .favorite, t.isFavorite ? "Remove favorite" : "Favorite", size: 22, active: t.isFavorite) { app.library.toggleFavorite([t.id]) }
        }
    }

    private func wave(_ t: Track, tall: Bool = false) -> some View {
        let p = app.player, line = w.wave.kind == .track && !tall
        return VStack(spacing: line ? 0 : 5) {
            WaveLoader(url: app.library.url(t)) { WaveScrubber(wave: $0, duration: p.duration, loop: p.loop, position: { p.position }, playing: p.isPlaying, line: line) { p.seek($0) } }.frame(height: tall ? 104 : line ? 34 : 62)
            PlayedTimes(player: p)
        }
    }

    // MARK: Controls

    @ViewBuilder private func deck(_ t: Track) -> some View {
        if w.player.deck { PanelView { VStack(spacing: 12) { transport; extras(t) } } } else { transport; extras(t) }
    }

    private var transport: some View {
        let p = app.player, strip = w.player.transport == .strip
        let rep: Glyph = p.repeatMode == .one ? .repeatOne : .repeatAll
        return HStack(spacing: strip ? 5 : 0) {
            Group {
                if strip {
                    GlyphButton(.shuffle, "Shuffle", size: 44, active: p.shuffle) { p.setShuffle(!p.shuffle) }
                    GlyphButton(.previous, "Previous", size: 54) { p.previous() }
                    GlyphButton(p.isPlaying ? .pause : .play, p.isPlaying ? "Pause" : "Play", role: .primary, size: 66) { p.toggle() }.accessibilityIdentifier("player-play")
                    GlyphButton(.next, "Next", size: 54) { p.next() }
                    GlyphButton(rep, repeatLabel, size: 44, active: p.repeatMode != .off) { cycleRepeat() }
                } else {
                    BareButton(.shuffle, "Shuffle", size: 19, active: p.shuffle) { p.setShuffle(!p.shuffle) }.opacity(p.shuffle ? 1 : 0.6).offset(y: lift(0))
                    skip(.previous, "Previous") { p.previous() }.offset(y: lift(1))
                    GlyphButton(p.isPlaying ? .pause : .play, p.isPlaying ? "Pause" : "Play", role: .primary, size: 78) { p.toggle() }.offset(y: lift(2)).accessibilityIdentifier("player-play")
                    skip(.next, "Next") { p.next() }.offset(y: lift(3))
                    BareButton(rep, repeatLabel, size: 19, active: p.repeatMode != .off) { cycleRepeat() }.opacity(p.repeatMode == .off ? 0.6 : 1).offset(y: lift(4))
                }
            }.frame(maxWidth: .infinity)
        }
        .environment(\.ground, w.player.deck ? .panel : .scene)
        .padding(.vertical, lift(0) != 0 || lift(1) != 0 ? 10 : 2)
    }
    @ViewBuilder private func skip(_ g: Glyph, _ l: String, _ f: @escaping () -> Void) -> some View {
        if w.player.transport == .plain { BareButton(g, l, size: 30, action: f) } else { GlyphButton(g, l, size: 54, action: f) }
    }
    private func lift(_ i: Int) -> Double {
        let u = Double(i) - 2
        return switch w.player.transport { case .row, .strip, .plain: 0; case .arc(let a): u * u / 4 * a - a * 0.35; case .stagger(let a): i % 2 == 0 ? a * 0.3 : -a * 0.4 }
    }
    private var repeatLabel: String { switch app.player.repeatMode { case .off: "Repeat off"; case .all: "Repeat all"; case .one: "Repeat one" } }
    private func cycleRepeat() { let p = app.player; p.repeatMode = p.repeatMode == .off ? .all : p.repeatMode == .all ? .one : .off }

    private func extras(_ t: Track) -> some View {
        HStack(spacing: 0) {
            extra(.eq, "Sound", on: !app.player.sound.profile.equalizer.isFlat && !app.player.sound.profile.bypassed) { jump(.sound) }
            extra(.speed, "Adjust", on: app.player.speed != 1 || app.player.cents != 0 || app.player.loop != nil) { jump(.adjust) }
            extra(.stems, "Stems", on: app.player.stemGains != nil) { jump(.stems) }
            extra(.timer, "Sleep timer", on: app.player.sleep != .off) { app.sheet = .sleep }
            RoutePicker(tint: w.ink(w.player.deck ? .panel : .scene)).frame(width: 44, height: 44).frame(maxWidth: .infinity).accessibilityLabel("AirPlay and speakers")
            extra(.notes, "Notes", on: false) { app.sheet = .notes(t.id) }
            if w.player.leading { extra(.queue, "Queue", on: false) { app.sheet = .queue } }
        }.environment(\.ground, w.player.deck ? .panel : .scene)
            // Scenery stays behind a haze where small controls sit on it.
            .background { if !w.player.deck, w.veil.a > 0 { Capsule().fill(RGBA(w.veil.r, w.veil.g, w.veil.b, 0.55).color).padding(.vertical, -4).blur(radius: 12).accessibilityHidden(true) } }
    }
    private func extra(_ g: Glyph, _ l: String, on: Bool, _ f: @escaping () -> Void) -> some View { BareButton(g, l, size: 18, active: on, action: f).opacity(on ? 1 : 0.8).frame(maxWidth: .infinity) }
    private func jump(_ t: StudioTab) { app.studioTab = t; app.withWorldAnimation { app.playerShown = false; app.section = .studio; app.stacks[.studio] = [] } }
}

/// Time passed and time left. Apart from the page, because it changes five times a second and the page is large.
private struct PlayedTimes: View {
    let player: Player
    var body: some View {
        let p = player
        HStack { Text(Format.time(p.clock)); Spacer(); if p.speed != 1 || p.cents != 0 { Text(String(format: "%.2f×", p.speed) + (p.cents == 0 ? "" : String(format: " %+.1f st", p.cents / 100))) }; Spacer(); Text("−" + Format.time(max(0, p.duration - p.clock))) }.voice(.numeral).inked(.soft).accessibilityHidden(true)
    }
}

/// Artwork that breathes, turns or floats while music plays, and comes to rest when it stops.
private struct MovingArt<Content: View>: View {
    let motion: ArtMotion, playing: Bool, player: Player
    @ViewBuilder var content: Content
    @State private var turned = 0.0
    @State private var since: Date?
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !playing || motion == .still || motion == .breathe)) { tl in
            let run = turned + (playing ? since.map { tl.date.timeIntervalSince($0) } ?? 0 : 0)
            switch motion {
            case .still: content
            case .breathe: content.scaleEffect(playing ? 1 : 0.84).animation(.spring(duration: 0.55, bounce: 0.28), value: playing)
            case .spin: content.rotationEffect(.degrees(run * 200 / 6.0))
            case .float: content.offset(y: sin(run * 1.1) * 6)
            case .sway: content.rotationEffect(.degrees(sin(run * 0.9) * 2.6), anchor: .top)
            case .pulse: content.scaleEffect(1 + 0.022 * sin(run * 2.2))
            }
        }
        .onChange(of: playing, initial: true) { if playing { since = Date() } else if let s = since { turned += Date().timeIntervalSince(s); since = nil } }
    }
}

private struct ProgressRing: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        let p = app.player, f = p.duration > 0 ? p.clock / p.duration : 0
        ZStack {
            Circle().stroke(w.palette.line.color, lineWidth: 2)
            Circle().trim(from: 0, to: f).stroke(w.slider.fill.style, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
            SurfaceView(w.slider.thumb, w.slider.thumbMaterial).frame(width: 16, height: 16).offset(y: -(1)).modifier(OnRing(f: f))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private struct OnRing: ViewModifier { let f: Double; func body(content: Content) -> some View { GeometryReader { g in let r = g.size.width / 2, a = f * 2 * .pi - .pi / 2; content.position(x: r + cos(a) * r, y: r + sin(a) * r) } } }
}

private struct RoutePicker: UIViewRepresentable {
    let tint: Color
    func makeUIView(context: Context) -> AVRoutePickerView { let v = AVRoutePickerView(); v.prioritizesVideoDevices = false; return v }
    func updateUIView(_ v: AVRoutePickerView, context: Context) { v.tintColor = UIColor(tint); v.activeTintColor = UIColor(tint) }
}

struct QueueSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        let p = app.player, up = Array(p.upcoming)
        List {
            if let t = p.current {
                SwiftUI.Section { row(t).listRowBackground(w.palette.accent.alpha(0.14).color) } header: { Text("Now Playing").voice(.caption).inked(.soft) }
            }
            SwiftUI.Section {
                if up.isEmpty { Text("Nothing after this song.").voice(.body).inked(.soft).listRowBackground(Color.clear) }
                ForEach(up) { e in
                    if let t = app.library.snapshot.track(e.track) {
                        Button { p.jump(to: e) } label: { row(t) }.buttonStyle(.plain).listRowBackground(w.panel.material.fill.average.alpha(0.55).color)
                            .swipeActions { Button("Remove", role: .destructive) { p.remove(e) } }.accessibilityAction(named: "Remove from queue") { p.remove(e) }
                    }
                }.onMove { p.moveUpcoming(from: $0, to: $1) }
            } header: { HStack { Text("Up Next").voice(.caption).inked(.soft); Spacer(); if !up.isEmpty { Button("Clear") { p.clearUpcoming() }.voice(.caption).inked(.accent).frame(minHeight: 44) } } }
        }
        .listStyle(.plain).scrollContentBackground(.hidden).environment(\.editMode, .constant(.active))
    }
    private func row(_ t: Track) -> some View {
        HStack(spacing: 11) { ArtworkView(name: t.artwork, seed: t.title, look: .row).frame(width: 40, height: 40); VStack(alignment: .leading) { Text(t.title).voice(.body).inked().lineLimit(1); Text(t.displayArtist).voice(.caption).inked(.soft).lineLimit(1) }; Spacer(); Text(Format.time(t.duration)).voice(.numeral).inked(.soft) }.contentShape(Rectangle())
    }
}
