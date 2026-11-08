//
//  Figure3DGeneric.swift
//  LearnLayer
//

import AppKit
import SceneKit
import simd

/// A formula the model wrote for a 3D figure, checked before anything is evaluated: a short
/// text of numbers, the allowed variables, + − * / ^, parentheses and the whitelisted
/// functions of `Expression` (sqrt, sin, cos, tan, exp, ln, log, abs, …), nothing else.
/// It is parsed by the app's own parser, never by NSExpression, JavaScript or anything that
/// runs code. A decimal comma between digits (pt-PT "0,5") reads as a point.
struct SafeFormula: Equatable {
    let text: String
    private let expression: Expression

    static let maxLength = 160
    static let maxDepth = 16

    static func == (lhs: SafeFormula, rhs: SafeFormula) -> Bool { lhs.text == rhs.text }

    init?(_ raw: String?, variables allowed: Set<String>) {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
              text.count <= Self.maxLength else { return nil }
        // "y = …", "z = …", "f(x) = …": the right-hand side.
        if let range = text.range(of: #"^\s*[a-zA-Z](\s*\([a-z,\s]*\))?\s*="#, options: .regularExpression) {
            text = String(text[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        }
        // pt-PT decimal comma, only between digits; any other comma is not maths here.
        text = text.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        let allowedCharacters = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .+-*/^()−·×√²³π")
        guard !text.isEmpty, text.unicodeScalars.allSatisfy(allowedCharacters.contains) else { return nil }
        var depth = 0
        for character in text {
            if character == "(" { depth += 1 } else if character == ")" { depth -= 1 }
            guard depth >= 0, depth <= Self.maxDepth else { return nil }
        }
        guard depth == 0, let parsed = try? Expression(text), parsed.variables.isSubset(of: allowed) else { return nil }
        self.text = text
        expression = parsed
    }

    /// NaN when undefined there; never ±∞.
    func value(_ values: [String: Double]) -> Double {
        let value = expression.evaluate(values)
        return value.isFinite ? value : .nan
    }

    func value(x: Double) -> Double { value(["x": x]) }
}

/// Any solid, surface or region the model describes by its equations (premade `solid3d`):
/// the app evaluates and draws it itself. The fixed `solid_*` ids remain as shortcuts.
///
/// `params.kind`:
/// - `revolution`: the region between y = f(x) and y = g(x) (g default: the axis) on [a, b],
///   turned about `axis` "x" (the line y = k) or "y" (the line x = k), k default 0;
/// - `surface`: z = f(x, y) over x ∈ [x0, x1], y ∈ [y0, y1];
/// - `parametric`: (x(u, v), y(u, v), z(u, v)) over u, v ranges;
/// - `bounded`: the solid between z = bottom(x, y) and z = top(x, y) over a rectangle, or
///   over y between ylow(x) and yhigh(x);
/// - `sections`: cross-sections perpendicular to the x-axis (square, semicircle, triangle)
///   standing on the base between y = g(x) and y = f(x) on [a, b].
/// Every kind may add up to three `planes`, e.g. [{"x": 1}, {"z": 2}].
struct GenericSolid: Equatable {
    enum Axis: Equatable {
        /// The horizontal line y = k.
        case horizontal(Double)
        /// The vertical line x = k.
        case vertical(Double)
    }

    enum SectionShape: String, Equatable {
        case square, semicircle, triangle
    }

    struct Domain: Equatable {
        var x: ClosedRange<Double>
        /// A rectangle, or y between two curves in x.
        var y: ClosedRange<Double>?
        var yLow: SafeFormula?
        var yHigh: SafeFormula?
    }

    enum Kind: Equatable {
        case revolution(f: SafeFormula, g: SafeFormula?, axis: Axis, a: Double, b: Double)
        case surface(z: SafeFormula, x: ClosedRange<Double>, y: ClosedRange<Double>)
        case parametric(x: SafeFormula, y: SafeFormula, z: SafeFormula, u: ClosedRange<Double>, v: ClosedRange<Double>)
        case bounded(top: SafeFormula, bottom: SafeFormula, domain: Domain)
        case sections(f: SafeFormula, g: SafeFormula, a: Double, b: Double, shape: SectionShape)
    }

    /// A plane x = c, y = c or z = c (maths axes).
    struct Plane: Equatable {
        var axis: Int
        var value: Double
    }

    static let premadeType = "solid3d"
    static let maxSpan = 1000.0

    var kind: Kind
    var planes: [Plane]

    /// Back to the premade's params (for a repaired solid).
    var premade: PremadeFigure? {
        typealias Value = PremadeFigure.PremadeValue
        guard case .revolution(let f, let g, let axis, let a, let b) = kind else { return nil }
        var params: [String: Value] = ["kind": .string("revolution"), "f": .string(f.text), "a": .number(a), "b": .number(b)]
        if let g { params["g"] = .string(g.text) }
        switch axis {
        case .horizontal(let k): params["axis"] = .string("x"); params["k"] = .number(k)
        case .vertical(let k): params["axis"] = .string("y"); params["k"] = .number(k)
        }
        if !planes.isEmpty {
            params["planes"] = .array(planes.map { .object([["x", "y", "z"][$0.axis]: .number($0.value)]) })
        }
        return PremadeFigure(type: Self.premadeType, params: params)
    }

    init(kind: Kind, planes: [Plane] = []) {
        self.kind = kind
        self.planes = planes
    }

    /// From a premade's params; nil when anything is missing, out of bounds or not safe.
    init?(params p: [String: PremadeFigure.PremadeValue]) {
        func number(_ key: String) -> Double? {
            guard let value = p[key]?.number, value.isFinite, abs(value) <= Self.maxSpan else { return nil }
            return value
        }
        func range(_ key: String, _ lowKey: String, _ highKey: String) -> ClosedRange<Double>? {
            var low = number(lowKey), high = number(highKey)
            if let pair = p[key]?.asArray, pair.count == 2 {
                low = pair[0].number
                high = pair[1].number
            }
            guard let low, let high, low.isFinite, high.isFinite, abs(low) <= Self.maxSpan, abs(high) <= Self.maxSpan,
                  high - low > 1e-6 else { return nil }
            return low...high
        }
        func formula(_ key: String, _ variables: Set<String>) -> SafeFormula? {
            SafeFormula(p[key]?.string, variables: variables)
        }
        let kindText = (p["kind"]?.string ?? p["shape"]?.string ?? "").lowercased()
        let kind: Kind
        switch kindText {
        case "revolution", "washer":
            guard let f = formula("f", ["x"]), let interval = range("x", "a", "b") else { return nil }
            let g = p["g"] == nil ? nil : formula("g", ["x"])
            if p["g"] != nil, g == nil { return nil }
            let k = number("k") ?? 0
            let axisText = (p["axis"]?.string ?? "x").lowercased()
            let axis: Axis
            switch axisText {
            case "x", "ox", "horizontal": axis = .horizontal(k)
            case "y", "oy", "vertical": axis = .vertical(k)
            default: return nil
            }
            kind = .revolution(f: f, g: g, axis: axis, a: interval.lowerBound, b: interval.upperBound)
        case "surface":
            guard let z = formula("z", ["x", "y"]) ?? formula("f", ["x", "y"]),
                  let x = range("x", "x0", "x1"), let y = range("y", "y0", "y1") else { return nil }
            kind = .surface(z: z, x: x, y: y)
        case "parametric":
            guard let x = formula("x", ["u", "v"]), let y = formula("y", ["u", "v"]), let z = formula("z", ["u", "v"]),
                  let u = range("u", "u0", "u1"), let v = range("v", "v0", "v1") else { return nil }
            kind = .parametric(x: x, y: y, z: z, u: u, v: v)
        case "bounded":
            guard let top = formula("top", ["x", "y"]), let x = range("x", "x0", "x1") else { return nil }
            let bottom = p["bottom"] == nil ? SafeFormula("0", variables: [])! : formula("bottom", ["x", "y"])
            guard let bottom else { return nil }
            var domain = Domain(x: x)
            if let y = range("y", "y0", "y1") {
                domain.y = y
            } else {
                guard let low = formula("ylow", ["x"]), let high = formula("yhigh", ["x"]) else { return nil }
                domain.yLow = low
                domain.yHigh = high
            }
            kind = .bounded(top: top, bottom: bottom, domain: domain)
        case "sections", "crosssections", "cross_sections":
            guard let f = formula("f", ["x"]), let interval = range("x", "a", "b"),
                  let shape = SectionShape(rawValue: (p["section"]?.string ?? "square").lowercased()) else { return nil }
            let g = p["g"] == nil ? SafeFormula("0", variables: [])! : formula("g", ["x"])
            guard let g else { return nil }
            kind = .sections(f: f, g: g, a: interval.lowerBound, b: interval.upperBound, shape: shape)
        default:
            return nil
        }
        var planes: [Plane] = []
        for entry in p["planes"]?.asArray ?? [] {
            guard case .object(let object) = entry else { return nil }
            for (index, name) in ["x", "y", "z"].enumerated() {
                if let value = object[name]?.number, value.isFinite, abs(value) <= Self.maxSpan {
                    planes.append(Plane(axis: index, value: value))
                }
            }
        }
        guard planes.count <= 3 else { return nil }
        self.init(kind: kind, planes: planes)
        // Drawn now, once: a figure that can't be built honestly falls back to 2D.
        guard GenericSolidBuilder.build(self) != nil else { return nil }
    }

    /// Beside the figure (formulas, no interface words).
    var label: String {
        func n(_ value: Double) -> String { String(format: "%g", value) }
        func show(_ formula: SafeFormula) -> String { formula.text.replacingOccurrences(of: "sqrt(x)", with: "√x") }
        switch kind {
        case .revolution(let f, let g, let axis, let a, let b):
            let curves = ["y = \(show(f))"] + (g.map { ["y = \(show($0))"] } ?? [])
            let line: String
            switch axis {
            case .horizontal(let k): line = k == 0 ? "Ox" : "y = \(n(k))"
            case .vertical(let k): line = k == 0 ? "Oy" : "x = \(n(k))"
            }
            return (curves + ["\(n(a)) ≤ x ≤ \(n(b))", "↻ \(line)"]).joined(separator: ", ")
        case .surface(let z, let x, let y):
            return "z = \(z.text), \(n(x.lowerBound)) ≤ x ≤ \(n(x.upperBound)), \(n(y.lowerBound)) ≤ y ≤ \(n(y.upperBound))"
        case .parametric(let x, let y, let z, _, _):
            return "(\(x.text), \(y.text), \(z.text))"
        case .bounded(let top, let bottom, _):
            return "\(bottom.text) ≤ z ≤ \(top.text)"
        case .sections(let f, let g, let a, let b, _):
            return "y = \(show(f)), y = \(show(g)), \(n(a)) ≤ x ≤ \(n(b))"
        }
    }
}

/// A grid of vertices in scene space (y up), rows × columns, with NaN where undefined.
/// Triangles touching an undefined vertex are left out.
struct GridMesh {
    let rows: Int
    let columns: Int
    private(set) var positions: [SIMD3<Float>]

    init(rows: Int, columns: Int, point: (Int, Int) -> SIMD3<Double>) {
        self.rows = rows
        self.columns = columns
        positions = []
        positions.reserveCapacity(rows * columns)
        for i in 0..<rows {
            for j in 0..<columns {
                let p = point(i, j)
                positions.append(SIMD3<Float>(p))
            }
        }
    }

    var finiteFraction: Double {
        guard !positions.isEmpty else { return 0 }
        return Double(positions.filter(\.isFinite).count) / Double(positions.count)
    }

    var indices: [Int32] {
        var result: [Int32] = []
        for i in 0..<(rows - 1) {
            for j in 0..<(columns - 1) {
                let v0 = i * columns + j, v1 = v0 + 1, v2 = v0 + columns, v3 = v2 + 1
                if positions[v0].isFinite, positions[v1].isFinite, positions[v2].isFinite {
                    result += [Int32(v0), Int32(v1), Int32(v2)]
                }
                if positions[v1].isFinite, positions[v3].isFinite, positions[v2].isFinite {
                    result += [Int32(v1), Int32(v3), Int32(v2)]
                }
            }
        }
        return result
    }

    var normals: [SIMD3<Float>] {
        var result: [SIMD3<Float>] = []
        result.reserveCapacity(positions.count)
        func at(_ i: Int, _ j: Int) -> SIMD3<Float>? {
            guard i >= 0, i < rows, j >= 0, j < columns else { return nil }
            let p = positions[i * columns + j]
            return p.isFinite ? p : nil
        }
        for i in 0..<rows {
            for j in 0..<columns {
                let here = at(i, j) ?? .zero
                let du = (at(i + 1, j) ?? here) - (at(i - 1, j) ?? here)
                let dv = (at(i, j + 1) ?? here) - (at(i, j - 1) ?? here)
                let n = simd_cross(du, dv)
                result.append(simd_length(n) > 1e-9 ? simd_normalize(n) : SIMD3(0, 1, 0))
            }
        }
        return result
    }

    mutating func transform(_ change: (SIMD3<Float>) -> SIMD3<Float>) {
        positions = positions.map { $0.isFinite ? change($0) : $0 }
    }

    func geometry() -> SCNGeometry {
        let safe = positions.map { $0.isFinite ? $0 : .zero }
        let vertices = SCNGeometrySource(vertices: safe.map { SCNVector3($0) })
        let normalSource = SCNGeometrySource(normals: normals.map { SCNVector3($0) })
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [vertices, normalSource], elements: [element])
    }
}

extension SIMD3 where Scalar == Float {
    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
}

/// One named piece of a generic figure; the mascot's `figureHighlight` names it.
struct GenericPiece {
    enum Look: Equatable {
        /// The solid's own outside, translucent white.
        case surface
        /// A second surface (a washer's hole, the bottom), fainter.
        case inner
        /// A flat face in the accent colour (a disc, the region, a cut plane).
        case accentFace
        /// A curve in the accent colour.
        case accentLine
        /// A plain line (the axis of revolution).
        case line
    }

    /// One of `GenericSolidBuilder.names`.
    var name: String
    var look: Look
    var mesh: GridMesh?
    var line: [SIMD3<Float>] = []
}

/// The pieces of a generic figure, in scene space (y up), centred and scaled to the
/// size of the other solids (about 4 across).
enum GenericSolidBuilder {
    /// The part names the mascot may point at, in the order a step-by-step assembly shows them.
    static let names = ["region", "curve", "curve2", "axis", "surface", "inner", "ends", "section", "cutPlane"]
    /// Other words for a part.
    static let aliases = ["disc": "section", "washer": "section", "shell": "section", "plane": "cutPlane", "solid": "surface",
                          "f": "curve", "g": "curve2", "hole": "inner", "base": "region"]

    static let curveSamples = 96
    /// The slice that travels [a, b] on the step that writes the volume's integral (`Figure3DSteps`).
    static let sweep = "sweep"
    static let sweepCount = 16
    static let turnSamples = 64
    static let gridSamples = 72

    struct Built {
        var pieces: [GenericPiece]
        /// Maths axes after centring and scaling: where x, y, z run in the scene, and their ends.
        var axes: [(start: SIMD3<Float>, end: SIMD3<Float>, name: String)]
        var order: [String] { names.filter { name in pieces.contains { $0.name == name } } }
    }

    /// nil when the figure can't be drawn honestly (too little of it defined, crossing its
    /// axis, top under bottom): the caller falls back to the 2D figure.
    static func build(_ solid: GenericSolid) -> Built? {
        var pieces: [GenericPiece]
        // Maths (x, y, z) to scene: a revolution keeps y up; the rest put z up.
        let zUp: Bool
        switch solid.kind {
        case .revolution(let f, let g, let axis, let a, let b):
            guard let built = revolution(f: f, g: g, axis: axis, a: a, b: b) else { return nil }
            pieces = built
            zUp = false
        case .surface(let z, let x, let y):
            guard let built = surface(z: z, x: x, y: y) else { return nil }
            pieces = built
            zUp = true
        case .parametric(let x, let y, let z, let u, let v):
            guard let built = parametric(x: x, y: y, z: z, u: u, v: v) else { return nil }
            pieces = built
            zUp = true
        case .bounded(let top, let bottom, let domain):
            guard let built = bounded(top: top, bottom: bottom, domain: domain) else { return nil }
            pieces = built
            zUp = true
        case .sections(let f, let g, let a, let b, let shape):
            guard let built = sections(f: f, g: g, a: a, b: b, shape: shape) else { return nil }
            pieces = built
            zUp = true
        }
        // Bounds of everything drawn.
        var low = SIMD3<Float>(repeating: .infinity), high = SIMD3<Float>(repeating: -.infinity)
        for piece in pieces {
            for p in (piece.mesh?.positions ?? []) + piece.line where p.isFinite {
                low = simd_min(low, p)
                high = simd_max(high, p)
            }
        }
        guard low.x.isFinite, high.x.isFinite else { return nil }
        // Cut planes, across the figure.
        for plane in solid.planes {
            let axis = zUp ? [0, 2, 1][plane.axis] : plane.axis
            let sign: Float = zUp && plane.axis == 1 ? -1 : 1
            let value = Float(plane.value) * sign
            let pad = (high - low) * 0.08 + 0.1
            let lo = low - pad, hi = high + pad
            let others = [0, 1, 2].filter { $0 != axis }
            let mesh = GridMesh(rows: 2, columns: 2) { i, j in
                var p = SIMD3<Double>(repeating: 0)
                p[axis] = Double(value)
                p[others[0]] = Double(i == 0 ? lo[others[0]] : hi[others[0]])
                p[others[1]] = Double(j == 0 ? lo[others[1]] : hi[others[1]])
                return p
            }
            pieces.append(GenericPiece(name: "cutPlane", look: .accentFace, mesh: mesh))
            low[axis] = min(low[axis], value)
            high[axis] = max(high[axis], value)
        }
        // The origin's axes are included when near the figure.
        let span = high - low
        let size = max(span.x, span.y, span.z, 1e-3)
        let middle = (low + high) / 2
        // A very flat or very tall figure is not squashed: the scale is the same on all axes.
        let scale = 4 / size
        func place(_ p: SIMD3<Float>) -> SIMD3<Float> { (p - middle) * scale }
        for index in pieces.indices {
            pieces[index].mesh?.transform(place)
            pieces[index].line = pieces[index].line.map(place)
        }
        // Axes through the maths origin when it is near, else through the figure's corner.
        var origin = SIMD3<Float>(0, 0, 0)
        for axis in 0..<3 where origin[axis] < low[axis] - span[axis] * 0.5 || origin[axis] > high[axis] + span[axis] * 0.5 {
            origin[axis] = low[axis]
        }
        let lowP = place(low), highP = place(high), o = place(origin)
        // Scene axes: x right, then up, then toward the viewer.
        let names = zUp ? ["x", "z", "y"] : ["x", "y", "z"]
        var axes: [(start: SIMD3<Float>, end: SIMD3<Float>, name: String)] = []
        for axis in 0..<3 {
            var start = o, end = o
            if zUp, axis == 2 {
                // Maths y runs into the screen (scene −z).
                start[axis] = max(highP[axis], o[axis]) + 0.4
                end[axis] = min(lowP[axis], o[axis]) - 0.6
            } else {
                start[axis] = min(lowP[axis], o[axis]) - 0.4
                end[axis] = max(highP[axis], o[axis]) + 0.6
            }
            axes.append((start, end, names[axis]))
        }
        return Built(pieces: pieces, axes: axes)
    }

    // MARK: Kinds

    private static func samples(_ a: Double, _ b: Double, _ count: Int) -> [Double] {
        (0...count).map { a + (b - a) * Double($0) / Double(count) }
    }

    /// The share of finite values a curve or surface must have to be drawn.
    static let minimumDefined = 0.6

    private static func revolution(f: SafeFormula, g: SafeFormula?, axis: GenericSolid.Axis, a: Double, b: Double) -> [GenericPiece]? {
        let xs = samples(a, b, curveSamples)
        let fs = xs.map { f.value(x: $0) }
        let k: Double
        switch axis {
        case .horizontal(let value): k = value
        case .vertical(let value): k = value
        }
        // Without g, the region reaches down to the x-axis.
        let gs = xs.map { x in g.map { $0.value(x: x) } ?? 0 }
        let defined = zip(fs, gs).filter { $0.0.isFinite && $0.1.isFinite }.count
        guard Double(defined) / Double(xs.count) >= minimumDefined else { return nil }
        // The region must lie on one side of the axis, or the turned solid is not what it seems.
        switch axis {
        case .horizontal:
            let sides = zip(fs, gs).flatMap { [$0.0 - k, $0.1 - k] }.filter { $0.isFinite && abs($0) > 1e-9 }
            guard sides.allSatisfy({ $0 > 0 }) || sides.allSatisfy({ $0 < 0 }) else { return nil }
        case .vertical:
            guard (a >= k - 1e-9) || (b <= k + 1e-9) else { return nil }
        }
        // Turned about the axis: a point (px, py) to scene space (y up).
        func turn(_ px: Double, _ py: Double, _ theta: Double) -> SIMD3<Double> {
            guard px.isFinite, py.isFinite else { return SIMD3(repeating: .nan) }
            switch axis {
            case .horizontal(let k): return SIMD3(px, k + (py - k) * cos(theta), (py - k) * sin(theta))
            case .vertical(let k): return SIMD3(k + (px - k) * cos(theta), py, (px - k) * sin(theta))
            }
        }
        func revolve(_ points: [SIMD2<Double>]) -> GridMesh {
            GridMesh(rows: points.count, columns: turnSamples + 1) { i, j in
                turn(points[i].x, points[i].y, 2 * .pi * Double(j) / Double(turnSamples))
            }
        }
        func segment(_ from: SIMD2<Double>, _ to: SIMD2<Double>, _ count: Int = 8) -> [SIMD2<Double>] {
            (0...count).map { from + (to - from) * Double($0) / Double(count) }
        }
        let fCurve = zip(xs, fs).map { SIMD2($0, $1) }
        let gCurve = zip(xs, gs).map { SIMD2($0, $1) }
        // A g on the axis itself turns into nothing: a disc, not a washer.
        let gIsAxis = isHorizontal(axis) && gs.allSatisfy { !$0.isFinite || abs($0 - k) < 1e-9 }
        var pieces: [GenericPiece] = []
        // The flat region, in the plane z = 0.
        pieces.append(GenericPiece(name: "region", look: .accentFace, mesh: GridMesh(rows: xs.count, columns: 2) { i, j in
            let p = j == 0 ? gCurve[i] : fCurve[i]
            return SIMD3(p.x, p.y, 0)
        }))
        pieces.append(GenericPiece(name: "curve", look: .accentLine, line: fCurve.filter { $0.x.isFinite && $0.y.isFinite }.map { SIMD3<Float>(Float($0.x), Float($0.y), 0) }))
        if g != nil {
            pieces.append(GenericPiece(name: "curve2", look: .accentLine, line: gCurve.filter { $0.x.isFinite && $0.y.isFinite }.map { SIMD3<Float>(Float($0.x), Float($0.y), 0) }))
        }
        // The axis line, a little past the region.
        let pad = (b - a) * 0.15
        switch axis {
        case .horizontal(let k):
            pieces.append(GenericPiece(name: "axis", look: .line, line: [SIMD3(Float(a - pad), Float(k), 0), SIMD3(Float(b + pad), Float(k), 0)]))
        case .vertical(let k):
            let ys = (fs + gs).filter(\.isFinite)
            let lo = min(ys.min() ?? 0, 0), hi = max(ys.max() ?? 1, 0)
            let extra = (hi - lo) * 0.15
            pieces.append(GenericPiece(name: "axis", look: .line, line: [SIMD3(Float(k), Float(lo - extra), 0), SIMD3(Float(k), Float(hi + extra), 0)]))
        }
        pieces.append(GenericPiece(name: "surface", look: .surface, mesh: revolve(fCurve)))
        if !gIsAxis { pieces.append(GenericPiece(name: "inner", look: .inner, mesh: revolve(gCurve))) }
        // The ends (discs or rings) where f and g don't meet.
        for index in [0, xs.count - 1] where fCurve[index].y.isFinite && gCurve[index].y.isFinite
            && abs(fCurve[index].y - gCurve[index].y) > 1e-6 {
            pieces.append(GenericPiece(name: "ends", look: .inner, mesh: revolve(segment(gCurve[index], fCurve[index]))))
        }
        // One cross-section halfway: a disc or washer (about y = k), a shell (about x = k).
        let mid = xs.count / 2
        if fCurve[mid].y.isFinite, gCurve[mid].y.isFinite {
            pieces.append(GenericPiece(name: "section", look: .accentFace, mesh: revolve(segment(gCurve[mid], fCurve[mid]))))
        }
        // The same slice at points along [a, b], each with its own radii: shown one after another,
        // the slice travels the interval without ever showing a wrong radius.
        for i in 0..<sweepCount {
            let index = Int((Double(i) / Double(sweepCount - 1) * Double(xs.count - 1)).rounded())
            guard fCurve[index].y.isFinite, gCurve[index].y.isFinite else { continue }
            pieces.append(GenericPiece(name: sweep, look: .accentFace, mesh: revolve(segment(gCurve[index], fCurve[index]))))
        }
        return pieces
    }

    private static func isHorizontal(_ axis: GenericSolid.Axis) -> Bool {
        if case .horizontal = axis { return true }
        return false
    }

    /// Maths (x, y, z) with z up to scene (x, z, −y).
    private static func scene(_ x: Double, _ y: Double, _ z: Double) -> SIMD3<Double> {
        guard x.isFinite, y.isFinite, z.isFinite else { return SIMD3(repeating: .nan) }
        return SIMD3(x, z, -y)
    }

    /// Values far outside the bulk (a pole) are left out rather than drawn as a spike.
    private static func trimmed(_ values: [Double]) -> (Double) -> Double {
        let sorted = values.filter(\.isFinite).sorted()
        guard sorted.count > 10 else { return { $0 } }
        let lo = sorted[Int(Double(sorted.count - 1) * 0.02)], hi = sorted[Int(Double(sorted.count - 1) * 0.98)]
        let pad = max((hi - lo) * 0.5, 1e-6)
        return { value in value >= lo - pad && value <= hi + pad ? value : .nan }
    }

    private static func surface(z: SafeFormula, x: ClosedRange<Double>, y: ClosedRange<Double>) -> [GenericPiece]? {
        let xs = samples(x.lowerBound, x.upperBound, gridSamples), ys = samples(y.lowerBound, y.upperBound, gridSamples)
        let values = xs.map { px in ys.map { py in z.value(["x": px, "y": py]) } }
        let keep = trimmed(values.flatMap { $0 })
        let mesh = GridMesh(rows: xs.count, columns: ys.count) { i, j in scene(xs[i], ys[j], keep(values[i][j])) }
        guard mesh.finiteFraction >= minimumDefined else { return nil }
        let region = GridMesh(rows: 2, columns: 2) { i, j in
            scene(i == 0 ? x.lowerBound : x.upperBound, j == 0 ? y.lowerBound : y.upperBound, 0)
        }
        return [GenericPiece(name: "region", look: .accentFace, mesh: region), GenericPiece(name: "surface", look: .surface, mesh: mesh)]
    }

    private static func parametric(x: SafeFormula, y: SafeFormula, z: SafeFormula, u: ClosedRange<Double>, v: ClosedRange<Double>) -> [GenericPiece]? {
        let us = samples(u.lowerBound, u.upperBound, gridSamples), vs = samples(v.lowerBound, v.upperBound, gridSamples)
        let mesh = GridMesh(rows: us.count, columns: vs.count) { i, j in
            let values = ["u": us[i], "v": vs[j]]
            let p = scene(x.value(values), y.value(values), z.value(values))
            return simd_reduce_max(simd_abs(p)) <= GenericSolid.maxSpan ? p : SIMD3(repeating: .nan)
        }
        guard mesh.finiteFraction >= minimumDefined else { return nil }
        return [GenericPiece(name: "surface", look: .surface, mesh: mesh)]
    }

    private static func bounded(top: SafeFormula, bottom: SafeFormula, domain: GenericSolid.Domain) -> [GenericPiece]? {
        let n = gridSamples / 2
        // (s, t) ∈ [0, 1]² onto the base.
        func base(_ s: Double, _ t: Double) -> (Double, Double) {
            let x = domain.x.lowerBound + (domain.x.upperBound - domain.x.lowerBound) * s
            if let y = domain.y { return (x, y.lowerBound + (y.upperBound - y.lowerBound) * t) }
            let low = domain.yLow?.value(x: x) ?? .nan, high = domain.yHigh?.value(x: x) ?? .nan
            return (x, low + (high - low) * t)
        }
        var crossings = 0, checked = 0
        for i in 0...n {
            for j in 0...n {
                let (x, y) = base(Double(i) / Double(n), Double(j) / Double(n))
                let t = top.value(["x": x, "y": y]), b = bottom.value(["x": x, "y": y])
                guard t.isFinite, b.isFinite else { continue }
                checked += 1
                if t < b - 1e-9 { crossings += 1 }
            }
        }
        // Top under bottom: not the solid the formulas say.
        guard checked > 0, crossings == 0 else { return nil }
        if domain.y == nil {
            let flipped = (0...n).contains { i in
                let x = base(Double(i) / Double(n), 0).0
                return (domain.yHigh?.value(x: x) ?? 0) < (domain.yLow?.value(x: x) ?? 0) - 1e-9
            }
            guard !flipped else { return nil }
        }
        func sheet(_ formula: SafeFormula) -> GridMesh {
            GridMesh(rows: n + 1, columns: n + 1) { i, j in
                let (x, y) = base(Double(i) / Double(n), Double(j) / Double(n))
                return scene(x, y, formula.value(["x": x, "y": y]))
            }
        }
        let topSheet = sheet(top), bottomSheet = sheet(bottom)
        guard topSheet.finiteFraction >= minimumDefined, bottomSheet.finiteFraction >= minimumDefined else { return nil }
        var pieces = [
            GenericPiece(name: "region", look: .accentFace, mesh: GridMesh(rows: n + 1, columns: n + 1) { i, j in
                let (x, y) = base(Double(i) / Double(n), Double(j) / Double(n))
                return scene(x, y, 0)
            }),
            GenericPiece(name: "surface", look: .surface, mesh: topSheet),
            GenericPiece(name: "inner", look: .inner, mesh: bottomSheet),
        ]
        // The four walls, from bottom to top along the base's edges.
        let edges: [(Double) -> (Double, Double)] = [{ (0, $0) }, { (1, $0) }, { ($0, 0) }, { ($0, 1) }]
        for edge in edges {
            pieces.append(GenericPiece(name: "ends", look: .inner, mesh: GridMesh(rows: n + 1, columns: 2) { i, j in
                let (s, t) = edge(Double(i) / Double(n))
                let (x, y) = base(s, t)
                return scene(x, y, (j == 0 ? bottom : top).value(["x": x, "y": y]))
            }))
        }
        return pieces
    }

    private static func sections(f: SafeFormula, g: SafeFormula, a: Double, b: Double, shape: GenericSolid.SectionShape) -> [GenericPiece]? {
        let xs = samples(a, b, curveSamples)
        let widths = xs.map { f.value(x: $0) - g.value(x: $0) }
        let defined = widths.filter(\.isFinite)
        guard Double(defined.count) / Double(xs.count) >= minimumDefined,
              defined.allSatisfy({ $0 >= -1e-9 }) || defined.allSatisfy({ $0 <= 1e-9 }) else { return nil }
        /// The section's outline, t ∈ [0, 1], as (across from g, height) for width w.
        func outline(_ w: Double, _ t: Double) -> (Double, Double) {
            switch shape {
            case .square:
                // Standing up from the base whichever side g lies (height |w|, as the other shapes).
                let side = abs(w)
                if t < 1.0 / 3 { return (0, 3 * t * side) }
                if t < 2.0 / 3 { return ((3 * t - 1) * w, side) }
                return (w, (3 - 3 * t) * side)
            case .semicircle:
                let angle = Double.pi * (1 - t)
                return (w / 2 + w / 2 * cos(angle), abs(w) / 2 * sin(angle))
            case .triangle:
                return (t * w, abs(w) * 3.0.squareRoot() / 2 * (1 - abs(2 * t - 1)))
            }
        }
        let steps = 48
        let mesh = GridMesh(rows: xs.count, columns: steps + 1) { i, j in
            let x = xs[i], w = widths[i]
            let (across, height) = outline(w, Double(j) / Double(steps))
            return scene(x, g.value(x: x) + across, height)
        }
        let base = GridMesh(rows: xs.count, columns: 2) { i, j in
            let x = xs[i]
            return scene(x, (j == 0 ? g : f).value(x: x), 0)
        }
        let mid = xs.count / 2
        func slice(at index: Int) -> GridMesh {
            GridMesh(rows: steps + 1, columns: 2) { i, j in
                let x = xs[index], w = widths[index]
                let (across, height) = j == 0 ? (w / 2, 0.0) : outline(w, Double(i) / Double(steps))
                return scene(x, g.value(x: x) + across, height)
            }
        }
        let section = slice(at: mid)
        let travelling = (0..<sweepCount).map { i in
            GenericPiece(name: sweep, look: .accentFace, mesh: slice(at: Int((Double(i) / Double(sweepCount - 1) * Double(xs.count - 1)).rounded())))
        }
        func curve(_ formula: SafeFormula) -> [SIMD3<Float>] {
            xs.compactMap { x in
                let p = SIMD3<Float>(scene(x, formula.value(x: x), 0))
                return p.isFinite ? p : nil
            }
        }
        return [
            GenericPiece(name: "region", look: .accentFace, mesh: base),
            GenericPiece(name: "curve", look: .accentLine, line: curve(f)),
            GenericPiece(name: "curve2", look: .accentLine, line: curve(g)),
            GenericPiece(name: "surface", look: .surface, mesh: mesh),
            GenericPiece(name: "section", look: .accentFace, mesh: section),
        ] + travelling
    }
}

/// The SceneKit nodes of a generic figure and what a mascot step does to them: the part it
/// is about stands out (the others dim), and `assembleStep` shows the parts one by one.
final class GenericFigure3DController {
    let root = SCNNode()
    private let order: [String]
    private var nodes: [String: [SCNNode]] = [:]
    private var applied: Figure3DStepHooks??

    init(solid: GenericSolid) {
        let built = GenericSolidBuilder.build(solid)
        order = built?.order ?? []
        guard let built else { return }
        let accent = NSColor.controlAccentColor
        let muted = Figure3DScene.flatMaterial(NSColor(white: 1, alpha: 0.75))
        for axis in built.axes {
            root.addChildNode(Figure3DScene.segment(from: axis.start, to: axis.end, radius: 0.012, material: muted))
            let head = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.06, height: 0.2))
            head.geometry?.materials = [muted]
            head.simdPosition = axis.end
            head.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(axis.end - axis.start))
            root.addChildNode(head)
            root.addChildNode(Figure3DScene.label(axis.name, at: axis.end + simd_normalize(axis.end - axis.start) * 0.35, material: muted))
        }
        for piece in built.pieces {
            let node: SCNNode
            if let mesh = piece.mesh {
                let geometry = mesh.geometry()
                let material = SCNMaterial()
                switch piece.look {
                case .surface:
                    material.diffuse.contents = NSColor.white
                    material.transparency = 0.5
                case .inner:
                    material.diffuse.contents = NSColor.white
                    material.transparency = 0.28
                case .accentFace:
                    material.diffuse.contents = accent
                    material.transparency = piece.name == "region" ? 0.35 : piece.name == "cutPlane" ? 0.28 : 0.55
                case .accentLine, .line:
                    material.diffuse.contents = accent
                }
                material.specular.contents = NSColor(white: 1, alpha: 0.4)
                material.isDoubleSided = true
                material.writesToDepthBuffer = false
                material.blendMode = .alpha
                geometry.materials = [material]
                node = SCNNode(geometry: geometry)
                node.renderingOrder = piece.look == .surface ? 4 : piece.look == .inner ? 2 : 5
            } else {
                node = SCNNode()
                let material = Figure3DScene.flatMaterial(piece.look == .line ? NSColor(white: 1, alpha: 0.9) : accent)
                let radius: CGFloat = piece.look == .line ? 0.02 : 0.035
                for (start, end) in zip(piece.line, piece.line.dropFirst()) where simd_distance(start, end) > 1e-5 {
                    node.addChildNode(Figure3DScene.segment(from: start, to: end, radius: radius, material: material))
                }
                node.renderingOrder = 6
            }
            node.name = piece.name
            root.addChildNode(node)
            nodes[piece.name, default: []].append(node)
        }
        // The travelling slices wait for the step that writes the integral.
        for node in nodes[GenericSolidBuilder.sweep] ?? [] { node.opacity = 0 }
    }

    var isEmpty: Bool { order.isEmpty }

    /// The part a step names, through the aliases; nil for none or an unknown one.
    /// The slice travels from a to b, one exact slice after another, and the solid fills in behind it;
    /// with Reduce Motion, three slices fade in in place.
    private func playSweep(_ on: Bool, reduceMotion: Bool) {
        let slices = nodes[GenericSolidBuilder.sweep] ?? []
        for node in slices { node.removeAllActions(); node.opacity = 0 }
        guard on, !slices.isEmpty else { return }
        if reduceMotion {
            for index in [0, slices.count / 2, slices.count - 1] { slices[index].runAction(.fadeOpacity(to: 0.8, duration: 0.3)) }
            return
        }
        let step = 1.8 / Double(slices.count)
        for (index, node) in slices.enumerated() {
            let isLast = index == slices.count - 1
            node.runAction(.sequence([
                .wait(duration: step * Double(index)),
                .fadeOpacity(to: 0.9, duration: step * 0.4),
                isLast ? .wait(duration: 0) : .wait(duration: step * 0.6),
                isLast ? .wait(duration: 0) : .fadeOpacity(to: 0, duration: step * 0.6),
            ]))
        }
        for node in nodes["surface"] ?? [] {
            node.opacity = 0.15
            node.runAction(.fadeOpacity(to: 1, duration: 1.8))
        }
    }

    func part(named name: String?) -> String? {
        guard let name else { return nil }
        let key = GenericSolidBuilder.aliases[name] ?? name
        return order.contains(key) ? key : nil
    }

    func apply(hooks: Figure3DStepHooks?, reduceMotion: Bool) {
        if let applied, applied == hooks { return }
        applied = .some(hooks)
        let sweeping = CircuitMerge.ids(in: hooks?.highlight).contains(GenericSolidBuilder.sweep)
        playSweep(sweeping, reduceMotion: reduceMotion)
        let count = min(max(hooks?.assembleUpTo ?? order.count, 1), order.count)
        let visible = Set(order.prefix(count))
        // "curve,section" names two parts.
        let highlighted = Set(CircuitMerge.ids(in: hooks?.highlight).compactMap { part(named: $0) }.filter(visible.contains))
        let duration = reduceMotion ? 0 : 0.35
        for (name, list) in nodes where name != GenericSolidBuilder.sweep && !(sweeping && name == "surface") {
            for node in list {
                let shows = visible.contains(name)
                if shows, node.isHidden {
                    node.opacity = 0
                    node.isHidden = false
                }
                let target: CGFloat = !shows ? 0 : (highlighted.isEmpty || highlighted.contains(name) ? 1 : 0.3)
                node.runAction(.sequence([
                    .fadeOpacity(to: target, duration: duration),
                    .run { if !shows { $0.isHidden = true } },
                ]))
            }
        }
    }
}

/// A drawn solid against the solution's answer: the app integrates the solid it will draw
/// and the answer must give the same volume, so a solid turned about the wrong axis or
/// missing a curve is never shown.
enum SolidCheck {
    /// The volume of the solid, by Simpson's rule; nil for a surface (no volume) or when undefined.
    static func volume(_ solid: GenericSolid) -> Double? {
        func simpson(_ a: Double, _ b: Double, _ n: Int = 400, _ f: (Double) -> Double) -> Double? {
            let h = (b - a) / Double(n)
            var sum = 0.0
            for i in 0...n {
                let value = f(a + Double(i) * h)
                guard value.isFinite else { return nil }
                sum += value * (i == 0 || i == n ? 1 : i % 2 == 1 ? 4 : 2)
            }
            return sum * h / 3
        }
        switch solid.kind {
        case .revolution(let f, let g, let axis, let a, let b):
            switch axis {
            case .horizontal(let k):
                return simpson(a, b) { x in
                    let outer = abs(f.value(x: x) - k), inner = abs((g?.value(x: x) ?? 0) - k)
                    return Double.pi * abs(outer * outer - inner * inner)
                }
            case .vertical(let k):
                return simpson(a, b) { x in 2 * .pi * abs(x - k) * abs(f.value(x: x) - (g?.value(x: x) ?? 0)) }
            }
        case .bounded(let top, let bottom, let domain):
            return simpson(domain.x.lowerBound, domain.x.upperBound, 200) { x in
                let low = domain.y?.lowerBound ?? domain.yLow?.value(x: x) ?? .nan
                let high = domain.y?.upperBound ?? domain.yHigh?.value(x: x) ?? .nan
                guard low.isFinite, high.isFinite else { return .nan }
                if abs(high - low) < 1e-12 { return 0 }
                return simpson(low, high, 200) { y in top.value(["x": x, "y": y]) - bottom.value(["x": x, "y": y]) } ?? .nan
            }
        case .sections(let f, let g, let a, let b, let shape):
            return simpson(a, b) { x in
                let w = f.value(x: x) - g.value(x: x)
                switch shape {
                case .square: return w * w
                case .semicircle: return Double.pi * w * w / 8
                case .triangle: return 3.0.squareRoot() / 4 * w * w
                }
            }
        case .surface, .parametric:
            return nil
        }
    }

    /// The values an answer gives ("V = 7π/15 (unidades de volume)", "V = 8π ≈ 25,13", "4\\pi", "8π u.v."): each
    /// right-hand side read as a formula, and any decimal after ≈.
    static func values(in answer: String) -> [Double] { readings(in: answer).map(\.value) }

    /// Each value, and whether it is rounded (written after ≈).
    static func readings(in answer: String) -> [(value: Double, rounded: Bool)] {
        var text = answer
        // Words in \text{} / \mathrm{} are units ("u.v.", "cm^3"), never part of the value.
        text = text.replacingOccurrences(of: #"\\(?:text|mathrm|textrm|operatorname)\s*\{[^}]*\}"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\(?:dfrac|tfrac|cfrac)(?![A-Za-z])"#, with: #"\\frac"#, options: .regularExpression)
        for (from, to) in [("\\pi", "π"), ("\\frac{", "("), ("}{", ")/("), ("\\,", " "), ("\\;", " "), ("\\ ", " "), ("\\!", ""),
                           ("\\cdot", "*"), ("\\times", "*"), ("\\approx", "≈"), ("\\left", ""), ("\\right", ""),
                           ("{", "("), ("}", ")"), ("−", "-"), ("$", "")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        var found: [(value: Double, rounded: Bool)] = []
        let scanner = text.unicodeScalars
        var pieces: [(String, Bool)] = []
        var current = "", rounded = false, started = false
        for scalar in scanner {
            if scalar == "=" || scalar == "≈" {
                if started { pieces.append((current, rounded)) }
                current = ""; rounded = scalar == "≈"; started = true
            } else {
                current.unicodeScalars.append(scalar)
            }
        }
        if started { pieces.append((current, rounded)) }
        for (piece, isRounded) in pieces {
            // Without the units or a bracketed remark ("(unidades de volume)", "cubic units.", "u.v.", "cm³").
            var formula = piece.replacingOccurrences(of: #"\s*\((?=\s*[A-Za-zÀ-ú≈]).*$"#, with: "", options: .regularExpression)
            formula = formula.replacingOccurrences(of: #"\s+(?!sqrt|pi\b)[A-Za-zÀ-ú]{2,}.*$"#, with: "", options: .regularExpression)
            formula = formula.replacingOccurrences(of: #"\s+[A-Za-z]\.\s*[A-Za-z]\..*$"#, with: "", options: .regularExpression)
            formula = formula.trimmingCharacters(in: CharacterSet(charactersIn: " .,;"))
            if let value = SafeFormula(formula.replacingOccurrences(of: "π", with: "pi"), variables: [])?.value([:]), value.isFinite {
                found.append((value, isRounded))
            }
        }
        return found
    }

    /// The axis of rotation the statement names ("em torno do eixo Oy", "about the line y = -1"), if one.
    static func axis(in statement: String) -> GenericSolid.Axis? {
        let folded = statement.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
            .replacingOccurrences(of: "−", with: "-")
        func number(after pattern: String) -> Double? {
            guard let range = folded.range(of: pattern + #"\s*=\s*(-?\d+(?:[.,]\d+)?)"#, options: .regularExpression) else { return nil }
            let text = folded[range].split(separator: "=").last.map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".") }
            return text.flatMap(Double.init)
        }
        let around = #"(em torno d[ao]|about|around|rotating .{0,40}about|rotacao .{0,40}em torno d[ao])\s+"#
        if let k = number(after: around + #"(the\s+)?(reta|line)\s+y"#) { return .horizontal(k) }
        if let k = number(after: around + #"(the\s+)?(reta|line)\s+x"#) { return .vertical(k) }
        if folded.range(of: around + #"(eixo\s+(oy|dos\s+yy|y)|(the\s+)?y-axis)"#, options: .regularExpression) != nil { return .vertical(0) }
        if folded.range(of: around + #"(eixo\s+(ox|dos\s+xx|x)|(the\s+)?x-axis)"#, options: .regularExpression) != nil { return .horizontal(0) }
        return nil
    }

    /// A revolution about another axis than the statement names, turned about that one when
    /// its volume then is the answer's; nil when that does not make it agree.
    static func repaired(_ solid: GenericSolid, statement: String, answer: String) -> GenericSolid? {
        guard case .revolution(let f, let g, let axis, let a, let b) = solid.kind, let named = Self.axis(in: statement), named != axis else { return nil }
        let turned = GenericSolid(kind: .revolution(f: f, g: g, axis: named, a: a, b: b), planes: solid.planes)
        guard GenericSolidBuilder.build(turned) != nil, agrees(turned, answer: answer) == true else { return nil }
        return turned
    }

    /// true: it matches; false: the answer gives a different volume; nil: nothing to check.
    static func agrees(_ solid: GenericSolid, answer: String) -> Bool? {
        guard let measured = volume(solid), measured > 0 else { return nil }
        return agrees(volume: measured, answer: answer)
    }

    /// A fixed solid (cone, sphere, torus…) against an answer about its volume: true, false, or nil when the
    /// figure is checked elsewhere or the answer is not a volume (an area, a radius).
    static func agrees(_ spec: Figure3DSpec, answer: String) -> Bool? {
        if case .generic(let solid) = spec.shape { return agrees(solid, answer: answer) }
        let volumes = spec.volumes.filter { $0.isFinite && $0 > 0 }
        let folded = answer.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        guard !volumes.isEmpty, answer.range(of: #"\bV\s*(_\{?\w+\}?)?\s*="#, options: .regularExpression) != nil || folded.contains("volume") else { return nil }
        let verdicts = volumes.map { agrees(volume: $0, answer: answer) }
        if verdicts.contains(true) { return true }
        return verdicts.contains(false) ? false : nil
    }

    /// true: the answer gives this volume; false: only other values; nil: none to check.
    static func agrees(volume measured: Double, answer: String) -> Bool? {
        let given = readings(in: answer).filter { $0.value > 0 }
        guard !given.isEmpty else { return nil }
        // The decimal after ≈ is rounded: 2 % for it, 0.5 % otherwise.
        return given.contains { abs($0.value - measured) <= ($0.rounded ? 0.02 : 0.005) * measured }
    }
}
