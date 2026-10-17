//
//  SpaceFigureDrawing.swift
//  LearnLayer
//

import Foundation

extension SpaceFigure {
    /// The figure laid flat at one turn and tilt, in a frame's own units:
    /// every stroke and dot, and every name in the nearest spot that covers
    /// no other name, no dot and no stroke. The 3D view and the flat
    /// illustration both draw this, so they name the figure alike.
    struct Drawing {
        typealias Point = LabelPlacer.Point

        enum Role { case axis, frame, plane, edge, line }

        struct Stroke {
            var from: Point
            var to: Point
            var role: Role
            /// Hidden edges of a solid (dashed in the flat illustration).
            var dashed = false
        }

        enum NameRole { case axis, vertex, line, plane, origin }

        struct Name {
            var text: String
            var box: LabelPlacer.Rect
            var role: NameRole
        }

        var strokes: [Stroke] = []
        /// Where the plane cuts the box, in order around it.
        var section: [Point] = []
        var dots: [(name: String, at: Point)] = []
        var names: [Name] = []

        func name(_ text: String) -> Name? { names.first { $0.text == text } }
        func dot(_ name: String) -> Point? { dots.first { $0.name == name }?.at }
    }

    /// Where a drawing goes: its size, which way is up, and how tall a name is.
    struct Frame {
        var width: Double
        var height: Double
        /// World units grow up; view points grow down.
        var yUp: Bool
        /// A name's font size in the frame's units. Gaps and margins follow it.
        var textSize: Double
        /// The Oxyz axes, named at their tips.
        var axes = true

        /// A view of this size, in points: names at 14 pt in a full-size
        /// figure, down to 9 pt in a small one, as small as the stage's notes,
        /// so they keep their proportion to the box.
        static func view(width: Double, height: Double) -> Frame {
            Frame(width: width, height: height, yUp: false, textSize: min(14, max(9, width * 0.034)))
        }
    }

    /// The validated figure at `yaw` and `pitch`. `measure` gives a name's
    /// width and height in the frame's units.
    func drawing(
        yaw: Double, pitch: Double, in frame: Frame, step: Int = .max, labelOrigin: Bool = true,
        measure: (String, Drawing.NameRole) -> (width: Double, height: Double)
    ) -> Drawing {
        let shows = { (itemStep: Int?) in (itemStep ?? 0) <= step }
        let right = Vector3(-sin(yaw), cos(yaw), 0)
        let up = Vector3(-cos(yaw) * sin(pitch), -sin(yaw) * sin(pitch), cos(pitch))
        let box = bounds(showingLine: shows(line?.step))
        // The padded box's corners fit whatever the turn, so the figure does not jump as it turns.
        let flat = Self.corners(of: box).map { ($0.dot(right), $0.dot(up)) }
        let minU = flat.map(\.0).min() ?? 0, maxU = flat.map(\.0).max() ?? 1
        let minV = flat.map(\.1).min() ?? 0, maxV = flat.map(\.1).max() ?? 1
        let scale = min(frame.width / max(maxU - minU, 1e-6), frame.height / max(maxV - minV, 1e-6)) * 0.92
        let midU = (minU + maxU) / 2, midV = (minV + maxV) / 2
        let flip = frame.yUp ? 1.0 : -1.0
        func project(_ p: Vector3) -> Drawing.Point {
            (x: frame.width / 2 + (p.dot(right) - midU) * scale, y: frame.height / 2 + flip * (p.dot(up) - midV) * scale)
        }

        var drawing = Drawing()
        let forward = right.cross(up)
        func stroke(_ a: Vector3, _ b: Vector3, _ role: Drawing.Role, dashed: Bool = false) {
            drawing.strokes.append(.init(from: project(a), to: project(b), role: role, dashed: dashed))
        }
        let text = frame.textSize
        if frame.axes {
            for axis in 0..<3 {
                let reach = max(box.high[axis], 1)
                stroke(Vector3(0, 0, 0), axis == 0 ? Vector3(reach, 0, 0) : axis == 1 ? Vector3(0, reach, 0) : Vector3(0, 0, reach), .axis)
            }
        }
        let solid = Self.solid(of: points)
        let boxCorners = solid.map { Self.corners(of: $0) } ?? []
        let projectedCorners = boxCorners.map(project)
        let cornerDepths = boxCorners.map { $0.dot(forward) }
        let hiddenCorner: Int? = {
            guard !boxCorners.isEmpty else { return nil }
            if let hidden = Self.hiddenCornerIndex(projected: projectedCorners, depths: cornerDepths) { return hidden }
            let hull = Self.convexHull(projectedCorners)
            guard hull.count >= 3 else { return nil }
            var best: Int?
            for index in projectedCorners.indices {
                guard !Self.onHullBoundary(projectedCorners[index], hull: hull) else { continue }
                if best == nil || cornerDepths[index] > cornerDepths[best!] { best = index }
            }
            return best
        }()
        func dashedEdge(_ a: Vector3, _ b: Vector3) -> Bool {
            guard let hiddenCorner, hiddenCorner < boxCorners.count else { return false }
            let h = boxCorners[hiddenCorner]
            return (a - h).length < 1e-5 || (b - h).length < 1e-5
        }
        // The solid's box edges (dashed where hidden) when the model did not name them all.
        if solid != nil, (edges ?? []).count < 12 {
            for i in 0..<8 {
                for bit in [1, 2, 4] where i & bit == 0 {
                    let other = i | bit
                    stroke(boxCorners[i], boxCorners[other], .frame, dashed: dashedEdge(boxCorners[i], boxCorners[other]))
                }
            }
        }
        if let plane, shows(plane.step), let n = Vector3(plane.normal), let p = Vector3(plane.point) {
            let polygon = Self.section(of: box, normal: n, point: p)
            if polygon.count >= 3 {
                drawing.section = polygon.map(project)
                for index in polygon.indices { stroke(polygon[index], polygon[(index + 1) % polygon.count], .plane) }
            }
        }
        let named = Dictionary(points.map { ($0.name, $0.vector) }, uniquingKeysWith: { first, _ in first })
        for edge in edges ?? [] {
            guard let (a, b) = Self.ends(of: edge, in: named) else { continue }
            stroke(a, b, .edge, dashed: dashedEdge(a, b))
        }
        // The line between its named points now; how far it runs on past them
        // is settled once the vertices are named, so it never strikes a name.
        var drawnLine: LineSpan?
        var lineAnchor: Drawing.Point?
        if let line, shows(line.step), let span = lineSpan(in: box, project: project, clearance: 1.2 * text) {
            drawnLine = span
            stroke(span.first, span.last, .line)
            // The middle of what the named points span, else of what is drawn.
            let held = (line.through ?? []).compactMap { named[$0] }
            lineAnchor = project(held.count >= 2 ? (held[0] + held[1]) * 0.5 : (span.first + span.last) * 0.5)
        }
        drawing.dots = points.map { ($0.name, project($0.vector)) }

        // The names. The axes' go past their tips; the vertices' beside their
        // dots, away from the figure's centre; then the line's, the plane's
        // and the origin's, each clear of what is already named.
        var placer = LabelPlacer(
            bounds: .init(minX: 0.15 * text, minY: 0.15 * text, maxX: frame.width - 0.15 * text, maxY: frame.height - 0.15 * text),
            padding: 0.12 * text
        )
        for stroke in drawing.strokes {
            switch stroke.role {
            case .axis, .frame, .plane: placer.faintStrokes.append((stroke.from, stroke.to))
            case .edge, .line: placer.strokes.append((stroke.from, stroke.to))
            }
        }
        let dotSize = 0.5 * text
        placer.dots = drawing.dots.map { LabelPlacer.Rect(centreX: $0.at.x, centreY: $0.at.y, width: dotSize, height: dotSize) }
        // The runs past the named points are kept clear of where they can be.
        let runs = drawnLine.map { [(project($0.start), project($0.first)), (project($0.last), project($0.end))] } ?? []
        let runStrokes = placer.strokes.count..<(placer.strokes.count + runs.count)
        placer.strokes += runs
        func size(_ string: String, _ role: Drawing.NameRole) -> (width: Double, height: Double) { measure(string, role) }
        func name(_ string: String, _ role: Drawing.NameRole, _ box: LabelPlacer.Rect) {
            drawing.names.append(.init(text: string, box: box, role: role))
        }
        if frame.axes {
            // Past the tip, along the axis; beside the tip when that is off the picture.
            for (stroke, axisName) in zip(drawing.strokes.filter { $0.role == .axis }, ["x", "y", "z"]) {
                let along = atan2((stroke.to.y - stroke.from.y) * flip, stroke.to.x - stroke.from.x) * 180 / .pi
                let candidates = LabelPlacer.beside(
                    stroke.to, width: size(axisName, .axis).width, height: size(axisName, .axis).height,
                    gap: 0.3 * text, step: 0.25 * text, reach: 3 * text, towards: along, yUp: frame.yUp
                )
                name(axisName, .axis, placer.place(candidates, for: stroke.to))
            }
        }
        let centre: Drawing.Point
        if drawing.dots.isEmpty {
            centre = project(Vector3(0, 0, 0))
        } else {
            let count = Double(drawing.dots.count)
            let sumX = drawing.dots.map(\.at.x).reduce(0, +)
            let sumY = drawing.dots.map(\.at.y).reduce(0, +)
            centre = (x: sumX / count, y: sumY / count)
        }
        /// Degrees, up being up, from the centre out through `point`.
        func away(_ point: Drawing.Point) -> Double? {
            let dx = point.x - centre.x, dy = (point.y - centre.y) * flip
            guard dx * dx + dy * dy > 1e-12 else { return nil }
            return atan2(dy, dx) * 180 / .pi
        }
        func beside(_ point: Drawing.Point, _ measured: (width: Double, height: Double), towards: Double?) -> [LabelPlacer.Rect] {
            LabelPlacer.beside(
                point, width: measured.width, height: measured.height, gap: 0.3 * text, step: 0.25 * text, reach: 3 * text,
                towards: towards, yUp: frame.yUp
            )
        }
        for (index, dot) in drawing.dots.enumerated() {
            // Its own dot is where it starts from.
            var local = placer
            local.dots.remove(at: index)
            let box = local.place(beside(dot.at, size(dot.name, .vertex), towards: away(dot.at)), for: dot.at)
            placer.labels.append(box)
            name(dot.name, .vertex, box)
        }
        if let drawnLine, let index = drawing.strokes.firstIndex(where: { $0.role == .line }) {
            // Where they could not be, each run ends a little before the first name in its way.
            func run(from inner: Vector3, to outer: Vector3) -> Drawing.Point {
                let a = project(inner), b = project(outer)
                let length = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
                guard length > 1e-9 else { return a }
                let hit = drawing.names.compactMap { $0.box.padded(placer.padding).entry(a, b) }.min() ?? 1
                let t = hit >= 1 ? 1 : max(0, hit - 0.15 * text / length)
                return (x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            let start = run(from: drawnLine.first, to: drawnLine.start), end = run(from: drawnLine.last, to: drawnLine.end)
            drawing.strokes[index] = .init(from: start, to: end, role: .line)
            placer.strokes.replaceSubrange(runStrokes, with: [(start, project(drawnLine.first)), (project(drawnLine.last), end)])
        }
        if let line, let lineAnchor, let stroke = drawing.strokes.first(where: { $0.role == .line }) {
            let lineName = (line.name?.isEmpty == false ? line.name : nil) ?? (line.through ?? []).prefix(2).joined()
            if !lineName.isEmpty {
                // Off the line, on the side away from the figure's centre.
                let dx = stroke.to.x - stroke.from.x, dy = (stroke.to.y - stroke.from.y) * flip
                var normal = atan2(dx, -dy) * 180 / .pi
                if let out = away(lineAnchor), abs(Self.difference(normal, out)) > 90 { normal += 180 }
                name(lineName, .line, placer.place(beside(lineAnchor, size(lineName, .line), towards: normal)))
            }
        }
        if let plane, let planeName = plane.name, !planeName.isEmpty, !drawing.section.isEmpty {
            let sectionCount = Double(drawing.section.count)
            let middleX = drawing.section.map(\.x).reduce(0, +) / sectionCount
            let middleY = drawing.section.map(\.y).reduce(0, +) / sectionCount
            let middle = (x: middleX, y: middleY)
            let measured = size(planeName, .plane)
            let start = LabelPlacer.Rect(centreX: middle.x, centreY: middle.y, width: measured.width, height: measured.height)
            name(planeName, .plane, placer.place(LabelPlacer.around(start, step: 0.25 * text, reach: 3 * text)))
        }
        if labelOrigin, !points.contains(where: { $0.name == "O" }) {
            let originAt = drawing.dot("A") ?? project(Vector3(0, 0, 0))
            name("O", .origin, placer.place(beside(originAt, size("O", .origin), towards: away(originAt)), for: originAt))
        }
        return drawing
    }

    /// A line as drawn: from `start` to `end`, through the named points it
    /// holds, the outermost being `first` and `last`. A line naming no points
    /// is held from end to end.
    struct LineSpan {
        var start: Vector3
        var first: Vector3
        var last: Vector3
        var end: Vector3
    }

    /// The part of the line drawn: its named points and a third of their
    /// distance beyond each, inside `box`, ending short of any other vertex
    /// that `project` puts within `clearance` of it, so the line does not
    /// seem to run into a corner it misses. A line naming no points spans the box.
    func lineSpan(
        in box: (low: Vector3, high: Vector3), project: (Vector3) -> LabelPlacer.Point, clearance: Double
    ) -> LineSpan? {
        guard let line, let p = Vector3(line.point), let d = Vector3(line.direction), d.length > 1e-9,
              let (low, high) = Self.clipRange(point: p, direction: d, to: box) else { return nil }
        let through = Set(line.through ?? [])
        let held = points.filter { through.contains($0.name) }.map { ($0.vector - p).dot(d) / d.dot(d) }
        guard let first = held.min(), let last = held.max(), last - first > 1e-9 else {
            return LineSpan(start: p + d * low, first: p + d * low, last: p + d * high, end: p + d * high)
        }
        let beyond = (last - first) / 3
        var start = max(low, first - beyond), end = min(high, last + beyond)
        let a = project(p), b = project(p + d)
        let sx = b.x - a.x, sy = b.y - a.y
        let screenLength = (sx * sx + sy * sy).squareRoot()
        if screenLength > 1e-9 {
            let margin = clearance / screenLength
            for vertex in points where !through.contains(vertex.name) {
                // A vertex on the line itself is passed through, rightly.
                if (vertex.vector - p).cross(d).length <= 1e-6 * max(1, d.length) { continue }
                let q = project(vertex.vector)
                let k = ((q.x - a.x) * sx + (q.y - a.y) * sy) / (screenLength * screenLength)
                let ox = q.x - (a.x + sx * k), oy = q.y - (a.y + sy * k)
                guard (ox * ox + oy * oy).squareRoot() < clearance else { continue }
                if k > last { end = min(end, max(last, k - margin)) }
                if k < first { start = max(start, min(first, k + margin)) }
            }
        }
        return LineSpan(start: p + d * start, first: p + d * first, last: p + d * last, end: p + d * end)
    }

    /// The box the drawing spans: the points, the origin and a line's point, padded.
    func bounds(showingLine: Bool) -> (low: Vector3, high: Vector3) {
        var all = points.map(\.vector) + [Vector3(0, 0, 0)]
        if showingLine, let p = line.flatMap({ Vector3($0.point) }) { all.append(p) }
        var low = Vector3(.infinity, .infinity, .infinity), high = Vector3(-.infinity, -.infinity, -.infinity)
        for p in all {
            low = Vector3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
            high = Vector3(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z))
        }
        let span = max(high.x - low.x, high.y - low.y, high.z - low.z, 1)
        let pad = span * 0.15
        return (low - Vector3(pad, pad, pad), high + Vector3(pad, pad, pad))
    }

    // MARK: Geometry

    static func corners(of box: (low: Vector3, high: Vector3)) -> [Vector3] {
        (0..<8).map { i in
            Vector3(i & 1 == 0 ? box.low.x : box.high.x, i & 2 == 0 ? box.low.y : box.high.y, i & 4 == 0 ? box.low.z : box.high.z)
        }
    }

    /// The rectangular box around the named points and the origin.
    static func solid(of points: [Vertex]) -> (low: Vector3, high: Vector3)? {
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

    /// The range of k for which p + k·d is inside the box, or nil when the line misses it.
    static func clipRange(point p: Vector3, direction d: Vector3, to box: (low: Vector3, high: Vector3)) -> (Double, Double)? {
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
        return (low, high)
    }

    /// The part of the line p + k·d inside the box, or nil when it misses it.
    static func clip(point p: Vector3, direction d: Vector3, to box: (low: Vector3, high: Vector3)) -> (Vector3, Vector3)? {
        clipRange(point: p, direction: d, to: box).map { (p + d * $0.0, p + d * $0.1) }
    }

    /// Where the plane cuts the box: its corners in order around it.
    static func section(of box: (low: Vector3, high: Vector3), normal n: Vector3, point p: Vector3) -> [Vector3] {
        let corners = corners(of: box)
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
        let hitCount = Double(hits.count)
        let sum = hits.reduce(Vector3(0, 0, 0), +)
        let centre = sum * (1 / hitCount)
        // Order by angle in the plane.
        let u = (abs(n.x) < 0.9 ? Vector3(1, 0, 0) : Vector3(0, 1, 0)).cross(n)
        let v = n.cross(u)
        return hits.sorted { lhs, rhs in
            let left = atan2((lhs - centre).dot(v), (lhs - centre).dot(u))
            let right = atan2((rhs - centre).dot(v), (rhs - centre).dot(u))
            return left < right
        }
    }

    private static func difference(_ a: Double, _ b: Double) -> Double {
        let d = abs((a - b).truncatingRemainder(dividingBy: 360))
        return min(d, 360 - d)
    }

    /// Convex hull (2D), counter-clockwise, no repeated closing point.
    static func convexHull(_ points: [Drawing.Point]) -> [Drawing.Point] {
        guard points.count >= 3 else { return points }
        let sorted = points.sorted { $0.x < $1.x || ($0.x == $1.x && $0.y < $1.y) }
        func cross(_ o: Drawing.Point, _ a: Drawing.Point, _ b: Drawing.Point) -> Double {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        var lower: [Drawing.Point] = []
        for p in sorted {
            while lower.count >= 2, cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }
            lower.append(p)
        }
        var upper: [Drawing.Point] = []
        for p in sorted.reversed() {
            while upper.count >= 2, cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }
            upper.append(p)
        }
        lower.removeLast()
        upper.removeLast()
        return lower + upper
    }

    /// A vertex on the hull boundary (within `epsilon` of an edge).
    static func onHullBoundary(_ point: Drawing.Point, hull: [Drawing.Point], epsilon: Double = 1e-4) -> Bool {
        guard hull.count >= 3 else { return true }
        for index in hull.indices {
            let a = hull[index], b = hull[(index + 1) % hull.count]
            let dx = b.x - a.x, dy = b.y - a.y
            let length = (dx * dx + dy * dy).squareRoot()
            guard length > 1e-9 else { continue }
            let t = ((point.x - a.x) * dx + (point.y - a.y) * dy) / (length * length)
            guard t >= -epsilon, t <= 1 + epsilon else { continue }
            let px = a.x + dx * t, py = a.y + dy * t
            if ((point.x - px) * (point.x - px) + (point.y - py) * (point.y - py)).squareRoot() <= epsilon * max(length, 1) {
                return true
            }
        }
        return false
    }

    /// Corner strictly inside the projection hull and farthest along the view; nil when none.
    static func hiddenCornerIndex(projected: [Drawing.Point], depths: [Double]) -> Int? {
        guard projected.count == depths.count, projected.count >= 4 else { return nil }
        let hull = convexHull(projected)
        guard hull.count >= 3 else { return nil }
        var best: (index: Int, depth: Double)?
        for index in projected.indices {
            guard !onHullBoundary(projected[index], hull: hull) else { continue }
            let depth = depths[index]
            if best == nil || depth > best!.depth { best = (index, depth) }
        }
        return best?.index
    }
}
