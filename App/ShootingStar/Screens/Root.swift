import StarLibrary
import StarThemes
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var visited: Set<Section> = [.home]

    var body: some View {
        @Bindable var app = app
        let w = app.world, calm = reduceMotion || app.settings.calm
        ZStack {
            SceneView(world: w).id(w.id)
            w.veil.color.opacity(app.section == .home && app.path.isEmpty && !app.playerShown ? 0.5 : app.section == .worlds ? 0.7 : 1).ignoresSafeArea().allowsHitTesting(false)
            shell(w, calm)
                .modifier(Parked(app.playerShown)).allowsHitTesting(!app.playerShown).accessibilityHidden(app.playerShown)
            if app.playerShown { PlayerScreen().transition(w.entrance(calm: calm)).zIndex(2) }
            NoticeView().zIndex(3)
        }
        .environment(\.world, w).environment(\.calm, calm)
        .preferredColorScheme(Lab.off.contains("scheme") ? .dark : w.scheme).tint(w.palette.accent.color)
        .sheet(item: $app.sheet) { SheetView(sheet: $0).environment(\.world, w).environment(\.calm, calm).environment(app) }
        .sheet(isPresented: Bindable(app.importer).isPresented) { ImportSheet().environment(\.world, w).environment(\.calm, calm).environment(app) }
        .onOpenURL { app.receive($0) }
        .onChange(of: app.section) { visited.insert(app.section) }
        .onChange(of: phase) { if phase == .background { Task { await app.player.saveNow() } } }
    }

    @ViewBuilder private func shell(_ w: World, _ calm: Bool) -> some View {
        let pages = ZStack {
            ForEach(Section.allCases.filter { visited.contains($0) || $0 == app.section }) { s in
                let on = s == app.section
                SectionStack(section: s, active: on && !app.playerShown).modifier(HeldWorld(visible: on, turn: Section.allCases.firstIndex(of: s) ?? 0)).modifier(EntranceModifier(kind: calm ? .fade : w.motion.entrance, t: on ? 0 : 1)).modifier(Parked(!on))
                    .allowsHitTesting(on).accessibilityHidden(!on).zIndex(on ? 1 : 0)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            // Content ends below the status bar and where the mini player and navigation begin, so nothing shows through them.
            .mask { if Lab.off.contains("mask") { Rectangle().ignoresSafeArea() } else {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: w.id == .macintosh ? 0 : 8)
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: w.id == .macintosh ? 0 : 14)
                }.ignoresSafeArea(edges: .horizontal) }
            }
        // One structure for every place the navigation can be in. With a branch for each, a change of world threw all pages away.
        let place = w.nav.place, below = place != .top && place != .leading && place != .trailing
        HStack(spacing: 0) {
            VStack(spacing: 0) { if place == .leading, !Lab.off.contains("bars") { NavBar() } }.layoutPriority(1).zIndex(4)
            VStack(spacing: 0) {
                VStack(spacing: 0) { if place == .top, !Lab.off.contains("bars") { NavBar() } }.layoutPriority(1).zIndex(5)
                pages
                VStack(spacing: place == .floating ? 10 : 6) { if !Lab.off.contains("bars") { MiniPlayer(); if below { NavBar() } } }.layoutPriority(1).zIndex(4)
            }
            VStack(spacing: 0) { if place == .trailing, !Lab.off.contains("bars") { NavBar() } }.layoutPriority(1).zIndex(4)
        }
    }
}

extension AppModel {
    /// The folder on screen, so imports land where the listener is looking.
    var currentFolder: UUID? {
        if case .container(let id) = path.last, library.snapshot.container(id)?.kind == .folder { return id }
        return nil
    }
}

/// Gives a page all the room there is, or the room it had until it is free to change. Navigation differs in size from world to world, and
/// every page out of sight would be laid out again for it.
private struct HeldSize: Layout {
    let free: Bool
    func makeCache(subviews: Subviews) -> CGSize? { nil }
    func updateCache(_ c: inout CGSize?, subviews: Subviews) {}
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout CGSize?) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout CGSize?) {
        if free || cache == nil { cache = b.size }
        for s in subviews { s.place(at: b.origin, proposal: ProposedViewSize(cache ?? b.size)) }
    }
}

/// Keeps pages out of sight in the world they were last seen in until a change of world has played out and nobody is touching the screen,
/// then lets them follow one by one. Otherwise every page visited so far is built anew in the very frame the transition starts.
private struct HeldWorld: ViewModifier {
    let visible: Bool, turn: Int
    @Environment(\.world) private var w
    @State private var held: World?
    func body(content: Content) -> some View {
        let mine = visible ? w : held ?? w
        // What the system hands down for light and dark is set here too, or it would reach every page at once, and the visible one a second time.
        HeldSize(free: mine.id == w.id || Lab.off.contains("hold")) { content }.environment(\.world, mine).environment(\.colorScheme, mine.scheme).tint(mine.palette.accent.color)
            // A page in an old world will look different when it returns, so its drawings are let go.
            .opacity(mine.id == w.id ? 1 : 0)
            .onChange(of: visible) { held = w }
            .task(id: w.id) {
                if held != nil, !visible { await Touches.calm(1.2 + 0.4 * Double(turn)) }
                if !Task.isCancelled, !Lab.off.contains("follow") { held = w }
            }
    }
}

/// One destination and the pages opened from it. Pages underneath stay alive, so scroll positions survive.
private struct SectionStack: View {
    let section: Section, active: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @Environment(\.calm) private var calm
    @GestureState private var pull = 0.0

    var body: some View {
        let path = app.stacks[section] ?? []
        ZStack {
            root.environment(\.onScreen, active && path.isEmpty).modifier(Parked(!path.isEmpty)).allowsHitTesting(path.isEmpty).accessibilityHidden(!path.isEmpty)
            ForEach(Array(path.enumerated()), id: \.offset) { i, r in
                let top = i == path.count - 1
                RouteView(route: r).environment(\.onScreen, active && top).modifier(Parked(!top)).allowsHitTesting(top).accessibilityHidden(!top).offset(x: top ? pull : 0).transition(w.entrance(calm: calm)).zIndex(Double(i + 1))
            }
        }
        .overlay(alignment: .leading) {
            if !path.isEmpty {
                Color.clear.frame(width: 16).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 8).updating($pull) { d, s, _ in s = max(0, d.translation.width) }.onEnded { if $0.predictedEndTranslation.width > 130 { app.back() } })
                    .accessibilityHidden(true)
            }
        }
        .accessibilityAction(.escape) { if !path.isEmpty { app.back() } }
    }

    @ViewBuilder private var root: some View {
        switch section { case .home: HomeScreen(); case .library: LibraryScreen(); case .studio: StudioScreen(); case .record: RecordScreen(); case .worlds: WorldsScreen() }
    }
}

struct RouteView: View {
    let route: Route
    var body: some View {
        switch route {
        case .songs: TracksScreen(kind: .songs); case .singles: TracksScreen(kind: .singles); case .favorites: TracksScreen(kind: .favorites)
        case .added: TracksScreen(kind: .added); case .recordings: TracksScreen(kind: .recordings)
        case .albums: AlbumsScreen(); case .artists: ArtistsScreen(); case .album(let id): AlbumScreen(id: id); case .artist(let id): ArtistScreen(id: id)
        case .containers(let k): ContainersScreen(kind: k); case .container(let id): ContainerScreen(id: id)
        case .history: HistoryScreen(); case .search: SearchScreen(); case .stats: StatsScreen(); case .duplicates: DuplicatesScreen(); case .trash: TrashScreen()
        case .storage: StorageScreen(); case .settings: SettingsScreen(); case .about: AboutScreen()
        }
    }
}

/// Standard page: a title in the world's hand, actions, scrolling content.
struct Page<Actions: View, Content: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var actions: Actions
    @ViewBuilder var content: Content
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @Environment(\.dynamicTypeSize) private var type

    init(_ title: String, subtitle: String? = nil, @ViewBuilder actions: () -> Actions = { EmptyView() }, @ViewBuilder content: () -> Content) { self.title = title; self.subtitle = subtitle; self.actions = actions(); self.content = content() }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 8) {
                    if !app.path.isEmpty { GlyphButton(.back, "Back", size: 40) { app.back() } }
                    VStack(alignment: w.player.leading || app.path.isEmpty ? .leading : .leading, spacing: 1) {
                        Text(title).voice(app.path.isEmpty ? .hero : .title).inked().lineLimit(app.path.isEmpty && !type.isAccessibilitySize ? 1 : 2).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
                        if let subtitle { Text(subtitle).voice(.caption).inked(.soft) }
                    }
                    Spacer(minLength: 4)
                    actions
                }.padding(.top, 8)
                content
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
        .scrollIndicators(.automatic).scrollDismissesKeyboard(.interactively)
    }
}

/// Short messages and problems.
private struct NoticeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        ZStack {
            if app.problem != nil { Color.black.opacity(0.35).ignoresSafeArea().transition(.opacity).accessibilityHidden(true) }
            message
        }
    }
    private var message: some View {
        VStack {
            if let p = app.problem {
                PanelView("Something went wrong", glyph: .info, onClose: { app.problem = nil }) {
                    VStack(alignment: .leading, spacing: 10) { Text(p).voice(.body).inked(); TextButton("OK", role: .primary, wide: true) { app.problem = nil } }
                }.background { FigureShape(w.panel.figure).fill(w.palette.backdrop.color) }.padding(20).transition(.move(edge: .top).combined(with: .opacity)).accessibilityAddTraits(.isModal)
            } else if let n = app.notice {
                Text(n).voice(.label).inked().environment(\.ground, .panel).padding(.horizontal, 18).padding(.vertical, 12).background { SurfaceView(w.panel.figure.forText, w.panel.material) }.padding(.horizontal, 24).padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity)).onTapGesture { app.notice = nil }
                    .task(id: n) { AccessibilityNotification.Announcement(n).post(); try? await Task.sleep(for: .seconds(n.count > 60 ? 6 : 2.6)); if app.notice == n { app.notice = nil } }
            }
            Spacer()
        }.animation(.spring(duration: 0.35), value: app.problem).animation(.spring(duration: 0.35), value: app.notice)
    }
}

/// How far the song has come. Apart from the mini player, because it changes five times a second.
private struct PlayedLine: View {
    let player: Player
    @Environment(\.world) private var w
    var body: some View {
        let f = player.duration > 0 ? player.clock / player.duration : 0
        GeometryReader { g in Capsule().fill(w.slider.fill.style).frame(width: max(2, g.size.width * f), height: 2.5) }.accessibilityHidden(true)
    }
}

/// Always within reach while something is loaded.
struct MiniPlayer: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        if !Lab.off.contains("mini"), let t = app.player.current {
            let p = app.player
            HStack(spacing: 10) {
                Button { app.withWorldAnimation { app.playerShown = true } } label: {
                    HStack(spacing: 10) {
                        ArtworkView(name: t.artwork, seed: t.title, look: .row).frame(width: 42, height: 42)
                        VStack(alignment: .leading, spacing: 1) { Text(t.title).voice(.label).inked().lineLimit(1); Text(t.displayArtist).voice(.caption).inked(.soft).lineLimit(1) }
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Now playing: \(t.title) by \(t.displayArtist)").accessibilityHint("Opens the player").accessibilityIdentifier("mini-player")
                GlyphButton(p.isPlaying ? .pause : .play, p.isPlaying ? "Pause" : "Play", role: .primary, size: 40) { p.toggle() }
                BareButton(.next, "Next song") { p.next() }.disabled(!p.hasNext).opacity(p.hasNext ? 1 : 0.35)
            }
            .environment(\.ground, .panel)
            .padding(.leading, 10).padding(.trailing, 4).padding(.vertical, 6)
            .background {
                let f = w.panel.figure
                SurfaceView(f == .wave || f == .leaf ? .rounded(20) : { if case .rounded(let r) = f { return .rounded(min(r, 22)) }; if case .slant = f { return .slant(8) }; return f }(), w.panel.material)
            }
            .overlay(alignment: .bottom) { if !Lab.off.contains("mark") { PlayedLine(player: p).frame(height: 2.5).padding(.horizontal, 20).padding(.bottom, 1) } }
            .padding(.horizontal, 12)
            .gesture(DragGesture(minimumDistance: 20).onEnded { if $0.translation.height < -24 { app.withWorldAnimation { app.playerShown = true } } })
        }
    }
}
