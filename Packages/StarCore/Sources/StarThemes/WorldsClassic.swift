// World definitions, part one. Short local names keep each world readable as a single picture.

func c(_ h: UInt32, _ a: Double = 1) -> RGBA { RGBA(h, a) }
func v(_ h: UInt32...) -> Paint { .linear(Paint.spread(h.map { RGBA($0) }), from: Point(0, 0), to: Point(0, 1)) }
func dg(_ h: UInt32...) -> Paint { .linear(Paint.spread(h.map { RGBA($0) }), from: Point(0, 0), to: Point(1, 1)) }
func hz(_ h: UInt32...) -> Paint { .linear(Paint.spread(h.map { RGBA($0) }), from: Point(0, 0), to: Point(1, 0)) }
/// A lit sphere: highlight up and to the left.
func orb(_ light: UInt32, _ mid: UInt32, _ dark: UInt32) -> Paint { .radial([Stop(0, RGBA(light)), Stop(0.5, RGBA(mid)), Stop(1, RGBA(dark))], center: Point(0.36, 0.28), radius: 0.85) }
/// The two-step banding of polished metal.
func metal(_ a: UInt32, _ b: UInt32, _ d: UInt32, _ e: UInt32) -> Paint { .linear([Stop(0, RGBA(a)), Stop(0.46, RGBA(b)), Stop(0.52, RGBA(d)), Stop(1, RGBA(e))], from: Point(0, 0), to: Point(0, 1)) }

extension World {
    public static let all: [World] = [
        frutigerAero, bliss, y2k, spatial, dreamcore, aurora, deepSpace, kawaii, abyss,
        solarpunk, aquatica, autumn, frostbite, wildwood,
        aeroGlass, retroTech, analog, macintosh,
        celestia, enchanted, cottagecore, surrealism, rococo, liminal,
    ]
    public static func named(_ id: WorldID, accent: Accent = .rose) -> World {
        switch id { case .studio: studio; case .vivid: vivid[accent]!; case .pulse: pulse; default: all.first { $0.id == id }! }
    }

    static let frutigerAero = World(
        id: .frutigerAero, name: "Frutiger Aero", tagline: "Bright skies, clear water, glossy futures", collection: .classic, dark: false,
        palette: Palette(backdrop: 0x7fd3f5, ink: 0x06355c, panelInk: 0x08365a, panelSoft: 0x2b5c7c, accent: 0x0a7f2e, accentInk: 0xffffff, second: 0x0479c4, line: c(0x0479c4, 0.25)),
        veil: c(0xd9f5ff, 0.45),
        type: Typography(display: Face("Quicksand", .rounded, weight: 700, scale: 1.02), body: Face(nil, .rounded, weight: 500), numeral: Face("Quicksand", .rounded, weight: 600)),
        panel: Panel(.rounded(24), Material(.linear([Stop(0, c(0xffffff, 0.92)), Stop(0.5, c(0xd8f4ff, 0.8)), Stop(1, c(0xbdf0e0, 0.82))], from: Point(0, 0), to: Point(0, 1)), edge: v(0xffffff, 0x8fd9f7), 1.5, gloss: .top(0.55), shadow: Shadow(c(0x035a94, 0.28), 14, y: 7))),
        button: Control(.circle, Material(orb(0xf2fdff, 0x66c9f2, 0x0b76b8), edge: .hex(0xffffff, 0.9), 1.5, gloss: .top(0.75), shadow: Shadow(c(0x03507f, 0.4), 7, y: 4)), ink: c(0x042f4e), press: .squash),
        primary: Control(.circle, Material(orb(0xe3ffb8, 0x58c322, 0x1c7d14), edge: .hex(0xffffff, 0.95), 2, gloss: .top(0.8), shadow: Shadow(c(0x1e6a12, 0.5), 12, y: 6)), ink: c(0x083808), press: .squash),
        tile: Control(.circle, Material(orb(0xffffff, 0x7bd6f7, 0x1487c8), edge: .hex(0xffffff), 1, gloss: .top(0.7)), ink: c(0x04324f)),
        frame: Frame(.rounded(22), border: v(0xffffff, 0xa9e4fb), 4, gloss: .top(0.38), shadow: Shadow(c(0x03507f, 0.35), 14, y: 8), reflection: true),
        nav: Navigation(.floating, .arc(10), labels: .selected, item: Control(.circle, Material(orb(0xffffff, 0xa5e3fa, 0x3ba9de), edge: .hex(0xffffff), 1.5, gloss: .top(0.75), shadow: Shadow(c(0x03507f, 0.35), 6, y: 4)), ink: c(0x0a4a72)), selected: Control(.circle, Material(orb(0xe3ffb8, 0x62cb2a, 0x1f8a17), edge: .hex(0xffffff), 2, gloss: .top(0.8), shadow: Shadow(c(0x1e6a12, 0.5), 10, y: 5)), ink: c(0x083808), press: .squash), size: 54),
        home: .shelves, card: .cover, row: .separate,
        player: PlayerLayout(.artFirst, art: 0.68, motion: .float),
        slider: SliderStyle(track: Material(v(0x7fbcd9, 0xd9f5ff), edge: .hex(0xffffff), 1), 12, fill: v(0xd6ff8a, 0x4fb51d), thumb: .circle, 28, Material(orb(0xffffff, 0x9fe0fa, 0x2795cf), edge: .hex(0xffffff), 1.5, gloss: .top(0.8), shadow: Shadow(c(0x03507f, 0.4), 4, y: 2))),
        wave: WaveStyle(.bars, played: v(0x3fb82a, 0x0a7f2e), rest: c(0x0479c4, 0.35), 4, gap: 2.5),
        eq: EQStyle(.lines, line: hz(0x0479c4, 0x22b14c), 4, fill: c(0x58c322, 0.28), handle: .circle, 28, Material(orb(0xffffff, 0x7be04a, 0x1c7d14), edge: .hex(0xffffff), 2, gloss: .top(0.8))),
        visualizer: .blobs, icons: IconStyle(weight: 600, filled: true, [.home: "sun.max.fill", .library: "drop.fill", .studio: "slider.horizontal.3", .record: "mic.fill", .worlds: "globe.americas.fill", .folder: "folder.fill", .playlist: "leaf.fill", .album: "opticaldisc.fill"]),
        motion: Motion(.pop, 0.5, bounce: 0.32))

    static let bliss = World(
        id: .bliss, name: "Windows XP Bliss", tagline: "A green hill, a blue sky, a fresh install", collection: .classic, dark: false,
        palette: Palette(backdrop: 0x8db6ef, ink: 0x06245e, panelInk: 0x111111, panelSoft: 0x4a4a3c, accent: 0x0a4fd0, accentInk: 0xffffff, second: 0x2c7a18, line: c(0xaca899)),
        veil: c(0xe6effc, 0.35),
        type: Typography(display: Face("Trebuchet MS", weight: 700), body: Face("Verdana", weight: 400, scale: 0.9), numeral: Face("Trebuchet MS", weight: 700)),
        panel: Panel(.rounded(8), Material(.hex(0xece9d8), edge: v(0x0a5be8, 0x0a3fc0), 3, shadow: Shadow(c(0x001a52, 0.4), 10, x: 2, y: 5)), title: .luna, padding: 12),
        button: Control(.rounded(5), Material(v(0xffffff, 0xf2efe2, 0xd9d3bd), edge: .hex(0x1a4a7c), 1, shadow: Shadow(c(0x000000, 0.18), 1, y: 1)), ink: c(0x0b2f6b), press: .sink),
        primary: Control(.rounded(9), Material(v(0x86d266, 0x3e9c2c, 0x2a7a1b), edge: v(0xc8f0b0, 0x1c5c10), 2, gloss: .top(0.35), shadow: Shadow(c(0x0c3806, 0.45), 5, y: 3)), ink: c(0xffffff), press: .sink),
        tile: Control(.rounded(7), Material(dg(0x7fb5ff, 0x2a62d8), edge: .hex(0xffffff, 0.8), 1, gloss: .top(0.4), shadow: Shadow(c(0x001a52, 0.35), 3, y: 2)), ink: c(0xffffff)),
        frame: Frame(.rounded(4), border: .hex(0xffffff), 5, shadow: Shadow(c(0x001a52, 0.4), 6, x: 1, y: 3), ornament: .window),
        nav: Navigation(.docked, .row, labels: .selected, bar: Panel(.rect, Material(v(0x3f8cf3, 0x245edb, 0x1c48b8), edge: .hex(0x0c2f8a), 1, gloss: .edge(0.5)), padding: 0), item: Control(.rounded(4), Material(v(0x4b93f5, 0x2f6de0), edge: .hex(0x1a45ac), 1), ink: c(0xffffff)), selected: Control(.rounded(4), Material(v(0x1b46ad, 0x2a5fd2), edge: .hex(0x0c2f8a), 1), ink: c(0xffffff), press: .sink), special: .startMenu, size: 40),
        home: .windows, card: .captioned, row: .divided,
        player: PlayerLayout(.titleFirst, art: 0.58, leading: true, deck: true),
        slider: SliderStyle(track: Material(v(0xb7b3a2, 0xffffff), edge: .hex(0x9a9786), 1), 5, .rounded(2), fill: .hex(0x3fae2a), thumb: .plaque(3), 22, Material(v(0xffffff, 0xdcd8c6), edge: v(0x3fae2a, 0x7f7c6d), 1.5, shadow: Shadow(c(0x000000, 0.3), 2, y: 1))),
        wave: WaveStyle(.filled, played: v(0x3f8cf3, 0x1c48b8), rest: c(0x8c9ab4, 0.7), 1),
        eq: EQStyle(.lines, line: .hex(0x0a4fd0), 2.5, fill: c(0x3f8cf3, 0.25), handle: .rounded(3), 20, Material(v(0xffffff, 0xd9d3bd), edge: .hex(0x1a4a7c), 1.5)),
        visualizer: .bars, icons: IconStyle(weight: 600, filled: true, multicolor: true, [.home: "house.fill", .library: "folder.fill", .studio: "slider.horizontal.3", .record: "mic.fill", .worlds: "paintpalette.fill", .project: "archivebox.fill"]),
        motion: Motion(.unfold, 0.28, bounce: 0))

    static let y2k = World(
        id: .y2kCyber, name: "Y2K Cyber", tagline: "Liquid chrome and holographic tomorrow", collection: .classic, dark: false,
        palette: Palette(backdrop: 0xc4c9e4, ink: 0x1a1d4a, panelInk: 0x191b45, panelSoft: 0x474b7c, accent: 0x5a1fd1, accentInk: 0xffffff, second: 0xb0107f, line: c(0x5a63a8, 0.4)),
        veil: c(0xe9ebfa, 0.35),
        type: Typography(display: Face("Orbitron", weight: 800, scale: 0.88, tracking: 0.5, .upper), body: Face("Chakra Petch", weight: 600), numeral: Face("Orbitron", weight: 600, scale: 0.92)),
        panel: Panel(.chamfer(16), Material(.linear([Stop(0, c(0xffffff, 0.95)), Stop(0.4, c(0xd6daf0, 0.92)), Stop(0.6, c(0xeedff8, 0.92)), Stop(1, c(0xc3d9f0, 0.94))], from: Point(0, 0), to: Point(1, 1)), edge: metal(0xffffff, 0x8f99c4, 0x39406f, 0xdfe5ff), 2.5, gloss: .diagonal(0.45), shadow: Shadow(c(0x2b3270, 0.35), 12, y: 6)), title: .led),
        button: Control(.octagon, Material(metal(0xffffff, 0xb4bddb, 0x7681ad, 0xeaeeff), edge: .hex(0x5a6498), 1.5, shadow: Shadow(c(0x2b3270, 0.4), 6, y: 3)), ink: c(0x1a1d4a), press: .tilt),
        primary: Control(.circle, Material(.linear([Stop(0, c(0xf07fe0)), Stop(0.35, c(0x8a48f5)), Stop(0.65, c(0x3c46d8)), Stop(1, c(0x3cc8e6))], from: Point(0, 0), to: Point(1, 1)), edge: metal(0xffffff, 0xaab4d8, 0x3e4778, 0xf0f3ff), 5, gloss: .top(0.6), shadow: Shadow(c(0x5a1fd1, 0.5), 12, y: 5)), ink: c(0xffffff), press: .tilt),
        tile: Control(.hexagon, Material(metal(0xffffff, 0xb9c1de, 0x7d88b4, 0xe7ebff), edge: .hex(0x5a6498), 1), ink: c(0x2a2d6a)),
        frame: Frame(.chamfer(18), border: metal(0xffffff, 0x9aa5ce, 0x454d80, 0xf2f5ff), 7, gloss: .diagonal(0.5), shadow: Shadow(c(0x2b3270, 0.45), 14, y: 8), ornament: .disc),
        nav: Navigation(.docked, .row, labels: .selected, bar: Panel(.wave, Material(metal(0xfafbff, 0xb4bddb, 0x8590bb, 0xdfe4fb), edge: .hex(0xffffff), 1.5, shadow: Shadow(c(0x2b3270, 0.4), 10, y: -3)), padding: 6), selected: Control(.slant(12), Material(hz(0xb0107f, 0x5a1fd1, 0x1f5fd0), edge: .hex(0xffffff, 0.9), 1.5, gloss: .top(0.45), shadow: Shadow(c(0x5a1fd1, 0.5), 8)), ink: c(0xffffff), press: .tilt), size: 46),
        home: .console, card: .panel, row: .separate,
        player: PlayerLayout(.artFirst, art: 0.64, motion: .float, transport: .arc(18), ring: true),
        slider: SliderStyle(track: Material(v(0x4a5284, 0xaeb7da), edge: .hex(0xffffff), 1), 8, .slant(5), fill: hz(0x3ce5ff, 0xd24cf0), thumb: .slant(6), 26, Material(metal(0xffffff, 0xaab4d8, 0x5a6498, 0xf0f3ff), edge: .hex(0x39406f), 1)),
        wave: WaveStyle(.needles, played: v(0x1f5fd0, 0xb0107f), rest: c(0x5a63a8, 0.4), 2, gap: 2),
        eq: EQStyle(.scope, line: hz(0x1f5fd0, 0x5a1fd1, 0xd11f97), 3.5, fill: c(0x9a5cff, 0.25), handle: .diamond, 26, Material(metal(0xffffff, 0xaab4d8, 0x5a6498, 0xf0f3ff), edge: .hex(0x5a1fd1), 2), glow: true),
        visualizer: .radial, icons: IconStyle(weight: 700, [.home: "circle.hexagongrid", .library: "opticaldisc", .studio: "dial.medium", .record: "dot.radiowaves.left.and.right", .worlds: "globe", .playlist: "bolt", .folder: "externaldrive"]),
        motion: Motion(.sweep, 0.42, bounce: 0.05))

    static let spatial = World(
        id: .spatialGlass, name: "Spatial Glass", tagline: "Weightless panes in a quiet room", collection: .classic, dark: true,
        palette: Palette(backdrop: 0x4f536b, ink: 0xffffff, panelInk: 0xffffff, panelSoft: 0xdfe3ee, accent: 0xffffff, accentInk: 0x23273a, second: 0xffdcb8, line: c(0xffffff, 0.22)),
        veil: c(0x1f2335, 0.3),
        type: Typography(display: Face(nil, .standard, weight: 700, tracking: -0.4), body: Face(nil, .standard, weight: 500), numeral: Face(nil, .rounded, weight: 600)),
        panel: Panel(.rounded(32), Material(.linear([Stop(0, c(0x6a708c, 0.55)), Stop(1, c(0x3b405a, 0.6))], from: Point(0, 0), to: Point(1, 1)), blur: true, edge: .linear([Stop(0, c(0xffffff, 0.7)), Stop(0.4, c(0xffffff, 0.12)), Stop(1, c(0xffffff, 0.35))], from: Point(0, 0), to: Point(1, 1)), 1.2, gloss: .edge(0.35), shadow: Shadow(c(0x05070f, 0.45), 26, y: 16)), padding: 16),
        button: Control(.circle, Material(.hex(0xffffff, 0.18), blur: true, edge: .linear([Stop(0, c(0xffffff, 0.75)), Stop(1, c(0xffffff, 0.15))], from: Point(0, 0), to: Point(1, 1)), 1, shadow: Shadow(c(0x05070f, 0.3), 10, y: 5)), ink: c(0xffffff), press: .squash),
        primary: Control(.circle, Material(.hex(0xffffff, 0.94), edge: .hex(0xffffff), 1, shadow: Shadow(c(0x05070f, 0.45), 18, y: 10)), ink: c(0x23273a), press: .squash),
        tile: Control(.rounded(15), Material(.hex(0xffffff, 0.2), blur: true, edge: .hex(0xffffff, 0.35), 1), ink: c(0xffffff)),
        frame: Frame(.rounded(28), border: .linear([Stop(0, c(0xffffff, 0.8)), Stop(0.5, c(0xffffff, 0.1)), Stop(1, c(0xffffff, 0.4))], from: Point(0, 0), to: Point(1, 1)), 1.2, gloss: .diagonal(0.12), shadow: Shadow(c(0x05070f, 0.55), 30, y: 20)),
        nav: Navigation(.floating, .row, labels: .selected, bar: Panel(.capsule, Material(.hex(0x5b617c, 0.5), blur: true, edge: .linear([Stop(0, c(0xffffff, 0.7)), Stop(1, c(0xffffff, 0.2))], from: Point(0, 0), to: Point(1, 1)), 1, shadow: Shadow(c(0x05070f, 0.5), 24, y: 14)), padding: 7), selected: Control(.capsule, Material(.hex(0xffffff, 0.94)), ink: c(0x23273a), press: .squash), size: 48),
        home: .bento, card: .cover, row: .divided,
        player: PlayerLayout(.artFirst, art: 0.76, motion: .float, deck: true),
        slider: SliderStyle(track: Material(.hex(0xffffff, 0.24)), 14, fill: .hex(0xffffff, 0.92), thumb: .circle, 22, Material(.hex(0xffffff), shadow: Shadow(c(0x05070f, 0.4), 5, y: 2))),
        wave: WaveStyle(.bars, played: .hex(0xffffff), rest: c(0xffffff, 0.34), 3.5, gap: 3),
        eq: EQStyle(.dots, line: .hex(0xffffff), 3.5, fill: c(0xffffff, 0.16), handle: .circle, 30, Material(.hex(0xffffff, 0.92), edge: .hex(0xffffff), 1, shadow: Shadow(c(0x05070f, 0.5), 8, y: 4))),
        visualizer: .ripples, icons: IconStyle(weight: 500, filled: true, [.home: "square.stack.3d.down.right.fill", .library: "square.stack.fill", .studio: "cube.transparent.fill", .record: "mic.fill", .worlds: "visionpro.fill"]),
        motion: Motion(.zoom, 0.55, bounce: 0.18))

    static let dreamcore = World(
        id: .dreamcore, name: "Dreamcore", tagline: "You have been here before, asleep", collection: .classic, dark: false,
        palette: Palette(backdrop: 0xe6cdea, ink: 0x3b2763, panelInk: 0x3b2763, panelSoft: 0x67538c, accent: 0x7a3fb8, accentInk: 0xffffff, second: 0xb53f79, line: c(0x8a6fc0, 0.3)),
        veil: c(0xfbeff6, 0.6),
        type: Typography(display: Face("Didot", .serif, weight: 400, scale: 1.1, tracking: 1.2, .lower), body: Face("Palatino", .serif, weight: 400, scale: 1.02), numeral: Face("Didot", .serif, weight: 400, scale: 1.05)),
        panel: Panel(.rounded(38), Material(.linear([Stop(0, c(0xffffff, 0.86)), Stop(0.5, c(0xfbe6f1, 0.8)), Stop(1, c(0xe2dcfb, 0.84))], from: Point(0, 0), to: Point(0.4, 1)), edge: .hex(0xffffff, 0.9), 1, shadow: Shadow(c(0xc58bd6, 0.5), 26, y: 12)), padding: 18),
        button: Control(.blob(2), Material(.linear([Stop(0, c(0xffffff)), Stop(1, c(0xf0d3ea))], from: Point(0, 0), to: Point(0, 1)), shadow: Shadow(c(0xb787cf, 0.55), 12, y: 7)), ink: c(0x4a2f78), press: .ripple),
        primary: Control(.blob(5), Material(.radial([Stop(0, c(0xfff6d6)), Stop(0.5, c(0xffbcd7)), Stop(1, c(0xa98bf0))], center: Point(0.4, 0.3), radius: 0.85), shadow: Shadow(c(0xa98bf0, 0.7), 20, y: 10)), ink: c(0x3b2763), press: .ripple),
        tile: Control(.cloud, Material(.hex(0xffffff, 0.96), shadow: Shadow(c(0xb787cf, 0.45), 8, y: 4)), ink: c(0x7a3fb8)),
        frame: Frame(.arch, border: .hex(0xffffff, 0.95), 5, shadow: Shadow(c(0xa57fc9, 0.6), 22, x: 8, y: 18), tilt: 1.5),
        nav: Navigation(.floating, .stagger(13), labels: .selected, item: Control(.cloud, Material(.hex(0xffffff, 0.94), shadow: Shadow(c(0xb787cf, 0.5), 9, y: 5)), ink: c(0x7a5fa8)), selected: Control(.blob(3), Material(.radial([Stop(0, c(0xfff6d6)), Stop(0.55, c(0xffbcd7)), Stop(1, c(0xb79bf5))], center: Point(0.4, 0.3), radius: 0.85), shadow: Shadow(c(0xa98bf0, 0.7), 14, y: 7)), ink: c(0x3b2763), press: .ripple), size: 54),
        home: .scatter, card: .bare, row: .open,
        player: PlayerLayout(.titleFirst, art: 0.62, offset: 0.08, leading: true, motion: .sway, transport: .stagger(16)),
        slider: SliderStyle(track: Material(.hex(0xffffff, 0.8), shadow: Shadow(c(0xb787cf, 0.4), 4)), 6, fill: hz(0xffbcd7, 0xa98bf0), thumb: .blob(4), 28, Material(.radial([Stop(0, c(0xffffff)), Stop(1, c(0xe7c8f0))], center: Point(0.4, 0.3), radius: 0.8), shadow: Shadow(c(0xa57fc9, 0.6), 7, y: 4))),
        wave: WaveStyle(.ribbon, played: hz(0xd95f9c, 0x7a3fb8), rest: c(0x9a7fc8, 0.35), 2),
        eq: EQStyle(.none, line: hz(0xe77fb0, 0x8f6be0), 5, fill: c(0xffbcd7, 0.4), handle: .blob(1), 30, Material(.radial([Stop(0, c(0xffffff)), Stop(1, c(0xffc9e0))], center: Point(0.4, 0.3), radius: 0.8), shadow: Shadow(c(0xa57fc9, 0.6), 8, y: 5))),
        visualizer: .ribbons, icons: IconStyle(weight: 300, [.home: "door.left.hand.open", .library: "moon", .studio: "eye", .record: "mouth", .worlds: "cloud", .playlist: "stairs", .folder: "door.left.hand.closed"]),
        motion: Motion(.drift, 0.9, bounce: 0.12))

    static let aurora = World(
        id: .aurora, name: "Aurora", tagline: "Green fire over a frozen lake", collection: .classic, dark: true,
        palette: Palette(backdrop: 0x071f38, ink: 0xe9fff8, panelInk: 0xe9fff8, panelSoft: 0xa9cfd0, accent: 0x5dffc0, accentInk: 0x03241f, second: 0xb9a2ff, line: c(0x5dffc0, 0.2)),
        veil: c(0x020a18, 0.42),
        type: Typography(display: Face("Avenir Next", weight: 300, scale: 1.12, tracking: 0.8), body: Face("Avenir Next", weight: 500), numeral: Face("Avenir Next", weight: 400)),
        panel: Panel(.rounded(20), Material(.linear([Stop(0, c(0x0c2f45, 0.82)), Stop(1, c(0x091b35, 0.88))], from: Point(0, 0), to: Point(1, 1)), edge: .linear([Stop(0, c(0x5dffc0, 0.8)), Stop(0.5, c(0x3aa8c9, 0.2)), Stop(1, c(0x9a7bff, 0.7))], from: Point(0, 0), to: Point(1, 1)), 1.2, shadow: Shadow(c(0x26d6a4, 0.25), 18))),
        button: Control(.circle, Material(.hex(0x0b2a3f, 0.85), edge: .linear([Stop(0, c(0x5dffc0)), Stop(1, c(0x7a5cff))], from: Point(0, 0), to: Point(1, 1)), 1.5, shadow: Shadow(c(0x26d6a4, 0.35), 9)), ink: c(0xd8fff2), press: .glow),
        primary: Control(.circle, Material(.linear([Stop(0, c(0xb4ffdf)), Stop(0.5, c(0x3fe6b6)), Stop(1, c(0x6f7bff))], from: Point(0, 0), to: Point(0.8, 1)), shadow: Shadow(c(0x4dffc3, 0.75), 24)), ink: c(0x03241f), press: .glow),
        tile: Control(.circle, Material(.radial([Stop(0, c(0x2b9f92, 0.9)), Stop(1, c(0x0c2f45, 0.9))], center: Point(0.5, 0.2), radius: 0.9), edge: .hex(0x5dffc0, 0.5), 1), ink: c(0xd8fff2)),
        frame: Frame(.rounded(18), border: .linear([Stop(0, c(0x5dffc0)), Stop(0.5, c(0x2fb8d6, 0.3)), Stop(1, c(0x9a7bff))], from: Point(0, 0), to: Point(1, 1)), 1.5, shadow: Shadow(c(0x3dffb0, 0.55), 30), reflection: true),
        nav: Navigation(.docked, .row, labels: .always, bar: Panel(.rect, Material(.linear([Stop(0, c(0x04142a, 0)), Stop(0.35, c(0x04142a, 0.86)), Stop(1, c(0x020a18, 0.98))], from: Point(0, 0), to: Point(0, 1))), padding: 10), selected: Control(.oval, Material(.radial([Stop(0, c(0x5dffc0, 0.55)), Stop(1, c(0x5dffc0, 0))], center: Point(0.5, 0.5), radius: 0.6)), ink: c(0x8dffd6), press: .glow), size: 46),
        home: .shelves, card: .cover, row: .divided,
        player: PlayerLayout(.artFirst, art: 0.7, motion: .pulse),
        slider: SliderStyle(track: Material(.hex(0xffffff, 0.14)), 4, fill: hz(0x5dffc0, 0x7a8bff), thumb: .circle, 20, Material(.radial([Stop(0, c(0xffffff)), Stop(0.5, c(0x9dffe0)), Stop(1, c(0x3fe6b6))], center: Point(0.5, 0.5), radius: 0.6), shadow: Shadow(c(0x5dffc0, 0.9), 10))),
        wave: WaveStyle(.mirrored, played: v(0xb9a2ff, 0x5dffc0), rest: c(0x8fd6cf, 0.28), 2.5, gap: 2.5, glow: true),
        eq: EQStyle(.lines, line: hz(0x5dffc0, 0x4fd6ff, 0xb08cff), 3, fill: c(0x5dffc0, 0.2), handle: .circle, 24, Material(.radial([Stop(0, c(0xffffff)), Stop(1, c(0x5dffc0))], center: Point(0.5, 0.5), radius: 0.6), shadow: Shadow(c(0x5dffc0, 0.9), 12)), glow: true),
        visualizer: .ribbons, icons: IconStyle(weight: 300, [.home: "mountain.2", .library: "square.stack", .studio: "water.waves", .record: "mic", .worlds: "moon.stars", .folder: "tent", .playlist: "sparkles"]),
        motion: Motion(.fade, 0.7, bounce: 0))

    static let deepSpace = World(
        id: .deepSpace, name: "Deep Space", tagline: "Albums in orbit, silence between them", collection: .classic, dark: true,
        palette: Palette(backdrop: 0x0e0c26, ink: 0xf1edff, panelInk: 0xf1edff, panelSoft: 0xb5aedb, accent: 0xffb98a, accentInk: 0x2a1022, second: 0x9fc4ff, line: c(0xa9b6ff, 0.2)),
        veil: c(0x05040f, 0.35),
        type: Typography(display: Face("Futura", weight: 500, tracking: 2.4, .upper), body: Face("Avenir Next", weight: 500), numeral: Face("Futura", weight: 500, tracking: 1)),
        panel: Panel(.rounded(26), Material(.linear([Stop(0, c(0x1d1846, 0.84)), Stop(1, c(0x0b0920, 0.9))], from: Point(0, 0), to: Point(0, 1)), edge: .linear([Stop(0, c(0xa9b6ff, 0.5)), Stop(1, c(0xffb98a, 0.18))], from: Point(0, 0), to: Point(1, 1)), 0.8, shadow: Shadow(c(0x000000, 0.6), 18, y: 8))),
        button: Control(.circle, Material(.radial([Stop(0, c(0x4a4490)), Stop(0.7, c(0x1a1540)), Stop(1, c(0x0b0920))], center: Point(0.34, 0.28), radius: 0.85), edge: .hex(0xa9b6ff, 0.4), 0.8, shadow: Shadow(c(0x6c5cff, 0.4), 9)), ink: c(0xe6e0ff), press: .glow),
        primary: Control(.circle, Material(.linear([Stop(0, c(0xffe2b8)), Stop(0.3, c(0xf0a078)), Stop(0.6, c(0xb35f9a)), Stop(1, c(0x3b2a86))], from: Point(0.1, 0), to: Point(0.8, 1)), shadow: Shadow(c(0xff9f7a, 0.6), 22)), ink: c(0x22091c), press: .glow),
        tile: Control(.circle, Material(.radial([Stop(0, c(0x9fc4ff)), Stop(0.55, c(0x4358b0)), Stop(1, c(0x10123a))], center: Point(0.34, 0.28), radius: 0.85), shadow: Shadow(c(0x7c9cff, 0.5), 8)), ink: c(0xffffff)),
        frame: Frame(.circle, border: .hex(0xffffff, 0.16), 1, gloss: .none, shadow: Shadow(c(0x8a78ff, 0.65), 30), ornament: .ring),
        nav: Navigation(.floating, .orbit, labels: .selected, item: Control(.circle, Material(.radial([Stop(0, c(0x6f6ac0)), Stop(0.6, c(0x28235e)), Stop(1, c(0x0b0920))], center: Point(0.34, 0.28), radius: 0.85), edge: .hex(0xa9b6ff, 0.35), 0.8), ink: c(0xd9d3ff)), selected: Control(.circle, Material(.linear([Stop(0, c(0xffe2b8)), Stop(0.4, c(0xf0a078)), Stop(1, c(0x7a3f8f))], from: Point(0.1, 0), to: Point(0.8, 1)), shadow: Shadow(c(0xff9f7a, 0.7), 16)), ink: c(0x22091c), press: .glow), size: 46),
        home: .orbit, card: .bare, row: .open,
        player: PlayerLayout(.artFirst, art: 0.66, motion: .spin, transport: .arc(24), ring: true),
        slider: SliderStyle(track: Material(.hex(0xa9b6ff, 0.28)), 1.5, fill: hz(0x9fc4ff, 0xffb98a), thumb: .circle, 20, Material(.radial([Stop(0, c(0xffe9cf)), Stop(0.5, c(0xf0a078)), Stop(1, c(0x5a2f6f))], center: Point(0.34, 0.28), radius: 0.85), shadow: Shadow(c(0xffb98a, 0.8), 9))),
        wave: WaveStyle(.dots, played: hz(0x9fc4ff, 0xffb98a), rest: c(0xa9b6ff, 0.35), 2.6, gap: 2.4, glow: true),
        eq: EQStyle(.rings, line: hz(0x9fc4ff, 0xffb98a), 1.8, fill: c(0x7f6cff, 0.18), handle: .circle, 22, Material(.radial([Stop(0, c(0xffffff)), Stop(0.4, c(0xffd6b0)), Stop(1, c(0xb35f9a))], center: Point(0.34, 0.28), radius: 0.85), shadow: Shadow(c(0xffb98a, 0.9), 12)), glow: true),
        visualizer: .constellation, icons: IconStyle(weight: 400, [.home: "moon.stars.fill", .library: "circle.hexagongrid.fill", .studio: "dot.radiowaves.left.and.right", .record: "antenna.radiowaves.left.and.right", .worlds: "globe.europe.africa.fill", .playlist: "sparkles", .folder: "circle.grid.cross", .album: "circle.circle"]),
        motion: Motion(.zoom, 0.7, bounce: 0))

    static let kawaii = World(
        id: .kawaii, name: "Kawaii", tagline: "Everything has a face and it likes you", collection: .classic, dark: false,
        palette: Palette(backdrop: 0xf1d7f0, ink: 0x5f3357, panelInk: 0x5f3357, panelSoft: 0x85597c, accent: 0xc42f70, accentInk: 0xffffff, second: 0x5b5fc7, line: c(0xffb3c7, 0.7)),
        veil: c(0xfff3f9, 0.35),
        type: Typography(display: Face("Fredoka", .rounded, weight: 600, scale: 1.08), body: Face("Fredoka", .rounded, weight: 400, scale: 1.03), numeral: Face("Fredoka", .rounded, weight: 600)),
        panel: Panel(.rounded(30), Material(.hex(0xffffff, 0.95), edge: .hex(0xffb9d2), 4, shadow: Shadow(c(0xff8fb5, 0.45), 0, y: 6)), title: .ribbon, padding: 16),
        button: Control(.flower(7), Material(v(0xfff6fb, 0xffdcec), edge: .hex(0xff9dbf), 3, shadow: Shadow(c(0xff8fb5, 0.6), 0, y: 4)), ink: c(0xb02a66), press: .squash),
        primary: Control(.heart, Material(v(0xff86b3, 0xd83a7d), edge: .hex(0xffffff), 4, gloss: .top(0.3), shadow: Shadow(c(0xd13f78, 0.5), 0, y: 6)), ink: c(0xffffff), press: .squash),
        tile: Control(.scallop(9), Material(v(0xd9ceff, 0xb7a6f5), edge: .hex(0xffffff), 3, shadow: Shadow(c(0x9a87e0, 0.5), 0, y: 3)), ink: c(0x3f2f86)),
        frame: Frame(.rounded(28), border: .hex(0xffffff), 7, shadow: Shadow(c(0xff8fb5, 0.6), 0, y: 7), ornament: .flowers, tilt: 2.5),
        nav: Navigation(.floating, .row, labels: .always, bar: Panel(.rounded(32), Material(.hex(0xffffff, 0.96), edge: .hex(0xffb9d2), 4, shadow: Shadow(c(0xff8fb5, 0.5), 0, y: 6)), padding: 8), selected: Control(.heart, Material(v(0xffc4da, 0xff9dbf)), ink: c(0xa0245a), press: .squash), size: 50),
        home: .bento, card: .panel, row: .separate,
        player: PlayerLayout(.artFirst, art: 0.62, motion: .sway, transport: .arc(-14)),
        slider: SliderStyle(track: Material(.hex(0xffe0ec), edge: .hex(0xffb9d2), 2), 14, fill: hz(0xffb3c7, 0xff7fae), thumb: .heart, 34, Material(v(0xff8db8, 0xe84c8b), edge: .hex(0xffffff), 2.5)),
        wave: WaveStyle(.petals, played: .hex(0xe0558f), rest: c(0xd9b7e6), 6, gap: 3),
        eq: EQStyle(.dots, line: hz(0xff7fae, 0x9a87f0), 5, fill: c(0xffb3c7, 0.45), handle: .heart, 34, Material(v(0xff9ac0, 0xe84c8b), edge: .hex(0xffffff), 3)),
        visualizer: .blobs, icons: IconStyle(weight: 700, filled: true, [.home: "house.fill", .library: "teddybear.fill", .studio: "wand.and.stars", .record: "mic.fill", .worlds: "rainbow", .playlist: "birthday.cake.fill", .folder: "gift.fill", .album: "star.fill", .artist: "face.smiling.inverse"]),
        motion: Motion(.pop, 0.5, bounce: 0.45))

    static let abyss = World(
        id: .abyss, name: "Abyss", tagline: "Where the only light is alive", collection: .classic, dark: true,
        palette: Palette(backdrop: 0x04172c, ink: 0xd9fbff, panelInk: 0xd9fbff, panelSoft: 0x8fbccb, accent: 0x3fe9ff, accentInk: 0x01222b, second: 0xb79bff, line: c(0x3fe9ff, 0.14)),
        veil: c(0x010610, 0.4),
        type: Typography(display: Face("Optima", weight: 400, scale: 1.06, tracking: 3, .upper), body: Face("Optima", weight: 400, scale: 1.04), numeral: Face(nil, .mono, weight: 300, scale: 0.95)),
        panel: Panel(.rounded(14), Material(.linear([Stop(0, c(0x052238, 0.86)), Stop(1, c(0x020b18, 0.94))], from: Point(0, 0), to: Point(0, 1)), edge: .linear([Stop(0, c(0x3fe9ff, 0.45)), Stop(0.3, c(0x3fe9ff, 0.06)), Stop(1, c(0x3fe9ff, 0.02))], from: Point(0, 0), to: Point(0, 1)), 1, shadow: Shadow(c(0x00060f, 0.8), 20, y: 10))),
        button: Control(.circle, Material(.radial([Stop(0, c(0x0d4a66, 0.9)), Stop(1, c(0x03121f, 0.95))], center: Point(0.5, 0.1), radius: 0.9), edge: .hex(0x3fe9ff, 0.35), 0.8), ink: c(0xa6f5ff), press: .glow),
        primary: Control(.circle, Material(.radial([Stop(0, c(0xf0ffff)), Stop(0.3, c(0x7df4ff)), Stop(0.75, c(0x1aa9cc)), Stop(1, c(0x075a78))], center: Point(0.5, 0.35), radius: 0.7), shadow: Shadow(c(0x3fe9ff, 0.85), 30)), ink: c(0x01222b), press: .glow),
        tile: Control(.arch, Material(.linear([Stop(0, c(0x1aa9cc, 0.7)), Stop(1, c(0x03121f, 0.2))], from: Point(0, 0), to: Point(0, 1)), edge: .hex(0x3fe9ff, 0.5), 0.8), ink: c(0xd9fbff)),
        frame: Frame(.circle, border: .linear([Stop(0, c(0x23495c)), Stop(0.5, c(0x0b2230)), Stop(1, c(0x2c5f75))], from: Point(0, 0), to: Point(1, 1)), 11, gloss: .top(0.16), shadow: Shadow(c(0x17b8e0, 0.5), 26), ornament: .holes),
        nav: Navigation(.docked, .stagger(9), labels: .selected, item: Control(.circle, Material(.radial([Stop(0, c(0x1a7c99, 0.6)), Stop(1, c(0x03121f, 0))], center: Point(0.5, 0.5), radius: 0.55)), ink: c(0x8fd3e2)), selected: Control(.arch, Material(.radial([Stop(0, c(0xd9ffff)), Stop(0.5, c(0x3fe9ff, 0.85)), Stop(1, c(0x17a3c9, 0.3))], center: Point(0.5, 0.3), radius: 0.8), shadow: Shadow(c(0x3fe9ff, 0.9), 18)), ink: c(0x01222b), press: .glow), size: 46),
        home: .gallery, card: .spine, row: .open,
        player: PlayerLayout(.artFirst, art: 0.7, motion: .float, transport: .row, ring: true),
        slider: SliderStyle(track: Material(.hex(0x3fe9ff, 0.14)), 3, fill: hz(0x0f6f92, 0x7df4ff), thumb: .circle, 16, Material(.radial([Stop(0, c(0xffffff)), Stop(1, c(0x3fe9ff))], center: Point(0.5, 0.5), radius: 0.6), shadow: Shadow(c(0x3fe9ff), 14))),
        wave: WaveStyle(.line, played: .hex(0x7df4ff), rest: c(0x3fe9ff, 0.3), 1.6, glow: true),
        eq: EQStyle(.scope, line: .hex(0x5cefff), 2, fill: c(0x17b8e0, 0.16), handle: .circle, 20, Material(.radial([Stop(0, c(0xffffff)), Stop(1, c(0x3fe9ff))], center: Point(0.5, 0.5), radius: 0.6), shadow: Shadow(c(0x3fe9ff), 16)), glow: true),
        visualizer: .scope, icons: IconStyle(weight: 300, [.home: "light.beacon.max", .library: "circle.grid.2x2", .studio: "dot.scope", .record: "mic", .worlds: "water.waves", .folder: "shippingbox", .playlist: "fish", .album: "circle.circle"]),
        motion: Motion(.rise, 0.9, bounce: 0))
}
