import Foundation

/// Renders display lists as SVG. Used for previews and visual regression on machines without iOS.
public enum SVG {
    public static func document(_ ops: [Op], width w: Double, height h: Double) -> String {
        "<svg xmlns='http://www.w3.org/2000/svg' width='\(f(w))' height='\(f(h))' viewBox='0 0 \(f(w)) \(f(h))' style='isolation:isolate'>" + body(ops, prefix: "g") + "</svg>"
    }

    public static func body(_ ops: [Op], prefix: String) -> String {
        var defs = "", out = ""
        for (i, o) in ops.enumerated() {
            let id = "\(prefix)\(i)", paint: String
            switch o.paint {
            case .solid(let c): paint = css(c)
            case .linear(let s, let a, let b):
                defs += "<linearGradient id='\(id)' gradientUnits='userSpaceOnUse' x1='\(f(a.x))' y1='\(f(a.y))' x2='\(f(b.x))' y2='\(f(b.y))'>\(stops(s))</linearGradient>"; paint = "url(#\(id))"
            case .radial(let s, let c, let r):
                defs += "<radialGradient id='\(id)' gradientUnits='userSpaceOnUse' cx='\(f(c.x))' cy='\(f(c.y))' r='\(f(r))'>\(stops(s))</radialGradient>"; paint = "url(#\(id))"
            }
            var style = o.blend == .normal ? "" : "mix-blend-mode:\(o.blend == .plusLighter ? "plus-lighter" : o.blend == .softLight ? "soft-light" : o.blend.rawValue);"
            if o.blur > 0 { style += "filter:blur(\(f(o.blur))px);" }
            let fill = o.stroke.map { "fill='none' stroke='\(paint)' stroke-width='\(f($0))' stroke-linecap='round' stroke-linejoin='round'" } ?? "fill='\(paint)'"
            out += "<path d='\(d(o.path))' \(fill) opacity='\(f(o.alpha))' style='\(style)'/>"
        }
        return "<defs>\(defs)</defs>\(out)"
    }

    private static func stops(_ s: [Stop]) -> String { s.map { "<stop offset='\(f($0.at))' stop-color='\(css($0.color.alpha(0) == $0.color ? $0.color : RGBA($0.color.r, $0.color.g, $0.color.b)))' stop-opacity='\(f($0.color.a))'/>" }.joined() }
    private static func css(_ c: RGBA) -> String { "rgba(\(Int(c.r * 255)),\(Int(c.g * 255)),\(Int(c.b * 255)),\(f(c.a)))" }
    private static func f(_ v: Double) -> String { String(format: "%.2f", v) }

    static func d(_ p: [Seg]) -> String {
        func s(_ p: Point) -> String { "\(f(p.x)) \(f(p.y))" }
        return p.map { g in
            switch g {
            case .move(let a): return "M\(s(a))"
            case .line(let a): return "L\(s(a))"
            case .quad(let c, let a): return "Q\(s(c)) \(s(a))"
            case .curve(let b, let c, let a): return "C\(s(b)) \(s(c)) \(s(a))"
            case .close: return "Z"
            case .ellipse(let x, let y, let w, let h):
                return "M\(f(x)) \(f(y + h / 2))A\(f(w / 2)) \(f(h / 2)) 0 1 0 \(f(x + w)) \(f(y + h / 2))A\(f(w / 2)) \(f(h / 2)) 0 1 0 \(f(x)) \(f(y + h / 2))Z"
            case .rect(let x, let y, let w, let h, let r):
                guard r > 0 else { return "M\(f(x)) \(f(y))h\(f(w))v\(f(h))h\(f(-w))Z" }
                let a = "a\(f(r)) \(f(r)) 0 0 1 "
                return "M\(f(x + r)) \(f(y))h\(f(w - 2 * r))\(a)\(f(r)) \(f(r))v\(f(h - 2 * r))\(a)\(f(-r)) \(f(r))h\(f(2 * r - w))\(a)\(f(-r)) \(f(-r))v\(f(2 * r - h))\(a)\(f(r)) \(f(-r))Z"
            }
        }.joined()
    }
}
