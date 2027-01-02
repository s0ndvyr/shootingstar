import StarThemes
import SwiftUI

// The theme package and SwiftUI share a few words. Inside the app, the theme's meaning wins.
typealias Material = StarThemes.Material
typealias Pt = StarThemes.Point

extension EnvironmentValues {
    @Entry var world: World = World.named(.spatialGlass)
    /// What text sits on, which decides its colour.
    @Entry var ground: Ground = .scene
    /// True when the system or the user asks for calm.
    @Entry var calm = false
    /// False for pages kept alive behind others, so they stop drawing.
    @Entry var onScreen = true
}
enum Ground { case scene, panel }

extension RGBA {
    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
    var ui: UIColor { UIColor(red: r, green: g, blue: b, alpha: a) }
}

extension World {
    func ink(_ g: Ground) -> Color { (g == .scene ? palette.ink : palette.panelInk).color }
    func soft(_ g: Ground) -> Color { g == .scene ? palette.ink.alpha(0.82).color : palette.panelSoft.color }
    func accent(_ g: Ground) -> Color {
        let p = palette
        // On the bare scene the accent only works where it still stands out.
        return g == .panel || p.accent.contrast(with: veil.over(p.backdrop)) >= 3 ? p.accent.color : p.ink.color
    }
    var scheme: ColorScheme { dark ? .dark : .light }
}

extension Path {
    init(_ segs: [Seg]) {
        // A lone rectangle or ellipse is passed on as what it is: the system clips and fills those without a mask.
        if segs.count == 1 {
            switch segs[0] {
            case .rect(let x, let y, let w, let h, let r):
                let q = CGRect(x: x, y: y, width: w, height: h), c = min(r, min(abs(w), abs(h)) / 2)
                self = c > 0 ? Path(roundedRect: q, cornerSize: CGSize(width: c, height: c), style: .continuous) : Path(q); return
            case .ellipse(let x, let y, let w, let h): self = Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)); return
            default: break
            }
        }
        self.init()
        func p(_ q: Pt) -> CGPoint { CGPoint(x: q.x, y: q.y) }
        for s in segs {
            switch s {
            case .move(let a): move(to: p(a))
            case .line(let a): addLine(to: p(a))
            case .quad(let c, let a): addQuadCurve(to: p(a), control: p(c))
            case .curve(let b, let c, let a): addCurve(to: p(a), control1: p(b), control2: p(c))
            case .close: closeSubpath()
            case .ellipse(let x, let y, let w, let h): addEllipse(in: CGRect(x: x, y: y, width: w, height: h))
            case .rect(let x, let y, let w, let h, let r):
                let q = CGRect(x: x, y: y, width: w, height: h)
                if r > 0 { addRoundedRect(in: q, cornerSize: CGSize(width: r, height: r), style: .continuous) } else { addRect(q) }
            }
        }
    }
}

/// A theme silhouette as a SwiftUI shape.
struct FigureShape: InsettableShape {
    var figure: Figure
    var inset = 0.0
    init(_ f: Figure, inset: Double = 0) { figure = f; self.inset = inset }
    func path(in r: CGRect) -> Path {
        let q = r.insetBy(dx: inset, dy: inset)
        guard q.width > 0, q.height > 0 else { return Path() }
        return Path(figure.path(x: q.minX, y: q.minY, w: q.width, h: q.height))
    }
    func inset(by a: CGFloat) -> FigureShape { FigureShape(figure, inset: inset + a) }
}

extension Array where Element == Stop {
    var gradient: Gradient { Gradient(stops: map { .init(color: $0.color.color, location: $0.at) }) }
}

extension Paint {
    /// For shapes: coordinates are fractions of the shape.
    var style: AnyShapeStyle {
        switch self {
        case .solid(let c): AnyShapeStyle(c.color)
        case .linear(let s, let a, let b): AnyShapeStyle(LinearGradient(gradient: s.gradient, startPoint: UnitPoint(x: a.x, y: a.y), endPoint: UnitPoint(x: b.x, y: b.y)))
        case .radial(let s, let c, let r): AnyShapeStyle(EllipticalGradient(gradient: s.gradient, center: UnitPoint(x: c.x, y: c.y), startRadiusFraction: 0, endRadiusFraction: r))
        }
    }
    /// For canvases: the same fractions, mapped onto a rectangle.
    func shading(in r: CGRect) -> GraphicsContext.Shading {
        func p(_ q: Pt) -> CGPoint { CGPoint(x: r.minX + q.x * r.width, y: r.minY + q.y * r.height) }
        switch self {
        case .solid(let c): return .color(c.color)
        case .linear(let s, let a, let b): return .linearGradient(s.gradient, startPoint: p(a), endPoint: p(b))
        case .radial(let s, let c, let d): return .radialGradient(s.gradient, center: p(c), startRadius: 0, endRadius: d * max(r.width, r.height))
        }
    }
    /// For scenes: coordinates are already points.
    fileprivate var absolute: GraphicsContext.Shading { shading(in: CGRect(x: 0, y: 0, width: 1, height: 1)) }
}

extension GraphicsContext {
    /// Replays a display list.
    func play(_ ops: [Op]) {
        for o in ops {
            var c = self
            c.opacity = opacity * o.alpha
            switch o.blend {
            case .normal: break
            case .screen: c.blendMode = .screen
            case .multiply: c.blendMode = .multiply
            case .plusLighter: c.blendMode = .plusLighter
            case .overlay: c.blendMode = .overlay
            case .softLight: c.blendMode = .softLight
            }
            if o.blur > 0 { c.addFilter(.blur(radius: o.blur)) }
            let p = Path(o.path)
            if let w = o.stroke { c.stroke(p, with: o.paint.absolute, style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round)) } else { c.fill(p, with: o.paint.absolute) }
        }
    }
}
