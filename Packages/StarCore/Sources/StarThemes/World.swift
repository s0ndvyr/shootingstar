import Foundation

// Everything that makes a world a world, as data. Adding one means adding a value here and a
// scene; no screen, and nothing in the library or the audio engine, needs to know about it.

public enum Gloss: Codable, Hashable, Sendable { case none, top(Double), half(Double), diagonal(Double), edge(Double) }
public enum Texture: String, Codable, Hashable, Sendable { case none, grain, paper, scanlines, brushed, dither, linen, frost, pinstripe, bark, halftone, carpet }

public struct Shadow: Codable, Hashable, Sendable {
    public var color: RGBA, radius: Double, x: Double, y: Double
    public init(_ color: RGBA, _ radius: Double, x: Double = 0, y: Double = 0) { self.color = color; self.radius = radius; self.x = x; self.y = y }
}

/// How a surface catches light.
public struct Material: Codable, Hashable, Sendable {
    public var fill: Paint
    /// Blur what lies behind; only for worlds made of glass.
    public var blur = false
    public var edge: Paint?
    public var edgeWidth = 1.0
    public var gloss = Gloss.none
    public var texture = Texture.none
    public var shadow: Shadow?
    public init(_ fill: Paint, blur: Bool = false, edge: Paint? = nil, _ edgeWidth: Double = 1, gloss: Gloss = .none, texture: Texture = .none, shadow: Shadow? = nil) {
        self.fill = fill; self.blur = blur; self.edge = edge; self.edgeWidth = edgeWidth; self.gloss = gloss; self.texture = texture; self.shadow = shadow
    }
    public static let none = Material(.solid(.clear))
}

public enum TitleBar: String, Codable, Hashable, Sendable { case none, luna, aero, system, tape, engraved, led, label, ribbon }

public struct Panel: Codable, Hashable, Sendable {
    public var figure: Figure, material: Material, title: TitleBar, padding: Double
    public init(_ figure: Figure, _ material: Material, title: TitleBar = .none, padding: Double = 14) { self.figure = figure; self.material = material; self.title = title; self.padding = padding }
}

public enum Press: String, Codable, Hashable, Sendable { case dim, sink, squash, glow, invert, tilt, ripple, none }

public struct Control: Codable, Hashable, Sendable {
    public var figure: Figure, material: Material, ink: RGBA, press: Press
    public init(_ figure: Figure, _ material: Material, ink: RGBA, press: Press = .dim) { self.figure = figure; self.material = material; self.ink = ink; self.press = press }
}

public enum FontDesign: String, Codable, Hashable, Sendable { case standard, rounded, serif, mono }
public enum LetterCase: String, Codable, Hashable, Sendable { case asIs, upper, lower }

public struct Face: Codable, Hashable, Sendable {
    /// PostScript or family name; nil uses the system font in `design`.
    public var family: String?
    public var design: FontDesign, weight: Int, scale: Double, tracking: Double, letterCase: LetterCase
    public init(_ family: String? = nil, _ design: FontDesign = .standard, weight: Int = 400, scale: Double = 1, tracking: Double = 0, _ letterCase: LetterCase = .asIs) {
        self.family = family; self.design = design; self.weight = weight; self.scale = scale; self.tracking = tracking; self.letterCase = letterCase
    }
}

public struct Typography: Codable, Hashable, Sendable {
    public var display: Face, body: Face, numeral: Face
    public init(display: Face, body: Face, numeral: Face) { self.display = display; self.body = body; self.numeral = numeral }
}

public struct Palette: Codable, Hashable, Sendable {
    /// Representative colour of the scene behind content, for contrast.
    public var backdrop: RGBA
    /// Text directly on the scene, and on panels.
    public var ink, panelInk, panelSoft: RGBA
    public var accent, accentInk, second, line: RGBA
    public init(backdrop: UInt32, ink: UInt32, panelInk: UInt32, panelSoft: UInt32, accent: UInt32, accentInk: UInt32, second: UInt32, line: RGBA) {
        self.backdrop = RGBA(backdrop); self.ink = RGBA(ink); self.panelInk = RGBA(panelInk); self.panelSoft = RGBA(panelSoft)
        self.accent = RGBA(accent); self.accentInk = RGBA(accentInk); self.second = RGBA(second); self.line = line
    }
}

public enum Ornament: String, Codable, Hashable, Sendable { case none, disc, ring, tape, corners, gilt, sleeve, leaves, flowers, window, stars, holes, cap }

/// How album artwork is presented.
public struct Frame: Codable, Hashable, Sendable {
    public var figure: Figure, border: Paint, width: Double, gloss: Gloss, shadow: Shadow?, ornament: Ornament
    /// Mirrored fade below large artwork.
    public var reflection: Bool
    /// Alternating rotation, in degrees, for shelves that should look hand-placed.
    public var tilt: Double
    public init(_ figure: Figure, border: Paint = .solid(.clear), _ width: Double = 0, gloss: Gloss = .none, shadow: Shadow? = nil, ornament: Ornament = .none, reflection: Bool = false, tilt: Double = 0) {
        self.figure = figure; self.border = border; self.width = width; self.gloss = gloss; self.shadow = shadow; self.ornament = ornament; self.reflection = reflection; self.tilt = tilt
    }
}

public enum NavPlace: String, Codable, Hashable, Sendable { case floating, docked, top, leading, trailing }
public enum NavArrangement: Codable, Hashable, Sendable { case row, arc(Double), stagger(Double), orbit }
public enum NavLabels: String, Codable, Hashable, Sendable { case always, selected, never, only }
public enum NavSpecial: String, Codable, Hashable, Sendable { case none, startMenu, menuBar }
/// How the current destination stands out: on a surface of its own, or by the colour of its icon alone.
public enum NavMark: String, Codable, Hashable, Sendable { case surface, accent, ink }

public struct Navigation: Codable, Hashable, Sendable {
    public var place: NavPlace, arrange: NavArrangement, labels: NavLabels, bar: Panel?, item: Control?, selected: Control, special: NavSpecial, size: Double, mark: NavMark
    public init(_ place: NavPlace, _ arrange: NavArrangement = .row, labels: NavLabels = .always, bar: Panel? = nil, item: Control? = nil, selected: Control, special: NavSpecial = .none, size: Double = 48, mark: NavMark = .surface) {
        self.place = place; self.arrange = arrange; self.labels = labels; self.bar = bar; self.item = item; self.selected = selected; self.special = special; self.size = size; self.mark = mark
    }
}

public enum HomeLayout: String, Codable, CaseIterable, Hashable, Sendable { case shelves, windows, bento, gallery, journal, orbit, ledger, scatter, console, terrace, desk, showcase, tiles }
public enum CardLayout: String, Codable, Hashable, Sendable { case cover, panel, spine, captioned, window, bare }
public enum RowStyle: String, Codable, Hashable, Sendable { case divided, separate, ruled, striped, open
    /// Lines that start after the cover.
    case inset
    /// Close together, with nothing in between.
    case compact
}

public enum ArtMotion: String, Codable, Hashable, Sendable { case still, spin, float, pulse, sway
    /// Full size while music plays, smaller while it rests.
    case breathe
}
public enum PlayerOrder: String, Codable, CaseIterable, Hashable, Sendable {
    case artFirst, titleFirst, waveFirst, controlsFirst
}
public enum TransportArrangement: Codable, Hashable, Sendable { case row, arc(Double), stagger(Double), strip
    /// Only the play button has a surface.
    case plain
}

public struct PlayerLayout: Codable, Hashable, Sendable {
    public var order: PlayerOrder, artSize: Double, artOffset: Double, leading: Bool, motion: ArtMotion, transport: TransportArrangement
    /// Progress travels around the artwork instead of only along the waveform.
    public var ring: Bool
    /// Group the controls on one surface.
    public var deck: Bool
    public init(_ order: PlayerOrder = .artFirst, art: Double = 0.72, offset: Double = 0, leading: Bool = false, motion: ArtMotion = .still, transport: TransportArrangement = .row, ring: Bool = false, deck: Bool = false) {
        self.order = order; artSize = art; artOffset = offset; self.leading = leading; self.motion = motion; self.transport = transport; self.ring = ring; self.deck = deck
    }
}

public struct SliderStyle: Codable, Hashable, Sendable {
    public var track: Material, trackHeight: Double, trackFigure: Figure, fill: Paint, thumb: Figure, thumbSize: Double, thumbMaterial: Material
    /// Number of discrete lit segments; 0 draws a continuous fill.
    public var segments: Int
    public init(track: Material, _ trackHeight: Double, _ trackFigure: Figure = .capsule, fill: Paint, thumb: Figure, _ thumbSize: Double, _ thumbMaterial: Material, segments: Int = 0) {
        self.track = track; self.trackHeight = trackHeight; self.trackFigure = trackFigure; self.fill = fill; self.thumb = thumb; self.thumbSize = thumbSize; self.thumbMaterial = thumbMaterial; self.segments = segments
    }
}

public enum WaveKind: String, Codable, CaseIterable, Hashable, Sendable { case bars, mirrored, filled, line, dots, blocks, ribbon, beads, needles, glitch, petals, stipple
    /// A plain line with a knob. The one kind that does not draw the music.
    case track
}

public struct WaveStyle: Codable, Hashable, Sendable {
    public var kind: WaveKind, played: Paint, rest: RGBA, width: Double, gap: Double, glow: Bool
    public init(_ kind: WaveKind, played: Paint, rest: RGBA, _ width: Double = 3, gap: Double = 2, glow: Bool = false) { self.kind = kind; self.played = played; self.rest = rest; self.width = width; self.gap = gap; self.glow = glow }
}

public enum GridStyle: String, Codable, CaseIterable, Hashable, Sendable { case none, lines, dots, cross, scope, staff, rings }

public struct EQStyle: Codable, Hashable, Sendable {
    public var grid: GridStyle, line: Paint, width: Double, fill: RGBA, handle: Figure, handleSize: Double, handleMaterial: Material, glow: Bool
    public init(_ grid: GridStyle, line: Paint, _ width: Double = 3, fill: RGBA, handle: Figure, _ handleSize: Double, _ handleMaterial: Material, glow: Bool = false) {
        self.grid = grid; self.line = line; self.width = width; self.fill = fill; self.handle = handle; self.handleSize = handleSize; self.handleMaterial = handleMaterial; self.glow = glow
    }
}

public enum VisualizerKind: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case bars, radial, scope, blobs, constellation, ripples, blocks, ribbons
    /// The cover with its own echoes behind it, and the cover printed on a turning disc.
    case echoes, disc
    public var id: String { rawValue }
}

public enum IconFamily: String, Codable, Hashable, Sendable { case symbols, pixel }
public struct IconStyle: Codable, Hashable, Sendable {
    public var family: IconFamily, weight: Int, filled: Bool, multicolor: Bool
    /// World-specific symbols for the destinations and objects people see most.
    public var overrides: [Glyph: String]
    public init(_ family: IconFamily = .symbols, weight: Int = 500, filled: Bool = false, multicolor: Bool = false, _ overrides: [Glyph: String] = [:]) { self.family = family; self.weight = weight; self.filled = filled; self.multicolor = multicolor; self.overrides = overrides }
}

public enum Entrance: String, Codable, CaseIterable, Hashable, Sendable { case slide, pop, zoom, fade, rise, drop, unfold, glitch, wipe, sweep, drift, bloom }

public struct Motion: Codable, Hashable, Sendable {
    public var entrance: Entrance, duration: Double, bounce: Double
    public init(_ entrance: Entrance, _ duration: Double = 0.45, bounce: Double = 0.1) { self.entrance = entrance; self.duration = duration; self.bounce = bounce }
}

public enum WorldCollection: String, Codable, CaseIterable, Sendable {
    case style = "Appearance"
    case classic = "Classic Collection", natural = "Natural Worlds", retro = "Digital Nostalgia", fantasy = "Fantasy, Art & Surrealism"
    public static let worlds: [WorldCollection] = [.classic, .natural, .retro, .fantasy]
}

/// A world is shared, never copied. Every view keeps the current one, and SwiftUI passes views around by value, several deep.
/// As a structure this took 3.3 KB in each of them, which needed more stack than an iPhone gives its main thread (1 MB) and
/// ended the app on its first screen. A simulator has 8 MB and never noticed. Keep this a class.
public final class World: Identifiable, Hashable, Sendable {
    public let id: WorldID
    /// Names everything that is drawn for this world. Differs from the id where one world comes in several colours.
    public let look: String
    /// The colours of generated covers. They stay when only the lettering changes, so a song keeps its picture.
    public let covers: Palette
    public let name: String, tagline: String, collection: WorldCollection
    public let dark: Bool
    public let palette: Palette
    /// Calms the scene behind dense content.
    public let veil: RGBA
    public let type: Typography
    public let panel: Panel, button: Control, primary: Control, tile: Control
    public let frame: Frame, nav: Navigation
    public let home: HomeLayout, card: CardLayout, row: RowStyle
    public let player: PlayerLayout, slider: SliderStyle, wave: WaveStyle, eq: EQStyle
    public let visualizer: VisualizerKind, icons: IconStyle, motion: Motion

    init(id: WorldID, name: String, tagline: String, collection: WorldCollection, dark: Bool, palette: Palette, veil: RGBA, type: Typography, panel: Panel, button: Control, primary: Control, tile: Control,
         frame: Frame, nav: Navigation, home: HomeLayout, card: CardLayout, row: RowStyle, player: PlayerLayout, slider: SliderStyle, wave: WaveStyle, eq: EQStyle, visualizer: VisualizerKind, icons: IconStyle, motion: Motion, look: String? = nil, covers: Palette? = nil) {
        self.id = id; self.look = look ?? id.rawValue; self.covers = covers ?? palette; self.name = name; self.tagline = tagline; self.collection = collection; self.dark = dark; self.palette = palette; self.veil = veil; self.type = type
        self.panel = panel; self.button = button; self.primary = primary; self.tile = tile; self.frame = frame; self.nav = nav; self.home = home; self.card = card; self.row = row
        self.player = player; self.slider = slider; self.wave = wave; self.eq = eq; self.visualizer = visualizer; self.icons = icons; self.motion = motion
    }

    /// The same world with other lettering on its scene.
    public func lettered(ink: RGBA, accent: RGBA) -> World {
        var p = palette; p.ink = ink; p.accent = accent
        return World(id: id, name: name, tagline: tagline, collection: collection, dark: dark, palette: p, veil: veil, type: type, panel: panel, button: button, primary: primary, tile: tile, frame: frame, nav: nav,
                     home: home, card: card, row: row, player: player, slider: slider, wave: wave, eq: eq, visualizer: visualizer, icons: icons, motion: motion, look: look, covers: covers)
    }

    public var scene: Scene { id.isStyle ? Scene.style(self) : Scene.of(id) }

    /// The same world in other colours is another world: what was drawn for one must be drawn again for the other.
    public static func == (a: World, b: World) -> Bool { a === b || (a.look == b.look && a.palette == b.palette) }
    public func hash(into h: inout Hasher) { h.combine(look) }
}
