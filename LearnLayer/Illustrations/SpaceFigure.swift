//
//  SpaceFigure.swift
//  LearnLayer
//

import SwiftUI

/// Points, a line and a plane in an Oxyz frame, from the question's data:
/// the app checks each against the others and draws what holds in a small
/// 3D view the student can turn a little.
struct SpaceFigure: Codable, Equatable {
    var points: [Vertex]
    /// Edges between named points ("AB", "BC"…), e.g. a solid's.
    var edges: [String]?
    var line: Line?
    var plane: Plane?

    struct Vertex: Codable, Equatable {
        var name: String
        var x: Double
        var y: Double
        var z: Double

        var vector: Vector3 { Vector3(x, y, z) }
    }

    /// point + k·direction.
    struct Line: Codable, Equatable {
        var name: String?
        var point: [Double]
        var direction: [Double]
        /// Named points the line passes through, checked.
        var through: [String]?
        /// The step (from 1) that brings it in; nil from the start.
        var step: Int?
    }

    /// normal · (X − point) = 0.
    struct Plane: Codable, Equatable {
        var name: String?
        var normal: [Double]
        var point: [Double]
        var through: [String]?
        var step: Int?
    }

    /// Only what checks out: finite points, edges between known points, a
    /// line through the points it names, a plane holding the points it
    /// names. Nil when nothing is left to draw. A rectangular box named by
    /// some of A…H is completed from the corners the data already fixes.
    func validated() -> SpaceFigure? {
        var figure = fillingRectangularBox()
        // "O" is the origin, drawn once beside A. A point of that name is a
        // second mark, and in this projection it lands inside the box.
        figure.points = figure.points.filter {
            [$0.x, $0.y, $0.z].allSatisfy(\.isFinite) && !$0.name.isEmpty && $0.name != "O"
        }
        let named = Dictionary(figure.points.map { ($0.name, $0.vector) }, uniquingKeysWith: { first, _ in first })
        let scale = max(1, figure.points.map { $0.vector.length }.max() ?? 1)
        figure.edges = figure.edges?.filter { Self.ends(of: $0, in: named) != nil }
        if var line = figure.line {
            let known = (line.through ?? []).compactMap { named[$0] }
            if known.count >= 2, (known[1] - known[0]).length > 1e-9 {
                // The named points are the line. A direction that misses them
                // is replaced by the segment they actually determine.
                let a = known[0], b = known[1]
                line.point = [a.x, a.y, a.z]
                line.direction = [b.x - a.x, b.y - a.y, b.z - a.z]
                if line.name == nil || line.name?.isEmpty == true {
                    line.name = (line.through ?? []).prefix(2).joined()
                }
                figure.line = line
            } else {
                let ok: Bool = {
                    guard let p = Vector3(line.point), let d = Vector3(line.direction), d.length > 1e-9 else { return false }
                    return (line.through ?? []).allSatisfy { name in
                        guard let q = named[name] else { return false }
                        return (q - p).cross(d).length <= 1e-6 * scale * d.length + 1e-9
                    }
                }()
                if !ok { figure.line = nil }
            }
        }
        if let plane {
            let ok: Bool = {
                guard let p = Vector3(plane.point), let n = Vector3(plane.normal), n.length > 1e-9 else { return false }
                return (plane.through ?? []).allSatisfy { name in
                    guard let q = named[name] else { return false }
                    return abs((q - p).dot(n)) <= 1e-6 * scale * n.length + 1e-9
                }
            }()
            if !ok { figure.plane = nil }
        }
        guard !figure.points.isEmpty || figure.line != nil || figure.plane != nil else { return nil }
        return figure
    }

    /// A, B, C, G fix a rectangular box with A on Ox and B on Oy. The other
    /// four corners are named D, E, F, H when the line DH, if there is one,
    /// runs along the edge that naming gives. A corner the model already
    /// placed is kept.
    func fillingRectangularBox() -> SpaceFigure {
        let named = Dictionary(points.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        if ["A", "D", "E", "F", "H"].allSatisfy({ named[$0] != nil }) { return self }
        if let c = named["C"], let g = named["G"],
           let anchors = Self.anchors(of: c, and: g, existingA: named["A"], existingB: named["B"]) {
            return assembled(anchors: anchors, c: c, g: g, named: named)
        }
        // The live 4.1 reply named only D, H and G. H sits above G and D above A,
        // which fixes A on Ox; B is the right angle on Oy nearer G. A line that
        // names D and H is that edge; its direction is filled in from the points
        // before the parallel check, the same way validation does afterwards.
        if named["C"] == nil, let d = named["D"], let h = named["H"], let g = named["G"] {
            var candidate = self
            if var line = candidate.line {
                let through = line.through ?? []
                if through.contains("D"), through.contains("H") {
                    line.point = [d.x, d.y, d.z]
                    line.direction = [h.x - d.x, h.y - d.y, h.z - d.z]
                    candidate.line = line
                }
            }
            if let found = Self.boxFromTopEdge(d: d, h: h, g: g, line: candidate.line) {
                return candidate.assembled(anchors: found.anchors, c: found.c, g: found.g, named: named)
            }
        }
        return self
    }

    /// B, A, G, C and the four corners above them, keeping a corner already placed.
    private func assembled(
        anchors: (a: Vertex, b: Vertex), c: Vertex, g: Vertex, named: [String: Vertex]
    ) -> SpaceFigure {
        let b = anchors.b.vector
        let u = anchors.a.vector - b
        let v = g.vector - b
        let w = c.vector - b
        let dh = v - u
        if let direction = line.flatMap({ Vector3($0.direction) }), direction.length > 1e-6, dh.length > 1e-6 {
            let parallel = dh.cross(direction).length <= 1e-3 * dh.length * direction.length
            if !parallel { return self }
        }
        func corner(_ name: String, _ point: Vector3) -> Vertex {
            if let existing = named[name] { return existing }
            return Vertex(name: name, x: point.x, y: point.y, z: point.z)
        }
        let built = [
            corner("B", b), corner("A", b + u), corner("G", b + v), corner("C", b + w),
            corner("F", b + u + v), corner("D", b + u + w), corner("H", b + v + w), corner("E", b + u + v + w),
        ]
        let builtNames = Set(built.map(\.name))
        var figure = self
        figure.points = built + points.filter { !builtNames.contains($0.name) }
        if (figure.edges ?? []).count < 8 {
            figure.edges = ["BA", "AF", "FG", "GB", "CD", "DE", "EH", "HC", "BC", "AD", "FE", "GH"]
        }
        return figure
    }

    /// D, H and G of the rectangular naming: GH upright, so A = D − (H − G) is on Ox.
    private static func boxFromTopEdge(d: Vertex, h: Vertex, g: Vertex, line: Line?) -> (anchors: (a: Vertex, b: Vertex), c: Vertex, g: Vertex)? {
        let w = h.vector - g.vector
        guard w.length > 1e-3 else { return nil }
        if let direction = line.flatMap({ Vector3($0.direction) }), direction.length > 1e-6 {
            let along = h.vector - d.vector
            if along.length > 1e-6, along.cross(direction).length > 1e-3 * along.length * direction.length {
                return nil
            }
        }
        let aVec = d.vector - w
        guard abs(aVec.y) < 1e-2, abs(aVec.z) < 1e-2, abs(aVec.x) > 1e-3 else { return nil }
        guard abs(g.x) > 1e-6 else { return nil }
        // (A − B) · (G − B) = 0 with B on Oy. Two intersections; B is the one nearer G.
        let sum = g.y
        let product = aVec.x * g.x
        let discriminant = sum * sum - 4 * product
        guard discriminant >= -1e-6 else { return nil }
        let root = max(0, discriminant).squareRoot()
        var fitted: [Double] = []
        for bY in [(sum - root) / 2, (sum + root) / 2] where abs(bY) > 1e-3 {
            let b = Vector3(0, bY, 0)
            let u = Vector3(aVec.x, 0, 0) - b
            let v = g.vector - b
            let scale = max(u.length, v.length, w.length, 1)
            let tolerance = 1e-3 * scale * scale
            guard u.length > 1e-3, v.length > 1e-3 else { continue }
            guard abs(u.dot(v)) <= tolerance, abs(u.dot(w)) <= tolerance, abs(v.dot(w)) <= tolerance else { continue }
            fitted.append(bY)
        }
        guard let bY = fitted.min(by: { abs($0 - g.y) < abs($1 - g.y) }) else { return nil }
        let b = Vector3(0, bY, 0)
        let a = Vertex(name: "A", x: aVec.x, y: 0, z: 0)
        let c = Vertex(name: "C", x: b.x + w.x, y: b.y + w.y, z: b.z + w.z)
        return (anchors: (a: a, b: Vertex(name: "B", x: 0, y: bY, z: 0)), c: c, g: g)
    }

    /// A on Ox and B on Oy, with BA, BG and BC pairwise perpendicular.
    private static func anchors(
        of c: Vertex, and g: Vertex, existingA: Vertex?, existingB: Vertex?
    ) -> (a: Vertex, b: Vertex)? {
        func perpendicular(_ a: Vertex, _ b: Vertex) -> Bool {
            let ba = a.vector - b.vector
            let bg = g.vector - b.vector
            let bc = c.vector - b.vector
            let scale = max(ba.length, bg.length, bc.length, 1)
            let tolerance = 1e-4 * scale * scale
            return ba.length > 1e-3 && bg.length > 1e-3 && bc.length > 1e-3
                && abs(ba.dot(bg)) < tolerance && abs(ba.dot(bc)) < tolerance && abs(bg.dot(bc)) < tolerance
        }
        if let a = existingA, let b = existingB,
           abs(a.y) < 1e-3, abs(a.z) < 1e-3, abs(b.x) < 1e-3, abs(b.z) < 1e-3, perpendicular(a, b) {
            return (a, b)
        }
        let k = -g.x * c.x - g.z * c.z
        let sum = g.y + c.y
        let product = g.y * c.y - k
        let discriminant = sum * sum - 4 * product
        guard discriminant >= -1e-6, abs(g.x) > 1e-6 else { return nil }
        let root = max(0, discriminant).squareRoot()
        for bY in [(sum - root) / 2, (sum + root) / 2] where abs(bY) > 1e-3 {
            let aX = bY * (g.y - bY) / g.x
            guard abs(aX) > 1e-3 else { continue }
            if let existingB, abs(existingB.x) > 1e-3 || abs(existingB.z) > 1e-3 || abs(existingB.y - bY) > 1e-2 { continue }
            if let existingA, abs(existingA.y) > 1e-3 || abs(existingA.z) > 1e-3 || abs(existingA.x - aX) > 1e-2 { continue }
            let a = existingA ?? Vertex(name: "A", x: aX, y: 0, z: 0)
            let b = existingB ?? Vertex(name: "B", x: 0, y: bY, z: 0)
            if perpendicular(a, b) { return (a, b) }
        }
        return nil
    }

    /// The origin's label, one gap out from `anchor` (A) on the side opposite the box.
    static func originLabel(anchor: CGPoint, centre: CGPoint, gap: CGFloat) -> CGPoint {
        let dx = anchor.x - centre.x, dy = anchor.y - centre.y
        let length = max(1e-6, (dx * dx + dy * dy).squareRoot())
        return CGPoint(x: anchor.x + dx / length * gap, y: anchor.y + dy / length * gap)
    }

    /// "AB" or "A-B" → the two points; names may be longer than a letter ("A1B1" isn't read).
    static func ends(of edge: String, in named: [String: Vector3]) -> (Vector3, Vector3)? {
        let parts = edge.contains("-") ? edge.split(separator: "-").map(String.init) : edge.count == 2 ? edge.map(String.init) : []
        guard parts.count == 2, let a = named[parts[0]], let b = named[parts[1]] else { return nil }
        return (a, b)
    }
}

struct Vector3: Equatable {
    var x, y, z: Double

    init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }

    init?(_ values: [Double]) {
        guard values.count == 3, values.allSatisfy(\.isFinite) else { return nil }
        self.init(values[0], values[1], values[2])
    }

    static func + (a: Vector3, b: Vector3) -> Vector3 { Vector3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: Vector3, b: Vector3) -> Vector3 { Vector3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: Vector3, k: Double) -> Vector3 { Vector3(a.x * k, a.y * k, a.z * k) }
    func dot(_ b: Vector3) -> Double { x * b.x + y * b.y + z * b.z }
    func cross(_ b: Vector3) -> Vector3 { Vector3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    var length: Double { dot(self).squareRoot() }
    subscript(axis: Int) -> Double { axis == 0 ? x : axis == 1 ? y : z }
}

/// The figure drawn in perspective-free 3D (orthographic, as textbooks draw
/// Oxyz: x towards the reader, y right, z up). Dragging turns it within
/// limits; the line and plane come with the step that brings them in.
struct SpaceFigureView: View {
    let figure: SpaceFigure
    /// The step reached; Int.max shows everything.
    var step = Int.max

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Turn about z and tilt, in radians. Open enough that a face isn't drawn edge-on.
    @State private var yaw = 0.62
    @State private var pitch = 0.48
    @State private var dragStart: (yaw: Double, pitch: Double)?

    private static let yawRange = 0.05...0.95
    private static let pitchRange = 0.12...0.75

    var body: some View {
        Canvas { context, size in
            draw(in: &context, size: size)
        }
        .aspectRatio(1.15, contentMode: .fit)
        .frame(maxWidth: 520)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { drag in
                    let start = dragStart ?? (yaw, pitch)
                    dragStart = start
                    yaw = min(Self.yawRange.upperBound, max(Self.yawRange.lowerBound, start.yaw - drag.translation.width / 250))
                    pitch = min(Self.pitchRange.upperBound, max(Self.pitchRange.lowerBound, start.pitch + drag.translation.height / 250))
                }
                .onEnded { _ in dragStart = nil }
        )
        .help(Text("Drag to turn the figure"))
    }

    private func shows(_ itemStep: Int?) -> Bool { (itemStep ?? 0) <= step }

    // MARK: Projection

    /// Screen right and up for the current turn and tilt.
    private var basis: (right: Vector3, up: Vector3) {
        let right = Vector3(-sin(yaw), cos(yaw), 0)
        let up = Vector3(-cos(yaw) * sin(pitch), -sin(yaw) * sin(pitch), cos(pitch))
        return (right, up)
    }

    /// The box the drawing spans: the points and the origin, padded.
    private var bounds: (low: Vector3, high: Vector3) {
        var all = figure.points.map(\.vector) + [Vector3(0, 0, 0)]
        if shows(figure.line?.step), let p = figure.line.flatMap({ Vector3($0.point) }) { all.append(p) }
        var low = Vector3(.infinity, .infinity, .infinity), high = Vector3(-.infinity, -.infinity, -.infinity)
        for p in all {
            low = Vector3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
            high = Vector3(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z))
        }
        let span = max(high.x - low.x, high.y - low.y, high.z - low.z, 1)
        let pad = span * 0.15
        return (low - Vector3(pad, pad, pad), high + Vector3(pad, pad, pad))
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let (right, up) = basis
        let box = bounds
        // Fit the box's eight corners, whatever the turn, so it never jumps out.
        var corners: [Vector3] = []
        for i in 0..<8 {
            corners.append(Vector3(i & 1 == 0 ? box.low.x : box.high.x, i & 2 == 0 ? box.low.y : box.high.y, i & 4 == 0 ? box.low.z : box.high.z))
        }
        let flat = corners.map { ($0.dot(right), $0.dot(up)) }
        let minU = flat.map(\.0).min()!, maxU = flat.map(\.0).max()!, minV = flat.map(\.1).min()!, maxV = flat.map(\.1).max()!
        let scale = min(size.width / (maxU - minU), size.height / (maxV - minV)) * 0.92
        let originX = size.width / 2 - (minU + maxU) / 2 * scale, originY = size.height / 2 + (minV + maxV) / 2 * scale
        func project(_ p: Vector3) -> CGPoint {
            CGPoint(x: originX + p.dot(right) * scale, y: originY - p.dot(up) * scale)
        }
        let muted = Color.white.opacity(0.4), soft = Color.white.opacity(0.75)
        let canvas = size
        // Names already drawn. Vertex names stay; the origin, the line and the plane step aside.
        var occupied: [CGPoint] = axisTips(project: project, box: box)
        var pending: [(string: String, point: CGPoint, color: Color, size: CGFloat, weight: Font.Weight)] = []
        func text(_ string: String, at point: CGPoint, color: Color, size: CGFloat = 13, weight: Font.Weight = .regular) {
            // Kept whole inside the canvas.
            let resolved = context.resolve(Text(verbatim: string).font(.system(size: size, weight: weight)).foregroundColor(color))
            let measured = resolved.measure(in: CGSize(width: 400, height: 100))
            let x = min(max(point.x, measured.width / 2 + 2), canvas.width - measured.width / 2 - 2)
            let y = min(max(point.y, measured.height / 2 + 2), canvas.height - measured.height / 2 - 2)
            context.draw(resolved, at: CGPoint(x: x, y: y), anchor: .center)
        }
        func place(_ string: String, at point: CGPoint, color: Color, size: CGFloat = 13, weight: Font.Weight = .regular, moves: Bool) {
            if moves {
                pending.append((string, point, color, size, weight))
                return
            }
            text(string, at: point, color: color, size: size, weight: weight)
            occupied.append(point)
        }
        func flushLabels() {
            for item in pending {
                let spot = clear(of: occupied, from: item.point, by: max(item.size + 10, 22))
                text(item.string, at: spot, color: item.color, size: item.size, weight: item.weight)
                occupied.append(spot)
            }
            pending.removeAll()
        }

        // The axes, from the origin out past the box, named at their tips.
        for (axis, name) in [(0, "x"), (1, "y"), (2, "z")] {
            var tip = Vector3(0, 0, 0)
            let reach = max(box.high[axis], 1)
            tip = axis == 0 ? Vector3(reach, 0, 0) : axis == 1 ? Vector3(0, reach, 0) : Vector3(0, 0, reach)
            var path = Path()
            path.move(to: project(Vector3(0, 0, 0)))
            path.addLine(to: project(tip))
            context.stroke(path, with: .color(muted), lineWidth: 1.2)
            arrowhead(from: project(Vector3(0, 0, 0)), to: project(tip), color: muted, in: &context)
            let end = project(tip), start = project(Vector3(0, 0, 0))
            let dx = end.x - start.x, dy = end.y - start.y, length = max(1, (dx * dx + dy * dy).squareRoot())
            place(name, at: CGPoint(x: end.x + dx / length * 12, y: end.y + dy / length * 12), color: muted, size: 14, moves: false)
        }

        // The box the points span, when the figure does not already name the
        // solid's own edges. A completed parallelepiped draws those instead.
        if (figure.edges ?? []).count < 8, let solid = Self.solid(of: figure.points) {
            let corners = (0..<8).map { i in
                Vector3(i & 1 == 0 ? solid.low.x : solid.high.x, i & 2 == 0 ? solid.low.y : solid.high.y, i & 4 == 0 ? solid.low.z : solid.high.z)
            }
            for i in 0..<8 {
                for bit in [1, 2, 4] where i & bit == 0 {
                    var path = Path()
                    path.move(to: project(corners[i]))
                    path.addLine(to: project(corners[i | bit]))
                    context.stroke(path, with: .color(muted), lineWidth: 1)
                }
            }
        }

        // The plane: where it cuts the box, shaded.
        if let plane = figure.plane, shows(plane.step), let n = Vector3(plane.normal), let p = Vector3(plane.point) {
            let polygon = Self.section(of: box, normal: n, point: p)
            if polygon.count >= 3 {
                var path = Path()
                path.move(to: project(polygon[0]))
                for corner in polygon.dropFirst() { path.addLine(to: project(corner)) }
                path.closeSubpath()
                context.fill(path, with: .color(Color.accentColor.opacity(0.16)))
                context.stroke(path, with: .color(Color.accentColor.opacity(0.5)), lineWidth: 1)
                if let name = plane.name, !name.isEmpty {
                    let centre = polygon.reduce(Vector3(0, 0, 0), +) * (1 / Double(polygon.count))
                    place(name, at: project(centre), color: .accentColor, weight: .semibold, moves: true)
                }
            }
        }

        // The solid's edges.
        let named = Dictionary(figure.points.map { ($0.name, $0.vector) }, uniquingKeysWith: { first, _ in first })
        for edge in figure.edges ?? [] {
            guard let (a, b) = SpaceFigure.ends(of: edge, in: named) else { continue }
            var path = Path()
            path.move(to: project(a))
            path.addLine(to: project(b))
            context.stroke(path, with: .color(soft), lineWidth: 1.3)
        }

        // The line, across the box. Its name is placed after the vertex names.
        var lineLabel: (name: String, at: CGPoint)?
        if let line = figure.line, shows(line.step), let p = Vector3(line.point), let d = Vector3(line.direction),
           let (a, b) = Self.clip(point: p, direction: d, to: box) {
            var path = Path()
            path.move(to: project(a))
            path.addLine(to: project(b))
            context.stroke(path, with: .color(.accentColor), lineWidth: 2)
            let name = (line.name?.isEmpty == false ? line.name : nil) ?? (line.through ?? []).prefix(2).joined()
            if !name.isEmpty {
                let start = project(a), end = project(b)
                let mid = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
                let dx = end.x - start.x, dy = end.y - start.y
                let length = max(1, (dx * dx + dy * dy).squareRoot())
                // Beside the middle of the segment, not on the vertex the clip ends at.
                lineLabel = (name, CGPoint(x: mid.x - dy / length * 26, y: mid.y + dx / length * 26))
            }
        }

        // The points, named away from the figure's centre and from each other.
        let centre = figure.points.isEmpty ? Vector3(0, 0, 0)
            : figure.points.map(\.vector).reduce(Vector3(0, 0, 0), +) * (1 / Double(figure.points.count))
        for vertex in figure.points where vertex.name != "O" {
            let at = project(vertex.vector)
            context.fill(Path(ellipseIn: CGRect(x: at.x - 3, y: at.y - 3, width: 6, height: 6)), with: .color(.white))
            occupied.append(at)
            let away = CGPoint(x: at.x - project(centre).x, y: at.y - project(centre).y)
            let length = max(1, (away.x * away.x + away.y * away.y).squareRoot())
            let placed = CGPoint(x: at.x + away.x / length * 16, y: at.y + away.y / length * 16)
            place(vertex.name, at: placed, color: .white, size: 14, weight: .medium, moves: true)
        }
        flushLabels()
        // The origin projects inside the box. Its one label sits beside A,
        // on the side that faces away from the box.
        if let lineLabel {
            place(lineLabel.name, at: lineLabel.at, color: .accentColor, weight: .semibold, moves: true)
        }
        let anchor = figure.points.first { $0.name == "A" }?.vector ?? Vector3(0, 0, 0)
        let originSpot = SpaceFigure.originLabel(
            anchor: project(anchor), centre: project(centre), gap: 18
        )
        place("O", at: originSpot, color: muted, size: 12, moves: true)
        flushLabels()
    }

    /// Screen points of the axis names, so a label can step away from them.
    private func axisTips(project: (Vector3) -> CGPoint, box: (low: Vector3, high: Vector3)) -> [CGPoint] {
        let reachX = max(box.high.x, 1), reachY = max(box.high.y, 1), reachZ = max(box.high.z, 1)
        return [project(Vector3(reachX, 0, 0)), project(Vector3(0, reachY, 0)), project(Vector3(0, 0, reachZ)), project(Vector3(0, 0, 0))]
    }

    /// `point`, moved away from `avoid` when it would sit on one of them.
    private func clear(of avoid: [CGPoint], from point: CGPoint, by gap: CGFloat) -> CGPoint {
        var place = point
        // A push away from one name can land on the next, so walk the list again.
        for _ in 0..<6 {
            var moved = false
            for tip in avoid {
                let dx = place.x - tip.x, dy = place.y - tip.y
                let distance = (dx * dx + dy * dy).squareRoot()
                guard distance < gap else { continue }
                moved = true
                if distance < 0.5 {
                    place.x += gap
                    place.y -= gap * 0.35
                    continue
                }
                let push = distance
                place.x += dx / push * (gap - distance + 4)
                place.y += dy / push * (gap - distance + 4)
            }
            if !moved { break }
        }
        return place
    }

    /// The rectangular box around the named points and the origin.
    static func solid(of points: [SpaceFigure.Vertex]) -> (low: Vector3, high: Vector3)? {
        var all = points.map(\.vector)
        guard !all.isEmpty else { return nil }
        all.append(Vector3(0, 0, 0))
        var low = Vector3(.infinity, .infinity, .infinity), high = Vector3(-.infinity, -.infinity, -.infinity)
        for p in all {
            low = Vector3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
            high = Vector3(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z))
        }
        guard high.x - low.x > 1e-6 || high.y - low.y > 1e-6 || high.z - low.z > 1e-6 else { return nil }
        return (low, high)
    }

    private func arrowhead(from a: CGPoint, to b: CGPoint, color: Color, in context: inout GraphicsContext) {
        let angle = atan2(b.y - a.y, b.x - a.x)
        var head = Path()
        head.move(to: b)
        head.addLine(to: CGPoint(x: b.x - 8 * cos(angle - 0.4), y: b.y - 8 * sin(angle - 0.4)))
        head.move(to: b)
        head.addLine(to: CGPoint(x: b.x - 8 * cos(angle + 0.4), y: b.y - 8 * sin(angle + 0.4)))
        context.stroke(head, with: .color(color), lineWidth: 1.2)
    }

    // MARK: Geometry

    /// The part of the line p + k·d inside the box, or nil when it misses it.
    static func clip(point p: Vector3, direction d: Vector3, to box: (low: Vector3, high: Vector3)) -> (Vector3, Vector3)? {
        var low = -Double.infinity, high = Double.infinity
        for axis in 0..<3 {
            let origin = p[axis], step = d[axis], minimum = box.low[axis], maximum = box.high[axis]
            if abs(step) < 1e-12 {
                if origin < minimum || origin > maximum { return nil }
                continue
            }
            let a = (minimum - origin) / step, b = (maximum - origin) / step
            low = max(low, min(a, b))
            high = min(high, max(a, b))
        }
        guard low < high else { return nil }
        return (p + d * low, p + d * high)
    }

    /// Where the plane cuts the box: its corners in order around it.
    static func section(of box: (low: Vector3, high: Vector3), normal n: Vector3, point p: Vector3) -> [Vector3] {
        var corners: [Vector3] = []
        for i in 0..<8 {
            corners.append(Vector3(i & 1 == 0 ? box.low.x : box.high.x, i & 2 == 0 ? box.low.y : box.high.y, i & 4 == 0 ? box.low.z : box.high.z))
        }
        var hits: [Vector3] = []
        for i in 0..<8 {
            for bit in [1, 2, 4] where i & bit == 0 {
                let a = corners[i], b = corners[i | bit]
                let fa = (a - p).dot(n), fb = (b - p).dot(n)
                if fa == 0 { hits.append(a) }
                if (fa < 0) != (fb < 0), fa != 0, fb != 0 { hits.append(a + (b - a) * (fa / (fa - fb))) }
            }
        }
        guard hits.count >= 3 else { return [] }
        let centre = hits.reduce(Vector3(0, 0, 0), +) * (1 / Double(hits.count))
        // Order by angle in the plane.
        let u = (abs(n.x) < 0.9 ? Vector3(1, 0, 0) : Vector3(0, 1, 0)).cross(n)
        let v = n.cross(u)
        return hits.sorted { atan2(($0 - centre).dot(v), ($0 - centre).dot(u)) < atan2(($1 - centre).dot(v), ($1 - centre).dot(u)) }
    }
}

private extension CGPoint {
    static func + (point: CGPoint, offset: CGSize) -> CGPoint { CGPoint(x: point.x + offset.width, y: point.y + offset.height) }
}

extension SpaceFigure {
    /// Oblique Oxyz: the box, every named vertex, the line and where the plane cuts the box.
    /// A flat plot of the same points piles up vertices that differ only in depth.
    func projectedIllustration(title: String) -> Illustration? {
        guard let figure = validated() else { return nil }
        let yaw = 0.62, pitch = 0.48
        let right = Vector3(-sin(yaw), cos(yaw), 0)
        let up = Vector3(-cos(yaw) * sin(pitch), -sin(yaw) * sin(pitch), cos(pitch))
        func project(_ p: Vector3) -> (Double, Double) { (p.dot(right), p.dot(up)) }
        var cloud: [Vector3] = figure.points.map(\.vector) + [Vector3(0, 0, 0)]
        if let solid = SpaceFigureView.solid(of: figure.points) {
            for i in 0..<8 {
                cloud.append(Vector3(i & 1 == 0 ? solid.low.x : solid.high.x, i & 2 == 0 ? solid.low.y : solid.high.y, i & 4 == 0 ? solid.low.z : solid.high.z))
            }
        }
        let flat = cloud.map(project)
        guard let minU = flat.map(\.0).min(), let maxU = flat.map(\.0).max(),
              let minV = flat.map(\.1).min(), let maxV = flat.map(\.1).max() else { return nil }
        let spanU = max(maxU - minU, 1e-6), spanV = max(maxV - minV, 1e-6)
        let scale = min(7.6 / spanU, 4.4 / spanV)
        let originU = 5 - (minU + maxU) / 2 * scale
        let originV = 3 - (minV + maxV) / 2 * scale
        func screen(_ p: Vector3) -> (Double, Double) {
            let (u, v) = project(p)
            return (originU + u * scale, originV + v * scale)
        }
        func n(_ value: Double) -> String { String(format: "%.4f", value) }
        func line(_ a: Vector3, _ b: Vector3, color: String) -> Illustration.Element {
            let p = screen(a), q = screen(b)
            return .init(kind: .line, x: n(p.0), y: n(p.1), x2: n(q.0), y2: n(q.1), color: color)
        }
        var elements: [Illustration.Element] = []
        if (figure.edges ?? []).count < 8, let solid = SpaceFigureView.solid(of: figure.points) {
            let corners = (0..<8).map { i in
                Vector3(i & 1 == 0 ? solid.low.x : solid.high.x, i & 2 == 0 ? solid.low.y : solid.high.y, i & 4 == 0 ? solid.low.z : solid.high.z)
            }
            for i in 0..<8 {
                for bit in [1, 2, 4] where i & bit == 0 {
                    elements.append(line(corners[i], corners[i | bit], color: "muted"))
                }
            }
        }
        let named = Dictionary(figure.points.map { ($0.name, $0.vector) }, uniquingKeysWith: { first, _ in first })
        for edge in figure.edges ?? [] {
            guard let (a, b) = Self.ends(of: edge, in: named) else { continue }
            elements.append(line(a, b, color: "white"))
        }
        if let line3 = figure.line, let p = Vector3(line3.point), let d = Vector3(line3.direction),
           let box = SpaceFigureView.solid(of: figure.points),
           let (a, b) = SpaceFigureView.clip(point: p, direction: d, to: (low: box.low - Vector3(0.2, 0.2, 0.2), high: box.high + Vector3(0.2, 0.2, 0.2))) {
            elements.append(line(a, b, color: "accent"))
            let start = screen(a), end = screen(b)
            let label = (line3.name?.isEmpty == false ? line3.name! : (line3.through ?? []).prefix(2).joined())
            if !label.isEmpty {
                let dx = end.0 - start.0, dy = end.1 - start.1
                let length = max(1e-6, (dx * dx + dy * dy).squareRoot())
                elements.append(.init(
                    kind: .label,
                    x: n((start.0 + end.0) / 2 - dy / length * 0.45),
                    y: n((start.1 + end.1) / 2 + dx / length * 0.45),
                    text: label, color: "accent"
                ))
            }
        }
        if let plane = figure.plane, let normal = Vector3(plane.normal), let point = Vector3(plane.point),
           let box = SpaceFigureView.solid(of: figure.points) {
            let polygon = SpaceFigureView.section(of: (low: box.low, high: box.high), normal: normal, point: point)
            if polygon.count >= 3 {
                for index in polygon.indices {
                    elements.append(line(polygon[index], polygon[(index + 1) % polygon.count], color: "second"))
                }
                if let name = plane.name, !name.isEmpty {
                    let centre = polygon.reduce(Vector3(0, 0, 0), +) * (1 / Double(polygon.count))
                    let at = screen(centre)
                    elements.append(.init(kind: .label, x: n(at.0 + 0.2), y: n(at.1 - 0.35), text: name, color: "second"))
                }
            }
        }
        for vertex in figure.points where vertex.name != "O" {
            let at = screen(vertex.vector)
            elements.append(.init(kind: .point, x: n(at.0), y: n(at.1), text: vertex.name, color: "white"))
        }
        let anchor = figure.points.first { $0.name == "A" }?.vector ?? Vector3(0, 0, 0)
        let centre = figure.points.map(\.vector).reduce(Vector3(0, 0, 0), +) * (1 / Double(max(figure.points.count, 1)))
        let anchorS = screen(anchor), centreS = screen(centre)
        let origin = Self.originLabel(
            anchor: CGPoint(x: anchorS.0, y: anchorS.1),
            centre: CGPoint(x: centreS.0, y: centreS.1),
            gap: 0.7
        )
        elements.append(.init(kind: .label, x: n(origin.x), y: n(origin.y), text: "O", color: "muted"))
        elements = Self.spreadLabels(elements)
        guard !elements.isEmpty else { return nil }
        return Illustration(title: title.isEmpty ? "Figure" : title, width: 10, height: 6, duration: nil, parameters: [], elements: elements)
    }

    /// Label elements step away from vertex names and from each other. The points stay.
    static func spreadLabels(_ elements: [Illustration.Element], gap: Double = 0.55) -> [Illustration.Element] {
        struct Spot { var x: Double; var y: Double; var index: Int?; var fixed: Bool }
        var spots: [Spot] = []
        for (index, element) in elements.enumerated() {
            guard element.kind == .label || element.kind == .point,
                  let text = element.text, !text.isEmpty,
                  let x = Double(element.x ?? ""), let y = Double(element.y ?? "") else { continue }
            spots.append(Spot(x: x, y: y, index: element.kind == .label ? index : nil, fixed: element.kind != .label))
        }
        for _ in 0..<8 {
            var moved = false
            for index in spots.indices where !spots[index].fixed {
                for other in spots.indices where other != index {
                    let dx = spots[index].x - spots[other].x
                    let dy = spots[index].y - spots[other].y
                    let distance = (dx * dx + dy * dy).squareRoot()
                    guard distance < gap else { continue }
                    moved = true
                    if distance < 1e-6 {
                        spots[index].x += gap
                        spots[index].y -= gap * 0.35
                        continue
                    }
                    let push = (gap - distance) / distance
                    spots[index].x += dx * push
                    spots[index].y += dy * push
                }
            }
            if !moved { break }
        }
        var result = elements
        for spot in spots {
            guard let index = spot.index else { continue }
            result[index].x = String(format: "%.4f", spot.x)
            result[index].y = String(format: "%.4f", spot.y)
        }
        return result
    }
}
