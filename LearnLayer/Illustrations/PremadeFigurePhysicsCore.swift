//
//  PremadeFigurePhysicsCore.swift
//  LearnLayer
//

import Foundation

// MARK: - Plane geometry

extension Point2D {
    func distance(to other: Point2D) -> Double { hypot(x - other.x, y - other.y) }
}

extension Segment2D {
    var length: Double { hypot(x2 - x1, y2 - y1) }
}

enum PlaneGeometry {
    /// The part of the segment inside the box, nil when none of it is.
    static func clip(_ segment: Segment2D, minX: Double, maxX: Double, minY: Double, maxY: Double) -> Segment2D? {
        var low = 0.0, high = 1.0
        let dx = segment.x2 - segment.x1, dy = segment.y2 - segment.y1
        let checks: [(Double, Double)] = [
            (-dx, segment.x1 - minX), (dx, maxX - segment.x1),
            (-dy, segment.y1 - minY), (dy, maxY - segment.y1),
        ]
        for (direction, distance) in checks {
            if abs(direction) < 1e-12 {
                if distance < 0 { return nil }
                continue
            }
            let ratio = distance / direction
            if direction < 0 {
                if ratio > high { return nil }
                low = max(low, ratio)
            } else {
                if ratio < low { return nil }
                high = min(high, ratio)
            }
        }
        return Segment2D(x1: segment.x1 + low * dx, y1: segment.y1 + low * dy,
                         x2: segment.x1 + high * dx, y2: segment.y1 + high * dy)
    }

    private static func orientation(_ a: Point2D, _ b: Point2D, _ c: Point2D) -> Double {
        let first: Double = (b.x - a.x) * (c.y - a.y)
        let second: Double = (b.y - a.y) * (c.x - a.x)
        return first - second
    }

    /// True when the two segments cross at a point inside both. Touching ends and
    /// collinear overlaps are not crossings.
    static func properlyCross(_ a: Segment2D, _ b: Segment2D, tolerance: Double = 1e-9) -> Bool {
        let a1 = Point2D(x: a.x1, y: a.y1), a2 = Point2D(x: a.x2, y: a.y2)
        let b1 = Point2D(x: b.x1, y: b.y1), b2 = Point2D(x: b.x2, y: b.y2)
        let o1 = orientation(a1, a2, b1), o2 = orientation(a1, a2, b2)
        let o3 = orientation(b1, b2, a1), o4 = orientation(b1, b2, a2)
        guard min(abs(o1), abs(o2), abs(o3), abs(o4)) > tolerance else { return false }
        return o1 * o2 < 0 && o3 * o4 < 0
    }

    /// Points along the polyline at equal arc length (the last point is kept).
    static func resample(_ points: [Point2D], spacing: Double) -> [Point2D] {
        guard var last = points.first else { return [] }
        var result: [Point2D] = [last]
        var carried = 0.0
        for point in points.dropFirst() {
            var remaining = last.distance(to: point)
            guard remaining > 1e-12 else { continue }
            let ux = (point.x - last.x) / remaining, uy = (point.y - last.y) / remaining
            var from = last
            while carried + remaining >= spacing {
                let step = spacing - carried
                from = Point2D(x: from.x + ux * step, y: from.y + uy * step)
                result.append(from)
                remaining -= step
                carried = 0
            }
            carried += remaining
            last = point
        }
        if let end = points.last, let tail = result.last, tail.distance(to: end) > 1e-6 { result.append(end) }
        return result
    }

    /// The point at `fraction` (0…1) of the polyline's length, with the unit direction there.
    static func along(_ points: [Point2D], fraction: Double) -> (point: Point2D, ux: Double, uy: Double)? {
        guard points.count >= 2 else { return nil }
        var total = 0.0
        for index in 1..<points.count { total += points[index - 1].distance(to: points[index]) }
        guard total > 1e-9 else { return nil }
        var target = total * min(max(fraction, 0), 1)
        for index in 1..<points.count {
            let a = points[index - 1], b = points[index]
            let length = a.distance(to: b)
            if length > 1e-12, target <= length || index == points.count - 1 {
                let t = min(target / length, 1)
                return (Point2D(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), (b.x - a.x) / length, (b.y - a.y) / length)
            }
            target -= length
        }
        return nil
    }
}

// MARK: - Field line tracer

/// Follows a vector field with a midpoint step that shrinks near the anchors
/// (charges, wires), so lines meet a point source cleanly.
struct FieldTracer {
    typealias Field = (Point2D) -> (x: Double, y: Double)

    struct Result {
        var points: [Point2D]
        /// The anchor the line ended on, if it stopped on one.
        var stop: Int?
        /// The line came back to where it started.
        var closed: Bool
    }

    var field: Field
    var anchors: [Point2D]
    var stopRadius = 0.18
    var centre = Point2D(x: 5, y: 3)
    /// The trace ends when it leaves this half-size box round `centre`.
    var half = 30.0
    var maxSteps = 6000
    /// Step length as a fraction of the distance to the nearest anchor, and its floor.
    var stepScale = 0.05
    var minStep = 0.02

    private func unit(_ vector: (x: Double, y: Double)) -> (x: Double, y: Double)? {
        let size = hypot(vector.x, vector.y)
        guard size.isFinite, size > 1e-12 else { return nil }
        return (vector.x / size, vector.y / size)
    }

    func trace(from start: Point2D, forward: Bool = true, stops: [Int] = []) -> Result {
        let sign: Double = forward ? 1 : -1
        var points: [Point2D] = [start]
        var current = start
        for step in 0..<maxSteps {
            for index in stops where current.distance(to: anchors[index]) < stopRadius {
                return Result(points: points, stop: index, closed: false)
            }
            if abs(current.x - centre.x) > half || abs(current.y - centre.y) > half {
                return Result(points: points, stop: nil, closed: false)
            }
            var near = 1.0
            if let closest = anchors.map({ current.distance(to: $0) }).min() { near = closest }
            let h = min(max(stepScale * near, minStep), 0.4)
            guard let first = unit(field(current)) else { break }
            let middle = Point2D(x: current.x + sign * first.x * h / 2, y: current.y + sign * first.y * h / 2)
            guard let second = unit(field(middle)) else { break }
            current = Point2D(x: current.x + sign * second.x * h, y: current.y + sign * second.y * h)
            points.append(current)
            if step > 40, current.distance(to: start) < h * 1.5 {
                points.append(start)
                return Result(points: points, stop: nil, closed: true)
            }
        }
        return Result(points: points, stop: nil, closed: false)
    }
}

// MARK: - Electric field of point charges

struct FieldCharge: Equatable {
    var x: Double
    var y: Double
    var q: Double

    var position: Point2D { Point2D(x: x, y: y) }
}

struct FieldLine: Equatable {
    /// In the direction of the field.
    var points: [Point2D]
    /// The charge the line starts on; nil when it comes from far away.
    var source: Int?
    /// The charge the line ends on; nil when it leaves.
    var sink: Int?
}

struct EquipotentialContour: Equatable {
    var level: Double
    var segments: [Segment2D]
}

enum ElectricField {
    static let chargeRadius = 0.18
    /// Lines drawn for the largest charge; the others get as many as their size says.
    static let linesForLargest = 8.0

    /// E at `point` with k = 1.
    static func vector(at point: Point2D, charges: [FieldCharge]) -> (x: Double, y: Double) {
        var ex = 0.0, ey = 0.0
        for charge in charges {
            let dx = point.x - charge.x, dy = point.y - charge.y
            let r2 = max(dx * dx + dy * dy, 1e-6)
            let r3 = r2 * r2.squareRoot()
            ex += charge.q * dx / r3
            ey += charge.q * dy / r3
        }
        return (ex, ey)
    }

    /// V at `point` with k = 1.
    static func potential(at point: Point2D, charges: [FieldCharge]) -> Double {
        var total = 0.0
        for charge in charges {
            let r = max(hypot(point.x - charge.x, point.y - charge.y), 1e-3)
            total += charge.q / r
        }
        return total
    }

    /// Lines per charge, in proportion to |q|, at least one.
    static func lineCounts(_ charges: [FieldCharge]) -> [Int] {
        let largest = charges.map { abs($0.q) }.max() ?? 1
        return charges.map { max(1, Int((linesForLargest * abs($0.q) / largest).rounded())) }
    }

    /// The lines start on positive charges and end on negative ones; where no
    /// positive charge feeds a negative one, lines come in from far away.
    static func lines(charges: [FieldCharge], half: Double = 30) -> [FieldLine] {
        let counts = lineCounts(charges)
        let positives = charges.indices.filter { charges[$0].q > 0 }
        let negatives = charges.indices.filter { charges[$0].q < 0 }
        let tracer = FieldTracer(
            field: { point in ElectricField.vector(at: point, charges: charges) },
            anchors: charges.map { $0.position }, stopRadius: chargeRadius, centre: Point2D(x: 5, y: 3), half: half
        )
        func seed(_ index: Int, _ k: Int) -> Point2D {
            let count = Double(counts[index])
            let angle: Double = Double.pi / count + 2 * Double.pi * Double(k) / count
            return Point2D(x: charges[index].x + chargeRadius * cos(angle), y: charges[index].y + chargeRadius * sin(angle))
        }
        var result: [FieldLine] = []
        for index in positives {
            for k in 0..<counts[index] {
                let start = seed(index, k)
                let run = tracer.trace(from: start, forward: true, stops: negatives)
                result.append(FieldLine(points: run.points, source: index, sink: run.stop))
            }
        }
        for index in negatives {
            for k in 0..<counts[index] {
                let start = seed(index, k)
                let run = tracer.trace(from: start, forward: false, stops: positives)
                // A line that reached a positive charge is already drawn from there.
                if run.stop == nil { result.append(FieldLine(points: Array(run.points.reversed()), source: nil, sink: index)) }
            }
        }
        return result
    }

    /// Level curves of V by marching squares over the box. The grid is offset
    /// a little so no node lies on an axis of symmetry of the charges.
    static func contours(charges: [FieldCharge], levels: [Double], minX: Double, maxX: Double, minY: Double, maxY: Double,
                         cell: Double = 0.12) -> [EquipotentialContour] {
        let nx = Int(((maxX - minX) / cell).rounded(.up)), ny = Int(((maxY - minY) / cell).rounded(.up))
        guard nx > 1, ny > 1 else { return [] }
        func nodeX(_ i: Int) -> Double { minX + 0.0437 + cell * Double(i) }
        func nodeY(_ j: Int) -> Double { minY + 0.0291 + cell * Double(j) }
        var values: [[Double]] = []
        for i in 0...nx {
            var column: [Double] = []
            for j in 0...ny { column.append(potential(at: Point2D(x: nodeX(i), y: nodeY(j)), charges: charges)) }
            values.append(column)
        }
        var result: [EquipotentialContour] = []
        for level in levels {
            var segments: [Segment2D] = []
            for i in 0..<nx {
                for j in 0..<ny {
                    let v00 = values[i][j], v10 = values[i + 1][j], v11 = values[i + 1][j + 1], v01 = values[i][j + 1]
                    var code = 0
                    if v00 >= level { code |= 1 }
                    if v10 >= level { code |= 2 }
                    if v11 >= level { code |= 4 }
                    if v01 >= level { code |= 8 }
                    if code == 0 || code == 15 { continue }
                    let p00 = Point2D(x: nodeX(i), y: nodeY(j)), p10 = Point2D(x: nodeX(i + 1), y: nodeY(j))
                    let p11 = Point2D(x: nodeX(i + 1), y: nodeY(j + 1)), p01 = Point2D(x: nodeX(i), y: nodeY(j + 1))
                    func cross(_ va: Double, _ vb: Double, _ pa: Point2D, _ pb: Point2D) -> Point2D {
                        let t = (level - va) / (vb - va)
                        return Point2D(x: pa.x + t * (pb.x - pa.x), y: pa.y + t * (pb.y - pa.y))
                    }
                    // Edges: 0 bottom, 1 right, 2 top, 3 left.
                    let edges: [Point2D] = [cross(v00, v10, p00, p10), cross(v10, v11, p10, p11), cross(v01, v11, p01, p11), cross(v00, v01, p00, p01)]
                    let pairs: [(Int, Int)]
                    switch code {
                    case 1, 14: pairs = [(3, 0)]
                    case 2, 13: pairs = [(0, 1)]
                    case 3, 12: pairs = [(3, 1)]
                    case 4, 11: pairs = [(1, 2)]
                    case 6, 9: pairs = [(0, 2)]
                    case 7, 8: pairs = [(3, 2)]
                    case 5:
                        let centre = (v00 + v10 + v11 + v01) / 4 >= level
                        pairs = centre ? [(0, 1), (2, 3)] : [(3, 0), (1, 2)]
                    default:
                        let centre = (v00 + v10 + v11 + v01) / 4 >= level
                        pairs = centre ? [(3, 0), (1, 2)] : [(0, 1), (2, 3)]
                    }
                    for (a, b) in pairs {
                        segments.append(Segment2D(x1: edges[a].x, y1: edges[a].y, x2: edges[b].x, y2: edges[b].y))
                    }
                }
            }
            result.append(EquipotentialContour(level: level, segments: segments))
        }
        return result
    }
}

// MARK: - Magnetic field

enum MagneticField {
    /// B (μ₀I/4π = 1) in the plane through the axis of coaxial rings. The axis
    /// is the x axis; `rings` are the x positions of rings of radius `radius`
    /// whose current runs from +y to +z (out of the page at the top), so B on the
    /// axis points to +x.
    static func rings(at point: Point2D, positions: [Double], radius: Double, samples: Int = 48) -> (x: Double, y: Double) {
        var bx = 0.0, by = 0.0
        let step = 2 * Double.pi / Double(samples)
        for x0 in positions {
            let dx = point.x - x0
            for k in 0..<samples {
                let phi = step * (Double(k) + 0.5)
                let c = cos(phi)
                let distanceSquared = dx * dx + point.y * point.y + radius * radius - 2 * radius * point.y * c
                let cube = distanceSquared * distanceSquared.squareRoot()
                guard cube > 1e-9 else { continue }
                bx += (radius * radius - radius * point.y * c) / cube
                by += radius * c * dx / cube
            }
        }
        return (bx * step, by * step)
    }

    /// B round a straight wire (μ₀I/2π = 1) at `point` relative to the wire,
    /// for a current out of the page (counter-clockwise) or into it.
    static func wire(at point: Point2D, out: Bool) -> (x: Double, y: Double) {
        let r2 = max(point.x * point.x + point.y * point.y, 1e-9)
        let sign: Double = out ? 1 : -1
        return (-sign * point.y / r2, sign * point.x / r2)
    }
}

// MARK: - Lenz's law

enum Lenz {
    /// The side of the coil the induced field points to, +1 for +x and −1 for −x,
    /// for a magnet moving along x with `pole` ("N" or "S") facing the coil from the left.
    static func inducedAxialDirection(pole: String, approaching: Bool) -> Int {
        // The magnet's field at the coil points away from an N pole and into an S pole.
        let external = pole == "N" ? 1 : -1
        // The induced field opposes the change: against a growing field, along a shrinking one.
        return approaching ? -external : external
    }
}

// MARK: - Ray optics

struct RaySegment: Equatable {
    var from: Point2D
    var to: Point2D
    /// A construction line: the backward extension of a diverging ray.
    var virtual: Bool
}

struct OpticalImage: Equatable {
    /// The image distance dᵢ of 1/f = 1/d₀ + 1/dᵢ: positive for a real image, negative for a virtual one.
    var distance: Double?
    /// Where the image is on the page's axis. Nil when the image is at infinity.
    var x: Double?
    var height: Double?
    var real: Bool
    var upright: Bool
    var magnification: Double?
}

/// Thin lens and mirror in the paraxial picture. The lens or mirror is at x = 0 and
/// light first travels toward +x; the object is at x = −d with its tip at height h.
enum RayOptics {
    static let degenerate = 1e-9

    // MARK: Lens (f > 0 converging, f < 0 diverging)

    static func lensImage(focal f: Double, distance d: Double, height h: Double) -> OpticalImage {
        if abs(d - f) < degenerate && f > 0 {
            return OpticalImage(distance: nil, x: nil, height: nil, real: false, upright: false, magnification: nil)
        }
        let di = f * d / (d - f)
        let m = -di / d
        return OpticalImage(distance: di, x: di, height: m * h, real: di > 0, upright: m > 0, magnification: m)
    }

    /// The principal rays of a lens: parallel to the axis, through the centre, through the
    /// object-side focus. Each is a list of segments ending at x = `reach`.
    static func lensRays(focal f: Double, distance d: Double, height h: Double, reach: Double) -> [[RaySegment]] {
        let tip = Point2D(x: -d, y: h)
        let image = lensImage(focal: f, distance: d, height: h)
        func finish(_ hit: Point2D, direction: (x: Double, y: Double)) -> [RaySegment] {
            var segments: [RaySegment] = [RaySegment(from: tip, to: hit, virtual: false)]
            guard direction.x > 1e-12 else { return segments }
            let t = (reach - hit.x) / direction.x
            segments.append(RaySegment(from: hit, to: Point2D(x: reach, y: hit.y + direction.y * t), virtual: false))
            if let ix = image.x, let ih = image.height, !image.real {
                segments.append(RaySegment(from: hit, to: Point2D(x: ix, y: ih), virtual: true))
            }
            return segments
        }
        var rays: [[RaySegment]] = []
        // 1. Parallel to the axis, then through the image-side focus (or as if from it).
        let hit1 = Point2D(x: 0, y: h)
        let towardFocus: (x: Double, y: Double) = f > 0 ? (x: f, y: -h) : (x: -f, y: h)
        rays.append(finish(hit1, direction: towardFocus))
        // 2. Through the centre, undeviated.
        rays.append(finish(Point2D(x: 0, y: 0), direction: (x: d, y: -h)))
        // 3. Aimed at the object-side focus, then parallel to the axis.
        if abs(d - f) > degenerate {
            rays.append(finish(Point2D(x: 0, y: -h * f / (d - f)), direction: (x: 1, y: 0)))
        }
        return rays
    }

    // MARK: Spherical mirror (f > 0 concave, f < 0 convex)

    static func mirrorImage(focal f: Double, distance d: Double, height h: Double) -> OpticalImage {
        if abs(d - f) < degenerate && f > 0 {
            return OpticalImage(distance: nil, x: nil, height: nil, real: false, upright: false, magnification: nil)
        }
        let di = f * d / (d - f)
        let m = -di / d
        // A real image is in front of the mirror, at x = −di; a virtual one behind, at x = +|di|.
        return OpticalImage(distance: di, x: -di, height: m * h, real: di > 0, upright: m > 0, magnification: m)
    }

    /// Parallel, focal and centre-of-curvature rays; each ends at x = `reach` (negative, in front).
    static func mirrorRays(focal f: Double, distance d: Double, height h: Double, reach: Double) -> [[RaySegment]] {
        let tip = Point2D(x: -d, y: h)
        let image = mirrorImage(focal: f, distance: d, height: h)
        func finish(_ hit: Point2D, direction: (x: Double, y: Double)) -> [RaySegment] {
            var segments: [RaySegment] = [RaySegment(from: tip, to: hit, virtual: false)]
            guard direction.x < -1e-12 else { return segments }
            let t = (reach - hit.x) / direction.x
            segments.append(RaySegment(from: hit, to: Point2D(x: reach, y: hit.y + direction.y * t), virtual: false))
            if let ix = image.x, let ih = image.height, !image.real {
                segments.append(RaySegment(from: hit, to: Point2D(x: ix, y: ih), virtual: true))
            }
            return segments
        }
        var rays: [[RaySegment]] = []
        // 1. Parallel to the axis, reflected through the focus (or as if from it).
        let focus = Point2D(x: -f, y: 0)
        var away = (x: focus.x - 0, y: focus.y - h)
        if away.x > 0 { away = (x: -away.x, y: -away.y) }
        rays.append(finish(Point2D(x: 0, y: h), direction: away))
        // 2. Aimed at the focus, reflected parallel to the axis.
        if abs(d - f) > degenerate {
            rays.append(finish(Point2D(x: 0, y: -h * f / (d - f)), direction: (x: -1, y: 0)))
        }
        // 3. Aimed at the centre of curvature, reflected back along itself.
        if abs(d - 2 * f) > degenerate {
            let hit = Point2D(x: 0, y: -2 * h * f / (d - 2 * f))
            let incoming = (x: hit.x - tip.x, y: hit.y - tip.y)
            rays.append(finish(hit, direction: (x: -incoming.x, y: -incoming.y)))
        }
        return rays
    }

    /// A ray from `source` to the plane mirror at x = 0, height `hitHeight`, and its
    /// reflection by the law (equal angles to the normal), ending at x = `reach`.
    static func planeMirrorRay(source: Point2D, hitHeight: Double, reach: Double) -> [RaySegment] {
        let hit = Point2D(x: 0, y: hitHeight)
        let dx = hit.x - source.x, dy = hit.y - source.y
        // Reflection keeps the component along the mirror and flips the one across it.
        let t = (reach - hit.x) / (-dx)
        let end = Point2D(x: reach, y: hit.y + dy * t)
        // Where the reflected ray, extended behind the mirror, lines up with the image.
        let behind = Point2D(x: -source.x, y: source.y)
        return [
            RaySegment(from: source, to: hit, virtual: false),
            RaySegment(from: hit, to: end, virtual: false),
            RaySegment(from: hit, to: behind, virtual: true),
        ]
    }
}

// MARK: - Refraction

enum Refraction {
    /// The angle of the refracted ray from the normal, in radians; nil on total internal reflection.
    static func refractedAngle(n1: Double, n2: Double, incidence: Double) -> Double? {
        let s = n1 * sin(incidence) / n2
        guard abs(s) <= 1 else { return nil }
        return asin(s)
    }

    /// The critical angle in radians, only from the denser to the rarer medium.
    static func criticalAngle(n1: Double, n2: Double) -> Double? {
        guard n1 > n2, n2 > 0 else { return nil }
        return asin(n2 / n1)
    }
}

// MARK: - Prism

struct PrismColor {
    var name: String
    var element: String
    /// Refractive index of dense flint glass at this colour.
    var index: Double
}

enum PrismOptics {
    /// Dense flint glass: n grows from red to violet, so violet bends more.
    static let colors: [PrismColor] = [
        PrismColor(name: "vermelho", element: "red", index: 1.7608),
        PrismColor(name: "laranja", element: "orange", index: 1.7655),
        PrismColor(name: "amarelo", element: "yellow", index: 1.7700),
        PrismColor(name: "verde", element: "green", index: 1.7790),
        PrismColor(name: "azul", element: "blue", index: 1.7919),
        PrismColor(name: "violeta", element: "violet", index: 1.8075),
    ]

    struct Passage {
        var enter: Point2D
        var exit: Point2D
        var exitDirection: (x: Double, y: Double)
        /// Total deviation in radians from the incoming direction.
        var deviation: Double
    }

    /// Vertices of an equilateral prism with the apex up: left, right, apex.
    static func vertices(centreX: Double, baseY: Double, side: Double) -> (left: Point2D, right: Point2D, apex: Point2D) {
        let height = side * 3.0.squareRoot() / 2
        return (Point2D(x: centreX - side / 2, y: baseY), Point2D(x: centreX + side / 2, y: baseY), Point2D(x: centreX, y: baseY + height))
    }

    private static func intersect(origin: Point2D, direction: (x: Double, y: Double), a: Point2D, b: Point2D) -> Point2D? {
        let ex = b.x - a.x, ey = b.y - a.y
        let denominator: Double = direction.x * ey - direction.y * ex
        guard abs(denominator) > 1e-12 else { return nil }
        let t: Double = ((a.x - origin.x) * ey - (a.y - origin.y) * ex) / denominator
        let u: Double = ((a.x - origin.x) * direction.y - (a.y - origin.y) * direction.x) / denominator
        guard t > 1e-9, u >= -1e-9, u <= 1 + 1e-9 else { return nil }
        return Point2D(x: origin.x + direction.x * t, y: origin.y + direction.y * t)
    }

    /// Snell's law in vector form; `normal` points against the incoming ray.
    private static func refract(_ d: (x: Double, y: Double), normal n: (x: Double, y: Double), from n1: Double, to n2: Double) -> (x: Double, y: Double)? {
        let eta = n1 / n2
        let cosI = -(d.x * n.x + d.y * n.y)
        let k = 1 - eta * eta * (1 - cosI * cosI)
        guard k >= 0 else { return nil }
        let factor = eta * cosI - k.squareRoot()
        return (eta * d.x + factor * n.x, eta * d.y + factor * n.y)
    }

    /// Direction of a ray meeting the left face with angle `incidence` (radians) to its normal.
    static func incomingDirection(incidence: Double) -> (x: Double, y: Double) {
        let normalAngle = atan2(0.5, -3.0.squareRoot() / 2)
        let angle = normalAngle + Double.pi + incidence
        return (x: cos(angle), y: sin(angle))
    }

    /// A ray that meets the left face with angle `incidence` (radians) to its normal,
    /// through the prism and out of the right face; nil on total internal reflection.
    static func trace(index: Double, incidence: Double, vertices v: (left: Point2D, right: Point2D, apex: Point2D), aimAt aim: Point2D) -> Passage? {
        // Outward normal of the left face (apex up): pointing up and to the left.
        let leftNormal = (x: -3.0.squareRoot() / 2, y: 0.5)
        let rightNormal = (x: 3.0.squareRoot() / 2, y: 0.5)
        let incoming = incomingDirection(incidence: incidence)
        // Aim at `aim` on the left face.
        let origin = Point2D(x: aim.x - incoming.x * 10, y: aim.y - incoming.y * 10)
        guard let enter = intersect(origin: origin, direction: incoming, a: v.left, b: v.apex),
              let inside = refract(incoming, normal: leftNormal, from: 1, to: index),
              let exit = intersect(origin: enter, direction: inside, a: v.apex, b: v.right),
              let out = refract(inside, normal: (x: -rightNormal.x, y: -rightNormal.y), from: index, to: 1) else { return nil }
        let turned: Double = atan2(out.y, out.x) - atan2(incoming.y, incoming.x)
        return Passage(enter: enter, exit: exit, exitDirection: out, deviation: turned)
    }
}

// MARK: - Double slit and spectrum

enum Interference {
    /// Relative intensity of two ideal narrow slits for a path difference of `fringes` wavelengths.
    static func intensity(pathDifferenceInWavelengths m: Double) -> Double {
        let c = cos(Double.pi * m)
        return c * c
    }

    /// Fringe spacing λL/d in metres (small angles).
    static func fringeSpacing(wavelength: Double, distance: Double, separation: Double) -> Double {
        wavelength * distance / separation
    }
}

struct SpectrumBand {
    var pt: String
    var en: String
    /// Longest and shortest wavelength of the band, in metres.
    var longest: Double
    var shortest: Double
}

enum ElectromagneticSpectrum {
    static let lightSpeed = 299_792_458.0

    /// From long waves to short waves; neighbouring bands share their limit.
    static let bands: [SpectrumBand] = [
        SpectrumBand(pt: "Rádio", en: "Radio", longest: 1e5, shortest: 1),
        SpectrumBand(pt: "Micro-ondas", en: "Microwaves", longest: 1, shortest: 1e-3),
        SpectrumBand(pt: "Infravermelho", en: "Infrared", longest: 1e-3, shortest: 700e-9),
        SpectrumBand(pt: "Visível", en: "Visible", longest: 700e-9, shortest: 400e-9),
        SpectrumBand(pt: "Ultravioleta", en: "Ultraviolet", longest: 400e-9, shortest: 10e-9),
        SpectrumBand(pt: "Raios X", en: "X-rays", longest: 10e-9, shortest: 10e-12),
        SpectrumBand(pt: "Raios gama", en: "Gamma rays", longest: 10e-12, shortest: 1e-14),
    ]

    static func frequency(wavelength: Double) -> Double { lightSpeed / wavelength }
}

// MARK: - Circuit signals

enum CircuitSignals {
    /// Voltage on a capacitor charging through a resistor, as a fraction of the supply.
    static func charging(time: Double, tau: Double) -> Double { 1 - exp(-time / tau) }

    static func discharging(time: Double, tau: Double) -> Double { exp(-time / tau) }

    static func alternating(peak: Double, period: Double, time: Double) -> Double {
        peak * sin(2 * Double.pi * time / period)
    }

    static func rms(peak: Double) -> Double { peak / 2.0.squareRoot() }
}
