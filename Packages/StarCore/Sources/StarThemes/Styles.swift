// The three appearance styles. They are worlds like any other, so every screen, sheet and control wears them by the same route.

/// The colours the Vivid style can be set to.
public enum Accent: String, Codable, CaseIterable, Sendable, Identifiable {
    case rose, coral, amber, green, aqua, blue, violet, pink
    public var id: String { rawValue }
    public var color: RGBA { RGBA([.rose: 0xff5470, .coral: 0xff7d52, .amber: 0xffb43a, .green: 0x55d978, .aqua: 0x3fd3da, .blue: 0x66a8ff, .violet: 0xb592ff, .pink: 0xff78c6][self]!) }
    /// The colour it runs into.
    public var partner: RGBA { RGBA([.rose: 0xff9a62, .coral: 0xffc24d, .amber: 0xff7f6e, .green: 0x4fd3cf, .aqua: 0x6c9dff, .blue: 0xa98bff, .violet: 0xff7fc4, .pink: 0xb48cff][self]!) }
}

extension World {
    public static var styles: [World] { styles(accent: .rose) }
    public static func styles(accent: Accent) -> [World] { [studio, vivid[accent]!, pulse] }

    /// Neutral greys, hardly any depth, one warm colour. Numbers stand in a fixed width, as on an instrument.
    static let studio = World(
        id: .studio, name: "Studio", tagline: "Quiet greys. The music is the colour.", collection: .style, dark: true,
        palette: Palette(backdrop: 0x1d1d1f, ink: 0xf1f1f2, panelInk: 0xeeeeef, panelSoft: 0xacacb1, accent: 0xf0c650, accentInk: 0x1d1d1f, second: 0x8fb0c9, line: c(0xffffff, 0.1)),
        veil: c(0x1d1d1f, 0),
        type: Typography(display: Face(nil, .standard, weight: 600, scale: 0.88, tracking: -0.3), body: Face(nil, .standard, weight: 400, scale: 0.97), numeral: Face(nil, .mono, weight: 500, scale: 0.94)),
        panel: Panel(.rounded(14), Material(.hex(0x28282b), edge: .hex(0xffffff, 0.06), 0.7), padding: 15),
        button: Control(.rounded(11), Material(.hex(0x38383c)), ink: c(0xeeeeef)),
        primary: Control(.rounded(13), Material(.hex(0xf0c650)), ink: c(0x1d1d1f)),
        tile: Control(.rounded(9), Material(.hex(0x38383c)), ink: c(0xeeeeef)),
        frame: Frame(.rounded(8), shadow: Shadow(c(0x000000, 0.4), 20, y: 9)),
        nav: Navigation(.floating, .row, labels: .only, bar: Panel(.rounded(15), Material(.hex(0x2d2d30, 0.98), edge: .hex(0xffffff, 0.08), 0.7, shadow: Shadow(c(0x000000, 0.45), 18, y: 8)), padding: 5), selected: Control(.rounded(11), Material(.hex(0xe4e4e6)), ink: c(0x1d1d1f)), size: 38),
        home: .desk, card: .cover, row: .divided,
        player: PlayerLayout(.titleFirst, art: 0.66, leading: true, motion: .still, transport: .row, deck: true),
        slider: SliderStyle(track: Material(.hex(0x4b4b50)), 4, fill: .hex(0xe4e4e6), thumb: .circle, 18, Material(.hex(0xf4f4f5), shadow: Shadow(c(0x000000, 0.4), 4, y: 1))),
        wave: WaveStyle(.bars, played: .hex(0xf0c650), rest: c(0xffffff, 0.32), 2, gap: 1.5),
        eq: EQStyle(.lines, line: .hex(0xf0c650), 2.5, fill: c(0xf0c650, 0.1), handle: .circle, 24, Material(.hex(0xf4f4f5), shadow: Shadow(c(0x000000, 0.5), 5, y: 2))),
        visualizer: .echoes, icons: IconStyle(weight: 500, [.home: "house", .worlds: "circle.lefthalf.filled", .record: "record.circle"]),
        motion: Motion(.fade, 0.28, bounce: 0))

    /// Big type, big covers, and one colour of the listener's choice running through everything.
    static let vivid: [Accent: World] = Dictionary(uniqueKeysWithValues: Accent.allCases.map { ($0, vivid($0)) })
    private static func vivid(_ a: Accent) -> World {
        let hue = a.color, next = a.partner, back = RGBA(0x131116).mix(hue, 0.07), dark = RGBA(0x160b10)
        var p = Palette(backdrop: 0, ink: 0xffffff, panelInk: 0xffffff, panelSoft: 0xc6c2cc, accent: 0, accentInk: 0, second: 0, line: c(0xffffff, 0.13))
        p.backdrop = back; p.accent = hue; p.accentInk = dark; p.second = next
        let run = Paint.linear([Stop(0, hue), Stop(1, next)], from: Point(0, 0), to: Point(1, 1)), along = Paint.linear([Stop(0, hue), Stop(1, next)], from: Point(0, 0), to: Point(1, 0))
        return World(
            id: .vivid, name: "Vivid", tagline: "Big covers and a colour of your own.", collection: .style, dark: true, palette: p, veil: back.alpha(0.12),
            type: Typography(display: Face(nil, .standard, weight: 800, scale: 1.06, tracking: -0.6), body: Face(nil, .standard, weight: 500), numeral: Face(nil, .rounded, weight: 600)),
            panel: Panel(.rounded(22), Material(.linear([Stop(0, c(0xffffff, 0.12)), Stop(1, c(0xffffff, 0.065))], from: Point(0, 0), to: Point(0, 1)), edge: .hex(0xffffff, 0.08), 0.7), padding: 17),
            button: Control(.circle, Material(.hex(0xffffff, 0.14)), ink: c(0xffffff), press: .squash),
            primary: Control(.circle, Material(run, shadow: Shadow(hue.alpha(0.45), 18, y: 7)), ink: dark, press: .squash),
            tile: Control(.rounded(12), Material(.solid(hue.alpha(0.2))), ink: hue),
            frame: Frame(.rounded(16), shadow: Shadow(c(0x000000, 0.5), 30, y: 16)),
            nav: Navigation(.docked, .row, labels: .always, bar: Panel(.rect, Material(.solid(RGBA(0x1b181f).mix(hue, 0.06).alpha(0.98)), edge: .hex(0xffffff, 0.07), 0.7), padding: 4), selected: Control(.capsule, Material(run), ink: dark, press: .squash), size: 40, mark: .accent),
            home: .showcase, card: .cover, row: .inset,
            player: PlayerLayout(.artFirst, art: 0.86, leading: true, motion: .breathe, transport: .plain),
            slider: SliderStyle(track: Material(.hex(0xffffff, 0.2)), 8, fill: along, thumb: .circle, 22, Material(.hex(0xffffff), shadow: Shadow(c(0x000000, 0.4), 5, y: 2))),
            wave: WaveStyle(.mirrored, played: along, rest: c(0xffffff, 0.28), 4, gap: 2),
            eq: EQStyle(.dots, line: along, 4, fill: hue.alpha(0.2), handle: .circle, 26, Material(.hex(0xffffff), shadow: Shadow(c(0x000000, 0.45), 7, y: 3)), glow: true),
            visualizer: .ribbons, icons: IconStyle(weight: 600, filled: true, [.home: "play.house.fill", .worlds: "paintpalette.fill", .library: "square.stack.fill", .record: "mic.fill"]),
            motion: Motion(.zoom, 0.42, bounce: 0.12), look: "vivid-\(a.rawValue)")
    }

    /// Near black, close together, and green for what is on.
    static let pulse = World(
        id: .pulse, name: "Pulse", tagline: "Deep black, sharp type, green for go.", collection: .style, dark: true,
        palette: Palette(backdrop: 0x101011, ink: 0xffffff, panelInk: 0xffffff, panelSoft: 0xb4b4b8, accent: 0x3edb7a, accentInk: 0x06140c, second: 0x7fd4ff, line: c(0xffffff, 0.1)),
        veil: c(0x101011, 0),
        type: Typography(display: Face("Helvetica Neue", weight: 700, scale: 0.94, tracking: -0.7), body: Face("Helvetica Neue", weight: 400, scale: 0.98), numeral: Face("Helvetica Neue", weight: 500)),
        panel: Panel(.rounded(8), Material(.hex(0x1c1c1e)), padding: 14),
        button: Control(.capsule, Material(.hex(0x2b2b2e)), ink: c(0xffffff)),
        primary: Control(.capsule, Material(.hex(0x3edb7a)), ink: c(0x06140c), press: .squash),
        tile: Control(.rounded(6), Material(.hex(0x2b2b2e)), ink: c(0x3edb7a)),
        frame: Frame(.rounded(5), shadow: Shadow(c(0x000000, 0.55), 22, y: 10)),
        nav: Navigation(.docked, .row, labels: .always, bar: Panel(.rect, Material(.hex(0x101011, 0.98)), padding: 2), selected: Control(.capsule, Material(.hex(0x3edb7a)), ink: c(0x06140c)), size: 38, mark: .ink),
        home: .tiles, card: .cover, row: .compact,
        player: PlayerLayout(.artFirst, art: 0.9, leading: true, motion: .still, transport: .plain),
        slider: SliderStyle(track: Material(.hex(0xffffff, 0.24)), 4, fill: .hex(0x3edb7a), thumb: .circle, 15, Material(.hex(0xffffff))),
        wave: WaveStyle(.track, played: .hex(0xffffff), rest: c(0xffffff, 0.26), 4, gap: 0),
        eq: EQStyle(.cross, line: .hex(0x3edb7a), 3, fill: c(0x3edb7a, 0.14), handle: .circle, 22, Material(.hex(0x3edb7a))),
        visualizer: .bars, icons: IconStyle(weight: 700, filled: true, [.home: "house.fill", .worlds: "swatchpalette.fill", .record: "waveform.circle.fill"]),
        motion: Motion(.slide, 0.3, bounce: 0))
}

extension Scene {
    /// The styles stand still: nothing behind the music asks for attention or for power.
    static func style(_ w: World) -> Scene {
        let p = w.palette
        return Scene(still: true, base: { s in
            switch w.id {
            case .vivid:
                s.sky(p.backdrop.mix(p.accent, 0.1), p.backdrop, p.backdrop.mix(.black, 0.25))
                s.glow(s.w * 0.1, s.h * 0.02, s.w * 0.95, p.accent, alpha: 0.42); s.glow(s.w * 0.98, s.h * 0.1, s.w * 0.8, p.second, alpha: 0.26); s.glow(s.w * 0.9, s.h * 1.02, s.w * 0.7, p.accent, alpha: 0.12)
            case .pulse: s.sky([Stop(0, p.backdrop.mix(p.accent, 0.16)), Stop(0.3, p.backdrop), Stop(1, p.backdrop)])
            default: s.sky(RGBA(0x232325), RGBA(0x1d1d1f), RGBA(0x1a1a1c))
            }
        }, live: { _, _ in })
    }
}
