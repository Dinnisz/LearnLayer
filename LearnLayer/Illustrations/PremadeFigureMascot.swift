//
//  PremadeFigureMascot.swift
//  LearnLayer
//

import Foundation

/// The mascot sphere's trip into a physics scene: it starts in a corner of the
/// exercise screen, glides slowly to `target` (with a small hop), and its
/// outline then morphs into the object of the scene.
struct MascotTrip {
    var corner = Point2D(x: 0.65, y: 5.05)
    var target: Point2D
    var moveStart = 0.3, moveEnd = 3.0
    var morphStart = 2.4, morphEnd = 3.6
    var radius = 0.24
    var hop = 0.35

    var travel: String { Anim.smoothRamp(moveStart, moveEnd) }
    var morph: String { Anim.smoothRamp(morphStart, morphEnd) }

    /// Where the sphere is on its way; it rests at `target`.
    var x: String { "\(Anim.lit(corner.x))+\(Anim.lit(target.x - corner.x))*\(travel)" }
    var y: String { "\(Anim.lit(corner.y))+\(Anim.lit(target.y - corner.y))*\(travel)+\(Anim.lit(hop))*sin(pi*\(travel))" }
}

// MARK: - Shapes

extension PremadeFigure {
    /// A piecewise-linear closed or open path through `points`, as expressions in
    /// `s` from 0 to 1 (knots by length), so it can be blended with a circle.
    static func polylineExpressions(_ points: [Point2D]) -> (x: String, y: String) {
        guard let start = points.first else { return ("0", "0") }
        var kept = [start]
        var lengths = [0.0]
        for point in points.dropFirst() {
            let last = kept[kept.count - 1]
            let step = hypot(point.x - last.x, point.y - last.y)
            if step < 1e-9 { continue }
            kept.append(point)
            lengths.append(lengths[lengths.count - 1] + step)
        }
        let total = max(lengths[lengths.count - 1], 1e-9)
        var xs = Anim.lit(start.x), ys = Anim.lit(start.y)
        for index in 0..<(kept.count - 1) {
            let k0 = lengths[index] / total, k1 = lengths[index + 1] / total
            let ramp = Anim.clamp01("((s-\(Anim.lit(k0)))/\(Anim.n(max(k1 - k0, 1e-5))))")
            let dx = kept[index + 1].x - kept[index].x, dy = kept[index + 1].y - kept[index].y
            if abs(dx) > 1e-9 { xs += "+\(Anim.lit(dx))*\(ramp)" }
            if abs(dy) > 1e-9 { ys += "+\(Anim.lit(dy))*\(ramp)" }
        }
        return ("(\(xs))", "(\(ys))")
    }

    /// Side view of a car facing right, with its feet (the lowest point of the wheels) at y = 0.
    enum CarArt {
        static let wheelRadius = 0.15
        static let wheelXs = [-0.34, 0.34]
        /// Half the height of the silhouette: the car's centre above the ground.
        static let halfHeight = 0.31

        /// Body outline, counter-clockwise from the rear bumper, with a round arch over each wheel.
        static var outline: [Point2D] {
            var points = [Point2D(x: -0.56, y: 0.13), Point2D(x: -0.53, y: 0.13)]
            for centre in wheelXs {
                for degrees in stride(from: 180.0, through: 0.0, by: -30.0) {
                    let radians = degrees * Double.pi / 180
                    points.append(Point2D(x: centre + 0.19 * cos(radians), y: 0.13 + 0.19 * sin(radians)))
                }
            }
            points += [
                Point2D(x: 0.56, y: 0.13), Point2D(x: 0.58, y: 0.18), Point2D(x: 0.58, y: 0.30), Point2D(x: 0.52, y: 0.36),
                Point2D(x: 0.34, y: 0.41), Point2D(x: 0.12, y: 0.62), Point2D(x: -0.18, y: 0.62), Point2D(x: -0.38, y: 0.42),
                Point2D(x: -0.52, y: 0.40), Point2D(x: -0.58, y: 0.34), Point2D(x: -0.58, y: 0.18),
            ]
            return points
        }

        /// The outline around its centre, for the morph.
        static var centred: [Point2D] { outline.map { Point2D(x: $0.x, y: $0.y - halfHeight) } }

        static let windows: [[Point2D]] = [
            [Point2D(x: -0.34, y: 0.43), Point2D(x: -0.20, y: 0.58), Point2D(x: -0.04, y: 0.58), Point2D(x: -0.04, y: 0.43)],
            [Point2D(x: 0.02, y: 0.43), Point2D(x: 0.02, y: 0.58), Point2D(x: 0.11, y: 0.58), Point2D(x: 0.28, y: 0.43)],
        ]
    }

    /// A rounded rectangle turned by `angle`, around its centre, counter-clockwise from its lower-left corner.
    static func rotatedBox(width: Double, height: Double, angle: Double, chamfer: Double = 0.05) -> [Point2D] {
        let w = width / 2, h = height / 2, c = chamfer
        let corners = c > 0
            ? [(-w + c, -h), (w - c, -h), (w, -h + c), (w, h - c), (w - c, h), (-w + c, h), (-w, h - c), (-w, -h + c)]
            : [(-w, -h), (w, -h), (w, h), (-w, h)]
        let turnCos = cos(angle), turnSin = sin(angle)
        return corners.map { Point2D(x: $0.0 * turnCos - $0.1 * turnSin, y: $0.0 * turnSin + $0.1 * turnCos) }
    }

    /// The range of x(t) over [0, tMax], with room around it; an extreme inside the interval counts.
    static func motionRange(x0: Double, v0: Double, a: Double, tMax: Double) -> (low: Double, high: Double) {
        var values = [x0, kinematicPosition(x0: x0, v0: v0, a: a, t: tMax)]
        if abs(a) > 1e-9 {
            let turn = -v0 / a
            if turn > 0, turn < tMax { values.append(kinematicPosition(x0: x0, v0: v0, a: a, t: turn)) }
        }
        var low = (values.min() ?? x0) - 0.4, high = (values.max() ?? x0) + 0.4
        if high - low < 1 { low -= 0.5; high += 0.5 }
        return (low, high)
    }
}

// MARK: - Drawing

extension FigureCanvas {
    /// One closed curve that is the mascot sphere at first and the outline `shape`
    /// (around its centre) once `trip.morph` reaches 1. The centre is an expression.
    mutating func mascotBody(trip: MascotTrip, centerX: String, centerY: String, shape: [Point2D], color: String = "accent") {
        guard let first = shape.first else { return }
        let (shapeX, shapeY) = PremadeFigure.polylineExpressions(shape + [first])
        let phase = atan2(first.y, first.x)
        let turn = "2*pi*s+\(Anim.lit(phase))"
        let morph = trip.morph
        let r = Anim.lit(trip.radius)
        curve(x: "(\(centerX))+(1-\(morph))*\(r)*cos(\(turn))+\(morph)*\(shapeX)",
              y: "(\(centerY))+(1-\(morph))*\(r)*sin(\(turn))+\(morph)*\(shapeY)",
              from: "0", to: "1", color: color)
    }

    /// An arc of a circle around an expression centre, drawn between angles `from` and `to` (radians; `to` may be an expression).
    mutating func arc(centerX: String, centerY: String, radius: Double, shift: Point2D = Point2D(x: 0, y: 0), from: Double, to: String,
                      color: String, visible: String? = nil) {
        curve(x: "(\(centerX))+\(Anim.lit(shift.x))+\(Anim.lit(radius))*cos(s)",
              y: "(\(centerY))+\(Anim.lit(shift.y))+\(Anim.lit(radius))*sin(s)",
              from: Anim.n(from), to: to, color: color, visible: visible)
    }

    /// The shine on the sphere's upper left, shown until `until` (nil: always).
    mutating func sphereHighlight(centerX: String, centerY: String, radius: Double, until: Double? = nil) {
        arc(centerX: centerX, centerY: centerY, radius: 0.6 * radius, shift: Point2D(x: -0.08 * radius, y: 0.08 * radius),
            from: 1.75, to: Anim.n(3.3), color: "white", visible: until.map { "\(Anim.lit($0))-t" })
    }

    /// Shading on the lower right that draws itself between `start` and `end`: a flat sphere becomes a ball.
    mutating func sphereShading(centerX: String, centerY: String, radius: Double, start: Double, end: Double) {
        let ramp = Anim.smoothRamp(start, end)
        arc(centerX: centerX, centerY: centerY, radius: 0.82 * radius, shift: Point2D(x: -0.06 * radius, y: 0.06 * radius),
            from: -1.5, to: "\(Anim.n(-1.5))+\(Anim.n(1.65))*\(ramp)", color: "second", visible: Anim.after(start))
        arc(centerX: centerX, centerY: centerY, radius: 0.56 * radius, shift: Point2D(x: -0.1 * radius, y: 0.1 * radius),
            from: -1.4, to: "\(Anim.n(-1.4))+\(Anim.n(1.4))*\(ramp)", color: "muted", visible: Anim.after(start))
    }

    /// A closed polygon of lines whose corners are offsets from an expression origin.
    mutating func polygon(_ points: [Point2D], originX: String, originY: String, color: String, visible: String? = nil) {
        for index in points.indices {
            let from = points[index], to = points[(index + 1) % points.count]
            line("(\(originX))+\(Anim.lit(from.x))", "(\(originY))+\(Anim.lit(from.y))",
                 "(\(originX))+\(Anim.lit(to.x))", "(\(originY))+\(Anim.lit(to.y))", color: color, visible: visible)
        }
    }
}
