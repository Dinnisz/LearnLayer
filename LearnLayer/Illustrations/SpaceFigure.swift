//
//  SpaceFigure.swift
//  LearnLayer
//

import Foundation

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
        // "O" is the origin, drawn once beside A: a point of that name at the origin, or anywhere in a
        // box (where the exam's O is the origin and a misplaced one lands inside it), would be a second
        // mark. It still names the origin for edges, lines and planes ("OA", "through O"). An O elsewhere
        // with no box (a sphere's centre) is a point of its own.
        let isBox = figure.edges == BoxCompletion.edges
        figure.points = figure.points.filter {
            [$0.x, $0.y, $0.z].allSatisfy(\.isFinite) && !$0.name.isEmpty && !($0.name == "O" && (isBox || $0.vector.length < 1e-9))
        }
        let named = Self.namedVectors(figure.points)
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

    /// A rectangular box named by some of A…H is completed from the corners
    /// the reply gives, and from a line named through D and H. When the model
    /// lists all eight letters but misplaced one, the trusted D–H–G (and C)
    /// anchors from the exam still determine the solid.
    func fillingRectangularBox() -> SpaceFigure {
        let named = Dictionary(points.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let cornerNames = Set(BoxCompletion.corners.map(\.name))
        guard cornerNames.contains(where: { named[$0] != nil }) else { return self }
        var edgeDH: Vector3?
        if let line, Set(line.through ?? []).isSuperset(of: ["D", "H"]) || line.name == "DH",
           let direction = Vector3(line.direction), direction.length > 1e-9 {
            if named["D"] == nil || named["H"] == nil {
                edgeDH = direction
            } else if let d = named["D"], let h = named["H"] {
                let dh = h.vector - d.vector
                if dh.length > 1e-9,
                   dh.cross(direction).length <= 1e-6 * max(dh.length, direction.length) * direction.length {
                    edgeDH = direction
                }
            }
        }
        var given: [String: Vector3] = [:]
        for name in BoxCompletion.corners.map(\.name) {
            if let vertex = named[name] { given[name] = vertex.vector }
        }
        var anchor: [String: Vector3]?
        if named["D"] != nil, named["H"] != nil, named["G"] != nil {
            anchor = [
                "D": named["D"]!.vector,
                "H": named["H"]!.vector,
                "G": named["G"]!.vector,
            ]
            if let c = named["C"] { anchor!["C"] = c.vector }
        }
        guard let corners = (anchor.flatMap { BoxCompletion.complete($0, edgeDH: edgeDH) })
            ?? BoxCompletion.complete(given, edgeDH: edgeDH) else { return self }
        let built = BoxCompletion.corners.map { corner -> Vertex in
            let p = corners[corner.name]!
            return Vertex(name: corner.name, x: p.x, y: p.y, z: p.z)
        }
        var figure = self
        figure.points = built + points.filter { !cornerNames.contains($0.name) }
        figure.edges = BoxCompletion.edges
        return figure
    }

    /// Each point by name, and "O" for the origin when no point of that name is given.
    static func namedVectors(_ points: [Vertex]) -> [String: Vector3] {
        var named = Dictionary(points.map { ($0.name, $0.vector) }, uniquingKeysWith: { first, _ in first })
        if named["O"] == nil { named["O"] = Vector3(0, 0, 0) }
        return named
    }

    /// "AB", "A-B", "AA'", "A1B1" → the two points.
    static func ends(of edge: String, in named: [String: Vector3]) -> (Vector3, Vector3)? {
        if edge.contains("-") {
            let parts = edge.split(separator: "-").map(String.init)
            guard parts.count == 2, let a = named[parts[0]], let b = named[parts[1]] else { return nil }
            return (a, b)
        }
        // Every split into two known names; one only, so "AB1" is never read two ways.
        let characters = Array(edge)
        let splits = (1..<max(characters.count, 1)).compactMap { cut -> (Vector3, Vector3)? in
            guard let a = named[String(characters[..<cut])], let b = named[String(characters[cut...])] else { return nil }
            return (a, b)
        }
        return splits.count == 1 ? splits[0] : nil
    }
}

extension SpaceFigure {
    /// The turn and tilt a still picture shows: open enough that no face is edge-on.
    static let stillYaw = 0.62, stillPitch = 0.48

    /// The figure laid out for a still 10 × 6 picture, its names sized as the
    /// renderer draws a 14 pt label at about 46 points a unit.
    func stillDrawing() -> Drawing? {
        guard let figure = validated() else { return nil }
        let text = 14.0 / 46
        let frame = Frame(width: 10, height: 6, yUp: true, textSize: text, axes: false)
        return figure.drawing(yaw: Self.stillYaw, pitch: Self.stillPitch, in: frame) { string, _ in
            (Double(string.count) * 0.62 * text + 0.06, 1.25 * text)
        }
    }

    /// Oblique Oxyz: the box, every named vertex, the line and where the plane cuts the box.
    /// A flat plot of the same points piles up vertices that differ only in depth.
    func projectedIllustration(title: String, labelOrigin: Bool = true, yaw: Double = stillYaw, pitch: Double = stillPitch) -> Illustration? {
        guard let figure = validated() else { return nil }
        let text = 14.0 / 46
        let frame = Frame(width: 10, height: 6, yUp: true, textSize: text, axes: false)
        let drawing = figure.drawing(
            yaw: yaw, pitch: pitch, in: frame, labelOrigin: labelOrigin,
            measure: { string, _ in (Double(string.count) * 0.62 * text + 0.06, 1.25 * text) }
        )
        func n(_ value: Double) -> String { String(format: "%.4f", value) }
        var elements: [Illustration.Element] = []
        for stroke in drawing.strokes {
            let color: String
            switch stroke.role {
            case .axis, .frame: color = "muted"
            case .edge: color = "white"
            case .line: color = "accent"
            case .plane: color = "second"
            }
            elements.append(.init(
                kind: .line, x: n(stroke.from.x), y: n(stroke.from.y), x2: n(stroke.to.x), y2: n(stroke.to.y),
                color: color, dashed: nil
            ))
        }
        for dot in drawing.dots {
            elements.append(.init(kind: .point, x: n(dot.at.x), y: n(dot.at.y), color: "white"))
        }
        // Each name exactly where the layout put it: centred in its box.
        for name in drawing.names {
            let color: String
            switch name.role {
            case .axis, .origin: color = "muted"
            case .vertex: color = "white"
            case .line: color = "accent"
            case .plane: color = "second"
            }
            // Vertex letters beside their dots; axis, line and plane names as laid out.
            let at = (name.box.midX, name.box.midY)
            elements.append(.init(kind: .label, x: n(at.0), y: n(at.1), text: name.text, color: color, anchor: "center"))
        }
        guard !elements.isEmpty else { return nil }
        return Illustration(title: title.isEmpty ? "Figure" : title, width: 10, height: 6, duration: nil, parameters: [], elements: elements)
    }
}
