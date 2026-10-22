//
//  PremadeFigureMascot.swift
//  LearnLayer
//

import Foundation

/// The mascot sphere's trip into a physics scene: it starts where the tutor's body rests
/// (the stage passes that point in as `mascotX`, `mascotY`; the corner stands in when
/// there is no stage), glides slowly (calm ease, a small hop) to `target`, and its
/// outline then morphs, with a gentle spring, into the object of the scene. The stage
/// hides its own body while this one is out, so there is only ever one.
struct MascotTrip {
    var corner = CompiledIllustration.defaultMascotStart
    var target: Point2D
    /// False when Settings turned the mascot off: there is no sphere, so the object is
    /// there from the first frame and the rest of the scene runs on a short lead-in.
    var shown = AppPreferences.standard.mascotEnabled
    var radius = 0.3
    var hop = 0.4

    var moveStart: Double { shown ? 0.4 : 0.1 }
    var moveEnd: Double { shown ? 3.6 : 0.3 }
    var morphStart: Double { shown ? 3.0 : 0.1 }
    var morphEnd: Double { shown ? 4.6 : 0.3 }

    var travel: String { shown ? Anim.smootherRamp(moveStart, moveEnd) : "1" }
    var morph: String { shown ? Anim.springRamp(morphStart, morphEnd) : "1" }

    /// Where the sphere is on its way; it rests at `target`.
    var x: String { "mascotX+(\(Anim.lit(target.x))-mascotX)*\(travel)" }
    var y: String { "mascotY+(\(Anim.lit(target.y))-mascotY)*\(travel)+\(Anim.lit(hop))*sin(pi*\(travel))" }

    /// Until this second the stage's own body is out of its corner, standing in the figure.
    var holdsUntil: Double { morphEnd }
}

// MARK: - Paths

/// A path built from straight runs and cubic Béziers, sampled densely.
struct SmoothPath {
    private(set) var points: [Point2D] = []

    init(start: Point2D) { points = [start] }

    mutating func line(to end: Point2D) { points.append(end) }

    mutating func curve(to end: Point2D, _ c1: Point2D, _ c2: Point2D, steps: Int = 8) {
        guard let start = points.last else { return }
        for step in 1...steps {
            let t = Double(step) / Double(steps), u = 1 - t
            points.append(Point2D(
                x: u * u * u * start.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * end.x,
                y: u * u * u * start.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * end.y))
        }
    }

    /// Half a circle over the top, from the left end to the right end (counter-clockwise on a bottom edge).
    mutating func arch(centre: Point2D, radius: Double, steps: Int = 10) {
        for step in 1...steps {
            let angle = Double.pi * (1 - Double(step) / Double(steps))
            points.append(Point2D(x: centre.x + radius * cos(angle), y: centre.y + radius * sin(angle)))
        }
    }
}

extension PremadeFigure {
    /// A figure whose sphere is the tutor's body on a trip: the stage keeps its own body out of the way until `holdsUntil`.
    func tagged(_ scene: Illustration?, trip: MascotTrip) -> Illustration? {
        guard var scene else { return nil }
        scene.mascotHoldsUntil = trip.holdsUntil
        return tagged(scene)
    }

    /// `count` segments of equal length along `points` (a closed path repeats its first point at the end),
    /// as the evenly spaced outline a `.shape` morphs from a circle into.
    static func resampled(_ points: [Point2D], count: Int) -> [[Double]] {
        guard points.count > 1 else { return points.map { [$0.x, $0.y] } }
        var lengths = [0.0]
        for index in 1..<points.count {
            lengths.append(lengths[index - 1] + hypot(points[index].x - points[index - 1].x, points[index].y - points[index - 1].y))
        }
        let total = max(lengths[lengths.count - 1], 1e-9)
        var result: [[Double]] = []
        var segment = 0
        for step in 0...count {
            let target = total * Double(step) / Double(count)
            while segment < points.count - 2, lengths[segment + 1] < target { segment += 1 }
            let span = max(lengths[segment + 1] - lengths[segment], 1e-9)
            let along = max(0, min(1, (target - lengths[segment]) / span))
            result.append([points[segment].x + (points[segment + 1].x - points[segment].x) * along,
                           points[segment].y + (points[segment + 1].y - points[segment].y) * along])
        }
        return result
    }

    /// Side view of a small hatchback facing right, feet (lowest point of the wheels) at y = 0.
    enum CarArt {
        /// Everything below is drawn for a 1.8-long car and scaled by this.
        static let k = 1.25
        static let wheelRadius = 0.2 * k
        static let wheelXs = [-0.42 * k, 0.42 * k]
        static let archRadius = 0.24 * k
        static let sill = 0.2 * k
        /// Half the height of the silhouette: the car's centre above the ground.
        static let halfHeight = 0.41 * k

        static func p(_ x: Double, _ y: Double) -> Point2D { Point2D(x: x * k, y: y * k) }

        /// Body outline, counter-clockwise from the left end of the rear arch, with round arches over the wheels.
        static var outline: [Point2D] {
            var path = SmoothPath(start: Point2D(x: wheelXs[0] - archRadius, y: sill))
            path.arch(centre: p(wheelXs[0], sill), radius: archRadius)
            path.line(to: Point2D(x: wheelXs[1] - archRadius, y: sill))
            path.arch(centre: p(wheelXs[1], sill), radius: archRadius)
            path.line(to: Point2D(x: 0.77 * k, y: sill))
            path.curve(to: p(0.89, 0.34), p(0.88, 0.2), p(0.89, 0.25))
            path.curve(to: p(0.72, 0.52), p(0.89, 0.45), p(0.84, 0.50))
            path.curve(to: p(0.36, 0.60), p(0.55, 0.54), p(0.45, 0.56))
            path.curve(to: p(0.10, 0.80), p(0.28, 0.64), p(0.22, 0.77))
            path.curve(to: p(-0.38, 0.76), p(-0.05, 0.84), p(-0.25, 0.84))
            path.curve(to: p(-0.66, 0.55), p(-0.48, 0.68), p(-0.55, 0.58))
            path.curve(to: p(-0.89, 0.40), p(-0.78, 0.54), p(-0.88, 0.52))
            path.curve(to: Point2D(x: -0.77 * k, y: sill), p(-0.90, 0.30), p(-0.89, 0.22))
            path.line(to: Point2D(x: wheelXs[0] - archRadius, y: sill))
            return path.points
        }

        /// The outline around its centre, for the morph.
        static var centred: [Point2D] { outline.map { Point2D(x: $0.x, y: $0.y - halfHeight) } }

        /// Closed glass shapes, front and rear.
        static var windows: [[Point2D]] {
            var front = SmoothPath(start: p(0.04, 0.60))
            front.line(to: p(0.04, 0.77))
            front.curve(to: p(0.30, 0.60), p(0.14, 0.79), p(0.22, 0.72))
            var rear = SmoothPath(start: p(-0.06, 0.60))
            rear.line(to: p(-0.06, 0.77))
            rear.curve(to: p(-0.47, 0.60), p(-0.20, 0.80), p(-0.37, 0.74))
            return [front.points, rear.points]
        }
    }

    /// A rounded rectangle turned by `angle`, around its centre, counter-clockwise from its lower-left corner.
    static func rotatedBox(width: Double, height: Double, angle: Double, chamfer: Double = 0.07) -> [Point2D] {
        let w = width / 2, h = height / 2
        var local = SmoothPath(start: Point2D(x: -w + chamfer, y: -h))
        let c = chamfer, k = 0.45 * chamfer
        if c > 0 {
            local.line(to: Point2D(x: w - c, y: -h))
            local.curve(to: Point2D(x: w, y: -h + c), Point2D(x: w - k, y: -h), Point2D(x: w, y: -h + k), steps: 4)
            local.line(to: Point2D(x: w, y: h - c))
            local.curve(to: Point2D(x: w - c, y: h), Point2D(x: w, y: h - k), Point2D(x: w - k, y: h), steps: 4)
            local.line(to: Point2D(x: -w + c, y: h))
            local.curve(to: Point2D(x: -w, y: h - c), Point2D(x: -w + k, y: h), Point2D(x: -w, y: h - k), steps: 4)
            local.line(to: Point2D(x: -w, y: -h + c))
            local.curve(to: Point2D(x: -w + c, y: -h), Point2D(x: -w, y: -h + k), Point2D(x: -w + k, y: -h), steps: 4)
        } else {
            local = SmoothPath(start: Point2D(x: -w, y: -h))
            for corner in [(w, -h), (w, h), (-w, h)] { local.line(to: Point2D(x: corner.0, y: corner.1)) }
        }
        let turnCos = cos(angle), turnSin = sin(angle)
        return local.points.map { Point2D(x: $0.x * turnCos - $0.y * turnSin, y: $0.x * turnSin + $0.y * turnCos) }
    }

    /// Points around an ellipse, for small filled details.
    static func ellipsePoints(centre: Point2D, rx: Double, ry: Double, count: Int = 14) -> [Point2D] {
        (0..<count).map { index in
            let angle = 2 * Double.pi * Double(index) / Double(count)
            return Point2D(x: centre.x + rx * cos(angle), y: centre.y + ry * sin(angle))
        }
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
    /// A `.shape` element: a fixed outline placed at an expression origin.
    mutating func shapeElement(_ points: [[Double]], x: String, y: String, scaleX: String? = nil, scaleY: String? = nil,
                               radius: String? = nil, morph: String? = nil, from: String? = nil, to: String? = nil,
                               color: String, fill: Double? = nil, stroke: Bool = true, visible: String? = nil) {
        elements.append(.init(kind: .shape, x: x, y: y, r: radius, w: scaleX, h: scaleY, color: color, fill: fill,
                              stroke: stroke ? nil : false, from: from, to: to, morph: morph, points: points, visible: visible))
    }

    /// One closed shape that is the mascot sphere at first and the outline `shape`
    /// (around its centre) once `trip.morph` reaches 1: every point of the circle
    /// slides to its place on the outline, so the form flows from one to the other.
    mutating func mascotBody(trip: MascotTrip, centerX: String, centerY: String, shape: [Point2D], color: String = "accent",
                             fill: Double = 0.92) {
        guard let first = shape.first else { return }
        shapeElement(PremadeFigure.resampled(shape + [first], count: 160), x: centerX, y: centerY, radius: Anim.lit(trip.radius),
                     morph: trip.morph, color: color, fill: fill, stroke: false)
    }

    /// A closed shape (points around an expression origin), outlined and softly filled.
    mutating func shape(_ points: [Point2D], originX: String, originY: String, color: String, fill: Double? = nil,
                        stroke: Bool = true, visible: String? = nil) {
        guard let first = points.first else { return }
        shapeElement((points + [first]).map { [$0.x, $0.y] }, x: originX, y: originY, color: color, fill: fill, stroke: stroke,
                     visible: visible)
    }

    /// A flat ellipse filled in soft layers: a shadow without hard edges.
    mutating func softShadow(centerX: String, centerY: String, halfWidth: String, halfHeight: Double, strength: Double = 0.3,
                             visible: String? = nil) {
        let unit = PremadeFigure.ellipsePoints(centre: Point2D(x: 0, y: 0), rx: 1, ry: 1, count: 40)
        let closed = (unit + [unit[0]]).map { [$0.x, $0.y] }
        for (scale, opacity) in [(1.0, strength * 0.5), (0.78, strength * 0.7), (0.55, strength)] {
            shapeElement(closed, x: centerX, y: centerY, scaleX: "\(Anim.lit(scale))*(\(halfWidth))", scaleY: Anim.lit(scale * halfHeight),
                         color: "shadow", fill: opacity, stroke: false, visible: visible)
        }
    }

    /// An arc of a circle around an expression centre between two angles (radians), drawn from its start
    /// to the fraction `progress` (an expression from 0 to 1) of its length.
    mutating func arc(centerX: String, centerY: String, radius: Double, shift: Point2D = Point2D(x: 0, y: 0), from: Double, to: Double,
                      progress: String = "1", color: String, visible: String? = nil) {
        let points = (0...24).map { step -> [Double] in
            let angle = from + (to - from) * Double(step) / 24
            return [shift.x + radius * cos(angle), shift.y + radius * sin(angle)]
        }
        shapeElement(points, x: centerX, y: centerY, from: "0", to: progress, color: color, visible: visible)
    }

    /// The app's mascot face on the orb: the thin white ring round it and two eyes. They shrink away as the
    /// outline starts to morph, so the new form is not left wearing a face.
    mutating func mascotFace(trip: MascotTrip, centerX: String, centerY: String) {
        guard trip.shown else { return }
        let r = trip.radius, halo = 0.27 * r
        let fade = Anim.smootherRamp(trip.morphStart - 0.2, trip.morphStart + 0.35)
        let visible = "\(Anim.lit(trip.morphStart + 0.35))-t"
        ring(centerX, centerY, radius: "\(Anim.lit(r + halo))-\(Anim.lit(halo))*\(fade)", color: "muted", visible: visible)
        let eye = PremadeFigure.ellipsePoints(centre: Point2D(x: 0, y: 0), rx: 1, ry: 1, count: 20)
        let closed = (eye + [eye[0]]).map { [$0.x, $0.y] }
        for side in [-1.0, 1.0] {
            shapeElement(closed, x: "(\(centerX))+\(Anim.lit(side * 0.34 * r))", y: "(\(centerY))+\(Anim.lit(0.22 * r))",
                         scaleX: "\(Anim.lit(0.16 * r))*(1-\(fade))", scaleY: "\(Anim.lit(0.15 * r))*(1-\(fade))",
                         color: "white", fill: 0.95, stroke: false, visible: visible)
        }
    }
}
