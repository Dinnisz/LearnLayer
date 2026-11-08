//
//  Space3D.swift
//  LearnLayer
//

import AppKit
import SceneKit
import simd

/// Analytic geometry in space (Oxyz: points, a solid's edges, a line and a plane) as a real 3D
/// figure the mascot can raise and turn, with every derived thing worked out by the app: where
/// the line meets the plane, the plane's normal, the foot of the perpendicular from a point.
/// Axes as Portuguese textbooks draw them: Ox toward the student, Oy to the right, Oz up.
struct Space3DScene {
    /// The names a step can light: point names ("A"), edges ("AB"), and these.
    static let line = "line", plane = "plane", normal = "normal", intersection = "intersection"

    let figure: SpaceFigure
    /// Where the line meets the plane, when it does at one point.
    let intersection: Vector3?

    init?(_ figure: SpaceFigure) {
        guard let figure = figure.validated() else { return nil }
        self.figure = figure
        intersection = Self.meet(figure.line, figure.plane)
    }

    /// The point of the line on the plane; nil when parallel (or either is missing).
    static func meet(_ line: SpaceFigure.Line?, _ plane: SpaceFigure.Plane?) -> Vector3? {
        guard let line, let plane, let p = Vector3(line.point), let d = Vector3(line.direction),
              let q = Vector3(plane.point), let n = Vector3(plane.normal) else { return nil }
        let denominator = n.dot(d)
        guard abs(denominator) > 1e-9 * max(n.length * d.length, 1e-12) else { return nil }
        let k = n.dot(q - p) / denominator
        let point = p + d * k
        return [point.x, point.y, point.z].allSatisfy(\.isFinite) ? point : nil
    }

    /// The part names this figure has, in the order an assembly shows them.
    var parts: [String] {
        var names = figure.points.map(\.name) + (figure.edges ?? [])
        if figure.line != nil { names.append(Self.line) }
        if figure.plane != nil { names += [Self.plane, Self.normal] }
        if intersection != nil { names.append(Self.intersection) }
        return names
    }

    /// The box the figure is drawn in: every point and the origin, padded.
    var bounds: (low: Vector3, high: Vector3) {
        var points = figure.points.map(\.vector) + [Vector3(0, 0, 0)]
        if let intersection { points.append(intersection) }
        if let line = figure.line, let p = Vector3(line.point) { points.append(p) }
        if let plane = figure.plane, let q = Vector3(plane.point) { points.append(q) }
        var low = points[0], high = points[0]
        for p in points {
            low = Vector3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
            high = Vector3(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z))
        }
        let span = max(high.x - low.x, high.y - low.y, high.z - low.z, 1)
        let pad = span * 0.2
        return (low - Vector3(pad, pad, pad), high + Vector3(pad, pad, pad))
    }

    /// The plane cut to the box: a convex polygon (3 to 6 corners), or nil.
    func planePolygon() -> [Vector3]? {
        guard let plane = figure.plane, let q = Vector3(plane.point), let n = Vector3(plane.normal) else { return nil }
        let (low, high) = bounds
        let corners = (0..<8).map { i in
            Vector3(i & 1 == 0 ? low.x : high.x, i & 2 == 0 ? low.y : high.y, i & 4 == 0 ? low.z : high.z)
        }
        var hits: [Vector3] = []
        for a in 0..<8 {
            for bit in [1, 2, 4] where a & bit == 0 {
                let b = a | bit
                let da = n.dot(corners[a] - q), db = n.dot(corners[b] - q)
                if abs(da) < 1e-12 { hits.append(corners[a]) }
                if da * db < 0 {
                    let t = da / (da - db)
                    hits.append(corners[a] + (corners[b] - corners[a]) * t)
                }
            }
        }
        var unique: [Vector3] = []
        for hit in hits where !unique.contains(where: { ($0 - hit).length < 1e-9 }) { unique.append(hit) }
        guard unique.count >= 3 else { return nil }
        let centre = unique.reduce(Vector3(0, 0, 0), +) * (1 / Double(unique.count))
        // Round the normal, from a first direction in the plane.
        let u = (unique[0] - centre)
        let v = n.cross(u)
        return unique.sorted { atan2(($0 - centre).dot(v), ($0 - centre).dot(u)) < atan2(($1 - centre).dot(v), ($1 - centre).dot(u)) }
    }

    /// The line cut to the box: its two ends, or nil.
    func lineSegment() -> (Vector3, Vector3)? {
        guard let line = figure.line, let p = Vector3(line.point), let d = Vector3(line.direction), d.length > 1e-12 else { return nil }
        let (low, high) = bounds
        var from = -Double.infinity, to = Double.infinity
        for axis in 0..<3 {
            let start = p[axis], step = d[axis]
            let lo = axis == 0 ? low.x : axis == 1 ? low.y : low.z
            let hi = axis == 0 ? high.x : axis == 1 ? high.y : high.z
            if abs(step) < 1e-12 {
                guard start >= lo, start <= hi else { return nil }
                continue
            }
            let t1 = (lo - start) / step, t2 = (hi - start) / step
            from = max(from, min(t1, t2))
            to = min(to, max(t1, t2))
        }
        guard from < to, from.isFinite, to.isFinite else { return nil }
        return (p + d * from, p + d * to)
    }

    /// Maths (x, y, z) to scene: x toward the viewer, y right, z up.
    static func scene(_ p: Vector3) -> SIMD3<Float> { SIMD3(Float(p.y), Float(p.z), Float(p.x)) }
}

/// The SceneKit nodes of a space figure and what a step does to them: the parts it names stand
/// out (the others dim); the normal and the meeting point show only on the steps that name them.
final class Space3DController {
    let root = SCNNode()
    private let model: Space3DScene
    private var nodes: [String: [SCNNode]] = [:]
    /// Shown only when a step names them.
    private let onDemand: Set<String> = [Space3DScene.normal, Space3DScene.intersection]
    private var applied: Figure3DStepHooks??

    init(model: Space3DScene) {
        self.model = model
        let accent = NSColor.controlAccentColor
        let muted = Figure3DScene.flatMaterial(NSColor(white: 1, alpha: 0.6))
        let white = Figure3DScene.flatMaterial(NSColor(white: 1, alpha: 0.95))
        let blue = Figure3DScene.flatMaterial(accent)
        let (low, high) = model.bounds
        let span = max(high.x - low.x, high.y - low.y, high.z - low.z, 1e-6)
        let scale = Float(4 / span)
        let middle = Space3DScene.scene((low + high) * 0.5)
        func place(_ p: Vector3) -> SIMD3<Float> { (Space3DScene.scene(p) - middle) * scale }
        func add(_ node: SCNNode, as name: String) {
            node.name = name
            root.addChildNode(node)
            nodes[name, default: []].append(node)
        }

        // Axes through the origin, to the edge of the box.
        let origin = place(Vector3(0, 0, 0))
        let ends: [(Vector3, String)] = [(Vector3(high.x, 0, 0), "x"), (Vector3(0, high.y, 0), "y"), (Vector3(0, 0, high.z), "z")]
        for (end, name) in ends {
            let tip = place(end)
            guard simd_distance(tip, origin) > 0.2 else { continue }
            root.addChildNode(Figure3DScene.segment(from: origin, to: tip, radius: 0.012, material: muted))
            let head = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.06, height: 0.2))
            head.geometry?.materials = [muted]
            head.simdPosition = tip
            head.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(tip - origin))
            root.addChildNode(head)
            root.addChildNode(Figure3DScene.label(name, at: tip + simd_normalize(tip - origin) * 0.3, material: muted))
        }
        // "O" only when no named point already sits there.
        if !model.figure.points.contains(where: { $0.vector.length < 1e-9 }) {
            root.addChildNode(Figure3DScene.label("O", at: origin + SIMD3(-0.25, -0.25, 0), material: muted))
        }

        // The plane, translucent, cut to the box.
        if let polygon = model.planePolygon() {
            let points = polygon.map(place)
            let centre = points.reduce(SIMD3<Float>(repeating: 0), +) / Float(points.count)
            let vertices = [centre] + points
            var indices: [Int32] = []
            for i in 0..<points.count { indices += [0, Int32(i + 1), Int32((i + 1) % points.count + 1)] }
            let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices.map { SCNVector3($0) })],
                                       elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
            let material = SCNMaterial()
            material.diffuse.contents = accent
            material.transparency = 0.13
            material.isDoubleSided = true
            material.writesToDepthBuffer = false
            material.lightingModel = .constant
            geometry.materials = [material]
            let sheet = SCNNode(geometry: geometry)
            sheet.renderingOrder = 2
            add(sheet, as: Space3DScene.plane)
            if let name = model.figure.plane?.name, !name.isEmpty, let corner = points.max(by: { $0.y < $1.y }) {
                add(Figure3DScene.label(name, at: corner + SIMD3(0, 0.25, 0), material: blue), as: Space3DScene.plane)
            }
            // The normal, from the middle of the sheet, one unit long in the figure.
            if let plane = model.figure.plane, let n = Vector3(plane.normal) {
                let direction = simd_normalize(Space3DScene.scene(n))
                let tip = centre + direction * 1.1
                add(Figure3DScene.segment(from: centre, to: tip, radius: 0.025, material: blue), as: Space3DScene.normal)
                let head = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.08, height: 0.22))
                head.geometry?.materials = [blue]
                head.simdPosition = tip
                head.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: direction)
                add(head, as: Space3DScene.normal)
            }
        }
        // The solid's edges.
        let named = SpaceFigure.namedVectors(model.figure.points)
        for edge in model.figure.edges ?? [] {
            guard let (a, b) = SpaceFigure.ends(of: edge, in: named) else { continue }
            add(Figure3DScene.segment(from: place(a), to: place(b), radius: 0.02, material: white), as: edge)
        }
        // The line, across the box.
        if let (a, b) = model.lineSegment() {
            add(Figure3DScene.segment(from: place(a), to: place(b), radius: 0.025, material: blue), as: Space3DScene.line)
            if let name = model.figure.line?.name, !name.isEmpty {
                add(Figure3DScene.label(name, at: place(b) + SIMD3(0, 0.25, 0), material: blue), as: Space3DScene.line)
            }
        }
        // The named points.
        for point in model.figure.points {
            let at = place(point.vector)
            let dot = SCNNode(geometry: SCNSphere(radius: 0.06))
            dot.geometry?.materials = [white]
            dot.simdPosition = at
            add(dot, as: point.name)
            add(Figure3DScene.label(point.name, at: at + SIMD3(0.18, 0.2, 0), material: white), as: point.name)
        }
        // Where the line meets the plane.
        if let meet = model.intersection {
            let dot = SCNNode(geometry: SCNSphere(radius: 0.09))
            dot.geometry?.materials = [blue]
            dot.simdPosition = place(meet)
            add(dot, as: Space3DScene.intersection)
        }
        for name in onDemand { nodes[name]?.forEach { $0.opacity = 0 } }
        applied = .some(nil)
    }

    /// A step's names ("A,plane", "AB") through the parts this figure has; unknown names are ignored.
    func parts(named text: String?) -> Set<String> {
        Set(CircuitMerge.ids(in: text).filter { nodes[$0] != nil })
    }

    func apply(hooks: Figure3DStepHooks?, reduceMotion: Bool) {
        if let applied, applied == hooks { return }
        applied = .some(hooks)
        let lit = parts(named: hooks?.highlight)
        let duration = reduceMotion ? 0 : 0.3
        for (name, list) in nodes {
            let isOnDemand = onDemand.contains(name)
            let shows = !isOnDemand || lit.contains(name)
            let target: CGFloat = !shows ? 0 : (lit.isEmpty || lit.contains(name) ? 1 : 0.3)
            for node in list {
                node.runAction(.fadeOpacity(to: target, duration: duration))
            }
        }
    }
}

extension SpaceFigure {
    /// The solid's edges when the solver gave none, from the statement and the points themselves:
    /// "pirâmide [ABCDV]" is its base's cycle and the apex to each corner; eight points of a box with
    /// faces on the axes' planes (a cube, a cuboid) are its twelve edges. Only edges between named points.
    func inferringEdges(statement: String) -> SpaceFigure {
        guard (edges ?? []).isEmpty else { return self }
        var figure = self
        let names = Set(points.map(\.name))
        let folded = statement.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        // [ABCDV]: the solid's name lists its vertices.
        let brackets = (try? NSRegularExpression(pattern: #"\[([A-Z](?:[A-Z]){2,9})\]"#))?
            .matches(in: statement, range: NSRange(statement.startIndex..., in: statement))
            .compactMap { Range($0.range(at: 1), in: statement).map { statement[$0].map(String.init) } } ?? []
        for letters in brackets where letters.allSatisfy(names.contains) {
            if folded.contains("piramide") || folded.contains("pyramid"), letters.count >= 4 {
                // The apex is the vertex off the others' plane: last in [ABCDV], first in [VABCD].
                let at = Dictionary(points.map { ($0.name, $0.vector) }, uniquingKeysWith: { first, _ in first })
                // A base is flat: every corner on the plane of its first three.
                func isFlat(_ base: [String]) -> Bool {
                    let corners = base.compactMap { at[$0] }
                    guard corners.count == base.count, corners.count >= 3 else { return false }
                    let n = (corners[1] - corners[0]).cross(corners[2] - corners[0])
                    guard n.length > 1e-9 else { return false }
                    return corners.allSatisfy { abs(($0 - corners[0]).dot(n)) <= 1e-6 * n.length * max(1, ($0 - corners[0]).length) }
                }
                let apexFirst = !isFlat(Array(letters.dropLast())) && isFlat(Array(letters.dropFirst()))
                let base = apexFirst ? Array(letters.dropFirst()) : Array(letters.dropLast())
                let apex = apexFirst ? letters[0] : letters.last!
                figure.edges = zip(base, base.dropFirst() + [base[0]]).map { $0 + $1 } + base.map { apex + $0 }
                return figure
            }
        }
        // A box with faces on the axes' planes: corners that differ in one coordinate only.
        if points.count == 8 {
            var found: [String] = []
            for (i, a) in points.enumerated() {
                for b in points[(i + 1)...] {
                    let d = b.vector - a.vector
                    let moving = [d.x, d.y, d.z].filter { abs($0) > 1e-9 }.count
                    if moving == 1 { found.append(a.name + b.name) }
                }
            }
            if found.count == 12 { figure.edges = found }
        }
        return figure
    }
}
