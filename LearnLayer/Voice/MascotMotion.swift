//
//  MascotMotion.swift
//  LearnLayer
//

import Foundation

/// What the mascot is shaped like. It morphs between them and never swaps.
nonisolated enum MascotShape: Equatable, Sendable {
    case orb
    /// Underlining, circling and writing.
    case pen
    /// Pointing at a part of a figure or a glyph.
    case arrow
}

nonisolated struct MascotPoint: Equatable, Sendable {
    var x: Double
    var y: Double
}

/// How much of each shape the body is, 0...1. They add up to 1 once normalised.
nonisolated struct MascotMorph: Equatable, Sendable {
    var orb = 1.0
    var pen = 0.0
    var arrow = 0.0

    static func settled(on shape: MascotShape) -> MascotMorph {
        switch shape {
        case .orb: return MascotMorph(orb: 1, pen: 0, arrow: 0)
        case .pen: return MascotMorph(orb: 0, pen: 1, arrow: 0)
        case .arrow: return MascotMorph(orb: 0, pen: 0, arrow: 1)
        }
    }

    var normalized: MascotMorph {
        let orb = max(0, self.orb), pen = max(0, self.pen), arrow = max(0, self.arrow)
        let total = orb + pen + arrow
        guard total > 1e-9 else { return MascotMorph(orb: 1, pen: 0, arrow: 0) }
        return MascotMorph(orb: orb / total, pen: pen / total, arrow: arrow / total)
    }

    /// True while any of the body is a pen or an arrow.
    var isShaped: Bool { normalized.orb < 0.999 }

    func weight(of shape: MascotShape) -> Double {
        switch shape {
        case .orb: return normalized.orb
        case .pen: return normalized.pen
        case .arrow: return normalized.arrow
        }
    }
}

/// The outlines the body morphs between. Each has the same number of points, picked
/// at equal steps along its edge, so a blend of two is a smooth in-between shape.
/// Unit coordinates: radius 1 around the centre, y growing downward.
nonisolated enum MascotShapes {
    static let samples = 64
    /// The pen leans this far: nib to the lower left, barrel up and to the right, like a
    /// pen held by a hand writing. It never turns further; the nib is always the low corner.
    static let penTilt = 32 * Double.pi / 180

    /// The nib of the pen, or the point of the arrow, in unit coordinates.
    static func tip(of shape: MascotShape) -> MascotPoint {
        switch shape {
        case .orb: return MascotPoint(x: 0, y: 0)
        case .pen: return rotated(MascotPoint(x: 0, y: 0.95), by: penTilt)
        case .arrow: return MascotPoint(x: 0, y: 0.95)
        }
    }

    /// Where the body's centre sits so the nib of `shape` is exactly on `stroke`.
    /// `reach` is the outline's unit radius in points. The nib is down and to the
    /// left of the centre for a pen, so the centre is above and to the right of the stroke.
    static func center(placing shape: MascotShape, on stroke: MascotPoint, reach: Double) -> MascotPoint {
        let offset = tip(of: shape)
        return MascotPoint(x: stroke.x - offset.x * reach, y: stroke.y - offset.y * reach)
    }

    /// Width across `axis`, and length along it. Rotation leaves both unchanged.
    static func breadth(_ outline: [MascotPoint], along axis: MascotPoint) -> (across: Double, along: Double) {
        let length = hypot(axis.x, axis.y)
        guard length > 1e-9, !outline.isEmpty else { return (0, 0) }
        let ax = axis.x / length, ay = axis.y / length
        let px = -ay, py = ax
        var minAlong = Double.infinity, maxAlong = -Double.infinity
        var minAcross = Double.infinity, maxAcross = -Double.infinity
        for point in outline {
            let along = point.x * ax + point.y * ay
            let across = point.x * px + point.y * py
            minAlong = min(minAlong, along)
            maxAlong = max(maxAlong, along)
            minAcross = min(minAcross, across)
            maxAcross = max(maxAcross, across)
        }
        return (maxAcross - minAcross, maxAlong - minAlong)
    }

    static let orbOutline: [MascotPoint] = {
        let start = -75.0 * Double.pi / 180
        return (0..<MascotShapes.samples).map { index in
            let angle = start + 2 * Double.pi * Double(index) / Double(MascotShapes.samples)
            return MascotPoint(x: cos(angle), y: sin(angle))
        }
    }()

    static let penOutline: [MascotPoint] = {
        // A short tapered nib that opens into a full barrel, so it reads as a pen and
        // not a needle. The tilt lifts the barrel up and to the right of the nib.
        let body = [
            MascotPoint(x: 0, y: 0.95),
            MascotPoint(x: 0.07, y: 0.68), MascotPoint(x: 0.13, y: 0.46),
            MascotPoint(x: 0.24, y: 0.30), MascotPoint(x: 0.26, y: -0.45),
            MascotPoint(x: 0.20, y: -0.84), MascotPoint(x: 0.08, y: -0.96),
            MascotPoint(x: -0.08, y: -0.96), MascotPoint(x: -0.20, y: -0.84),
            MascotPoint(x: -0.26, y: -0.45), MascotPoint(x: -0.24, y: 0.30),
            MascotPoint(x: -0.13, y: 0.46), MascotPoint(x: -0.07, y: 0.68),
        ]
        return MascotShapes.resample(body.map { MascotShapes.rotated($0, by: MascotShapes.penTilt) }, count: MascotShapes.samples)
    }()

    static let arrowOutline: [MascotPoint] = resample([
        MascotPoint(x: 0, y: -0.9), MascotPoint(x: 0.2, y: -0.9), MascotPoint(x: 0.2, y: 0),
        MascotPoint(x: 0.6, y: 0), MascotPoint(x: 0, y: 0.95), MascotPoint(x: -0.6, y: 0),
        MascotPoint(x: -0.2, y: 0), MascotPoint(x: -0.2, y: -0.9),
    ], count: samples)

    static func outline(_ shape: MascotShape) -> [MascotPoint] {
        switch shape {
        case .orb: return orbOutline
        case .pen: return penOutline
        case .arrow: return arrowOutline
        }
    }

    /// The blend drawn on screen. A straight blend of the outlines collapses toward
    /// the centre, so an in-between shape is rebuilt from the blended radius at each
    /// angle and keeps filling the ring. The pen's share of that blend is a smooth
    /// ellipse until the pen has nearly settled, so the way back to the orb is an
    /// oval rather than a lumpy outline. A settled shape is the outline itself, so
    /// the nib stays where placement expects it.
    static func covering(_ morph: MascotMorph) -> [MascotPoint] {
        let weights = morph.normalized
        if weights.orb > 0.999 { return orbOutline }
        if weights.pen > 0.999 { return penOutline }
        if weights.arrow > 0.999 { return arrowOutline }
        let detail = penDetail(weights.pen)
        let fit = ringFit(orb: weights.orb)
        let blended: [MascotPoint] = (0..<samples).map { index in
            let angle = outlineAngle(index)
            let penRadius = penEllipseRadius(at: angle) * (1 - detail) + penRadii[index] * detail
            let radius = weights.orb * orbRadii[index] + weights.pen * penRadius + weights.arrow * arrowRadii[index]
            return MascotPoint(x: cos(angle) * radius * fit, y: sin(angle) * radius * fit)
        }
        let radial = settledInRing(blended, orb: weights.orb)
        // Sampling by angle rounds off a thin nib and the corners of the arrow, so the
        // last stretch of a morph eases onto the exact outline instead of popping to it.
        let weighted: [(MascotShape, Double)] = [(.orb, weights.orb), (.pen, weights.pen), (.arrow, weights.arrow)]
        let dominant = weighted.max { $0.1 < $1.1 } ?? (.orb, weights.orb)
        let snap = settleSnap(dominant.1)
        guard snap > 0 else { return radial }
        let exact = outline(dominant.0)
        let snapped = zip(radial, exact).map { rebuilt, target in
            MascotPoint(x: rebuilt.x + (target.x - rebuilt.x) * snap, y: rebuilt.y + (target.y - rebuilt.y) * snap)
        }
        // The exact outline can reach the ring, so the blend toward it is held to the
        // same clearance as the rebuilt one; the clearance closes as the shape settles.
        return keptInside(snapped, limit: ringLimit(orb: weights.orb))
    }

    /// How far from the centre an in-between outline may reach: `clearOfRing` inside the
    /// ring, closing to the ring itself as the orb weight nears 0 or 1.
    static func ringLimit(orb: Double) -> Double {
        let away = min(orb, 1 - orb)
        return 1 - clearOfRing * smoothstep(away / 0.05)
    }

    private static func keptInside(_ outline: [MascotPoint], limit: Double) -> [MascotPoint] {
        let reach = outline.map { hypot($0.x, $0.y) }.max() ?? 0
        guard reach > limit else { return outline }
        let scale = limit / reach
        return outline.map { MascotPoint(x: $0.x * scale, y: $0.y * scale) }
    }

    /// 0 until a shape is 90% of the body, then eases to 1 where `covering` returns its outline.
    static func settleSnap(_ weight: Double) -> Double {
        let t = min(1, max(0, (weight - 0.9) / 0.099))
        return t * t * (3 - 2 * t)
    }

    /// Centres an in-between outline's bounds on the ring and keeps it inside, so the
    /// leaf neither sits off to one side nor touches the ring. Both ease out toward
    /// the settled shapes, which are drawn as they are.
    static func settledInRing(_ outline: [MascotPoint], orb: Double) -> [MascotPoint] {
        guard let first = outline.first else { return outline }
        let away = min(orb, 1 - orb)
        let centring = smoothstep(away / 0.12)
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for point in outline {
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minY = min(minY, point.y)
            maxY = max(maxY, point.y)
        }
        let shiftX = (minX + maxX) / 2 * centring, shiftY = (minY + maxY) / 2 * centring
        let moved = outline.map { MascotPoint(x: $0.x - shiftX, y: $0.y - shiftY) }
        return keptInside(moved, limit: ringLimit(orb: orb))
    }

    /// How far inside the ring an in-between outline stays at the most, as a share of the radius.
    static let clearOfRing = 0.045

    private static func smoothstep(_ value: Double) -> Double {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }

    /// How much of the ring the in-between shape fills. It dips to `ringFill` halfway
    /// and is 1 at either end, so a long leaf never touches the ring and always sits
    /// inside it. The outline is already centred on the ring's centre.
    static func ringFit(orb: Double) -> Double {
        let orb = min(1, max(0, orb))
        let open = min(1, max(0, orb / 0.12)) * min(1, max(0, (1 - orb) / 0.12))
        let eased = open * open * (3 - 2 * open)
        return 1 - (1 - ringFill) * 4 * orb * (1 - orb) * eased
    }

    static let ringFill = 0.84

    /// 0 while the pen is still becoming an oval, 1 once the nib and barrel should read.
    private static func penDetail(_ penWeight: Double) -> Double {
        let t = min(1, max(0, (penWeight - 0.78) / 0.20))
        return t * t * (3 - 2 * t)
    }

    /// An ellipse on the pen's axis: the clean shape between the orb and the pen.
    private static func penEllipseRadius(at angle: Double) -> Double {
        let tip = tip(of: .pen)
        let axis = atan2(tip.y, tip.x)
        let delta = angle - axis
        let major = penEllipseMajor
        let minor = penEllipseMinor
        let cosine = cos(delta), sine = sin(delta)
        let denom = (minor * cosine) * (minor * cosine) + (major * sine) * (major * sine)
        return (major * minor) / max(denom.squareRoot(), 1e-6)
    }

    /// The fill's radius while morphing. It eases from the orb out to the white ring
    /// over the first part of the change, then on to the pen, and does not dip.
    static func bodyRadius(orbRadius: Double, shapeRadius: Double, halo: Double, morph: MascotMorph) -> Double {
        let orb = morph.normalized.orb
        let travel = orbRadius * orb + shapeRadius * (1 - orb)
        let opened = min(1, max(0, (1 - orb) / 0.45))
        let expand = opened * opened * (3 - 2 * opened)
        return travel + max(0, halo) * orb * expand
    }

    /// The blend of the three outlines by their weights. The weights ease, so this
    /// is the in-between shape of a fluid morph rather than a swap of silhouettes.
    static func morphed(_ morph: MascotMorph) -> [MascotPoint] {
        let weights = morph.normalized
        return (0..<samples).map { index in
            MascotPoint(
                x: orbOutline[index].x * weights.orb + penOutline[index].x * weights.pen + arrowOutline[index].x * weights.arrow,
                y: orbOutline[index].y * weights.orb + penOutline[index].y * weights.pen + arrowOutline[index].y * weights.arrow
            )
        }
    }

    static func rotated(_ point: MascotPoint, by angle: Double) -> MascotPoint {
        MascotPoint(
            x: point.x * cos(angle) - point.y * sin(angle),
            y: point.x * sin(angle) + point.y * cos(angle)
        )
    }

    /// `count` points at equal distances round a closed polygon, starting at its first corner.
    static func resample(_ polygon: [MascotPoint], count: Int) -> [MascotPoint] {
        guard polygon.count > 1, count > 0 else { return polygon }
        var lengths: [Double] = []
        var total = 0.0
        for index in polygon.indices {
            let from = polygon[index], to = polygon[(index + 1) % polygon.count]
            let length = ((to.x - from.x) * (to.x - from.x) + (to.y - from.y) * (to.y - from.y)).squareRoot()
            lengths.append(length)
            total += length
        }
        var points: [MascotPoint] = []
        var edge = 0
        var edgeStart = 0.0
        for step in 0..<count {
            let distance = total * Double(step) / Double(count)
            while edge < lengths.count - 1, distance >= edgeStart + lengths[edge] {
                edgeStart += lengths[edge]
                edge += 1
            }
            let from = polygon[edge], to = polygon[(edge + 1) % polygon.count]
            let along = lengths[edge] > 0 ? (distance - edgeStart) / lengths[edge] : 0
            points.append(MascotPoint(x: from.x + (to.x - from.x) * along, y: from.y + (to.y - from.y) * along))
        }
        return points
    }

    private static func outlineAngle(_ index: Int) -> Double {
        -75.0 * Double.pi / 180 + 2 * Double.pi * Double(index) / Double(samples)
    }

    private static let orbRadii = (0..<samples).map { radius(of: orbOutline, at: outlineAngle($0)) }
    private static let penRadii = (0..<samples).map { radius(of: penOutline, at: outlineAngle($0)) }
    private static let arrowRadii = (0..<samples).map { radius(of: arrowOutline, at: outlineAngle($0)) }
    private static let penEllipseMajor = penOutline.map { hypot($0.x, $0.y) }.max() ?? 1
    private static let penEllipseMinor = max(0.2, breadth(penOutline, along: tip(of: .pen)).across / 2)

    /// How far the outline reaches from the origin along `angle`.
    private static func radius(of outline: [MascotPoint], at angle: Double) -> Double {
        let dx = cos(angle), dy = sin(angle)
        var best = 0.0
        let count = outline.count
        guard count > 1 else { return 0 }
        for index in 0..<count {
            let start = outline[index]
            let end = outline[(index + 1) % count]
            let ex = end.x - start.x, ey = end.y - start.y
            let det = ex * dy - ey * dx
            if abs(det) < 1e-14 { continue }
            let distance = (ex * start.y - ey * start.x) / det
            let along = (dx * start.y - dy * start.x) / det
            if distance > 1e-9, along >= -1e-8, along <= 1 + 1e-8 {
                best = max(best, distance)
            }
        }
        return best
    }
}

/// A value that eases toward its target with no overshoot: a critically damped spring,
/// so it speeds up, then slows down, and its peak speed grows with the distance.
nonisolated struct SmoothValue: Equatable, Sendable {
    var value: Double
    var velocity = 0.0

    init(_ value: Double) { self.value = value }

    mutating func advance(toward target: Double, smoothTime: Double, dt: Double) {
        guard dt > 0 else { return }
        let omega = 2 / max(smoothTime, 0.0001)
        let x = omega * dt
        let damping = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        let change = value - target
        let carried = (velocity + omega * change) * dt
        velocity = (velocity - omega * carried) * damping
        let next = target + (change + carried) * damping
        // Never past the target.
        if (target - value > 0) == (next > target) {
            value = target
            velocity = 0
        } else {
            value = next
        }
    }
}

/// A point that follows its target through two such springs in a row, so it also eases
/// in: the acceleration starts at zero as well as ending at zero.
nonisolated struct SmoothPoint: Equatable, Sendable {
    private var firstX: SmoothValue
    private var firstY: SmoothValue
    private var secondX: SmoothValue
    private var secondY: SmoothValue

    init(_ point: MascotPoint) {
        firstX = SmoothValue(point.x)
        firstY = SmoothValue(point.y)
        secondX = SmoothValue(point.x)
        secondY = SmoothValue(point.y)
    }

    var position: MascotPoint { MascotPoint(x: secondX.value, y: secondY.value) }

    /// Points per second.
    var speed: Double { (secondX.velocity * secondX.velocity + secondY.velocity * secondY.velocity).squareRoot() }

    mutating func advance(toward target: MascotPoint, smoothTime: Double, dt: Double) {
        firstX.advance(toward: target.x, smoothTime: smoothTime, dt: dt)
        firstY.advance(toward: target.y, smoothTime: smoothTime, dt: dt)
        secondX.advance(toward: firstX.value, smoothTime: smoothTime, dt: dt)
        secondY.advance(toward: firstY.value, smoothTime: smoothTime, dt: dt)
    }

    /// Moves everything by the same amount, for a drag that has ended.
    mutating func shift(byX dx: Double, y dy: Double) {
        firstX.value += dx
        secondX.value += dx
        firstY.value += dy
        secondY.value += dy
    }

    mutating func stop() {
        firstX.velocity = 0
        firstY.velocity = 0
        secondX.velocity = 0
        secondY.velocity = 0
    }
}

nonisolated enum MascotKinematics {
    /// How long each spring takes to close the gap, for a trip of `distance` points. The
    /// peak speed is the distance over this, so a long trip is faster and not much longer.
    /// Slow on purpose: a trip across the page takes more than a second.
    static func travelSmoothTime(distance: Double, returning: Bool = false) -> Double {
        let distance = distance.isFinite ? max(0, distance) : 0
        let base = min(0.44, 0.26 + distance / 2200)
        return returning ? base * 1.35 : base
    }

    /// While the pen is on the line it is drawing, it keeps close to it.
    static let followSmoothTime = 0.09

    /// Waiting near the content between two points is calmer than a trip.
    static func dwellSmoothTime(distance: Double) -> Double { travelSmoothTime(distance: distance) * 1.3 }

    /// A wait this close to where the body already is does not move it at all.
    static let dwellDeadZone = 24.0

    /// A target that starts this long from now already counts, so the body is on its way.
    static let arrivalLead = 0.15

    /// Smooth start and end, 0...1 to 0...1.
    static func ease(_ progress: Double) -> Double {
        let t = min(1, max(0, progress.isFinite ? progress : 0))
        return t * t * (3 - 2 * t)
    }

    /// 0 open ... 1 shut. A blink every few seconds that takes under a fifth of a second.
    static func blink(at time: Double) -> Double {
        let period = 4.6, closing = 0.18
        let phase = time.truncatingRemainder(dividingBy: period)
        guard phase >= 0, phase < closing else { return 0 }
        return sin(phase / closing * Double.pi)
    }

    /// Points up from rest, `age` seconds after a right answer: a hop, and a smaller one.
    static func hop(age: Double) -> Double {
        let length = 0.9
        guard age >= 0, age < length else { return 0 }
        let t = age / length
        return abs(sin(t * 2 * Double.pi)) * 7 * (1 - t)
    }

    /// Points sideways from rest, `age` seconds after a wrong answer: a gentle shake that dies away.
    static func shake(age: Double) -> Double {
        guard age >= 0, age < 1.2 else { return 0 }
        return sin(age * 24) * 3 * exp(-age * 3.5)
    }

    /// 0...1: the bulb popping up over the head for a hint.
    static func bulb(age: Double) -> Double {
        let t = min(1, max(0, age / 0.3))
        return 1 - (1 - t) * (1 - t) * (1 - t)
    }

    /// Smaller when it has nothing to do.
    static let restScale = 0.8

    /// Each of the two springs in a shape change. One spring of 0.1 closed the
    /// gap in about a quarter of a second, which read as a snap. Cascaded, these
    /// ease in and out, and the outline is 95% of the way there in about a second.
    static let morphSmoothTime = 0.26

    /// Seconds until `to` is 95% of the body, using the same springs the view does.
    static func morphDuration(from start: MascotShape, to end: MascotShape) -> Double {
        guard start != end else { return 0 }
        var morph = SmoothMorph(.settled(on: start))
        let goal = MascotMorph.settled(on: end)
        let dt = 1.0 / 60
        for frame in 1...(60 * 4) {
            morph.advance(toward: goal, dt: dt)
            if morph.value.weight(of: end) >= 0.95 { return Double(frame) * dt }
        }
        return .infinity
    }
}

/// Shape weights that ease in and out: two critically damped springs in a row,
/// the same idea as `SmoothPoint`, so a morph starts at rest and arrives at rest.
nonisolated struct SmoothMorph: Equatable, Sendable {
    private var leadOrb: SmoothValue
    private var leadPen: SmoothValue
    private var leadArrow: SmoothValue
    private var orb: SmoothValue
    private var pen: SmoothValue
    private var arrow: SmoothValue

    init(_ morph: MascotMorph) {
        let morph = morph.normalized
        leadOrb = SmoothValue(morph.orb)
        leadPen = SmoothValue(morph.pen)
        leadArrow = SmoothValue(morph.arrow)
        orb = SmoothValue(morph.orb)
        pen = SmoothValue(morph.pen)
        arrow = SmoothValue(morph.arrow)
    }

    var value: MascotMorph {
        MascotMorph(orb: orb.value, pen: pen.value, arrow: arrow.value).normalized
    }

    mutating func advance(toward target: MascotMorph, dt: Double) {
        let target = target.normalized
        let smooth = MascotKinematics.morphSmoothTime
        leadOrb.advance(toward: target.orb, smoothTime: smooth, dt: dt)
        leadPen.advance(toward: target.pen, smoothTime: smooth, dt: dt)
        leadArrow.advance(toward: target.arrow, smoothTime: smooth, dt: dt)
        orb.advance(toward: leadOrb.value, smoothTime: smooth, dt: dt)
        pen.advance(toward: leadPen.value, smoothTime: smooth, dt: dt)
        arrow.advance(toward: leadArrow.value, smoothTime: smooth, dt: dt)
    }
}

nonisolated struct ConfettiParticle: Equatable, Sendable {
    /// Points from where the burst started.
    var x: Double
    var y: Double
    var rotation: Double
    /// 1 fresh, 0 gone.
    var alpha: Double
    /// Which of the palette colours.
    var tone: Int
}

nonisolated enum MascotConfetti {
    static let count = 20
    static let lifetime = 1.3

    private static func unit(_ seed: Double) -> Double {
        let value = sin(seed * 12.9898) * 43758.5453
        return value - value.rounded(.down)
    }

    /// The pieces `age` seconds into a burst: thrown up and out, then falling, fading.
    static func particles(age: Double) -> [ConfettiParticle] {
        guard age >= 0, age < lifetime else { return [] }
        return (0..<count).map { index in
            let seed = Double(index) + 1
            let angle = -Double.pi / 2 + (unit(seed * 1.7) - 0.5) * 2.6
            let speed = 50 + 40 * unit(seed * 3.1)
            return ConfettiParticle(
                x: cos(angle) * speed * age,
                y: sin(angle) * speed * age + 0.5 * 140 * age * age,
                rotation: age * (4 + 8 * unit(seed * 5.3)),
                alpha: 1 - age / lifetime,
                tone: index % 4
            )
        }
    }
}

/// Where the mascot goes to and what it does there, in the window's coordinates.
nonisolated struct MascotTarget: Equatable, Sendable {
    var shape: MascotShape
    /// Where the centre sits when the body stays an orb.
    var center: MascotPoint
    /// The line the nib follows while it is being drawn: one point to stay on, or the
    /// points of a stroke.
    var path: [MascotPoint]
    /// When the stroke starts, in `Date.timeIntervalSinceReferenceDate` seconds.
    var startedAt: Double
    var duration: Double
    /// True for a formula being written on, which ends by itself.
    var writing = false

    /// The nib on its line at `now`, easing along it with the stroke.
    func tip(at now: Double) -> MascotPoint {
        guard path.count > 1, duration > 0 else { return path.first ?? center }
        let progress = MascotKinematics.ease((now - startedAt) / duration)
        let position = progress * Double(path.count - 1)
        let index = min(Int(position), path.count - 2)
        let along = position - Double(index)
        let from = path[index], to = path[index + 1]
        return MascotPoint(x: from.x + (to.x - from.x) * along, y: from.y + (to.y - from.y) * along)
    }

    /// Where the body waits, an orb again, after this point has been made: above and beside the
    /// end of what it pointed at, so it stays near the content without covering the ink.
    func dwellPoint(bodySize: Double) -> MascotPoint {
        let anchor = path.last ?? center
        return MascotPoint(x: anchor.x + bodySize * 0.6, y: anchor.y - bodySize * 0.9)
    }

    /// True while the nib is still travelling along its line.
    func isDrawing(at now: Double) -> Bool {
        path.count > 1 && now < startedAt + duration + 0.1
    }

    func moved(byX dx: Double, y dy: Double) -> MascotTarget {
        var copy = self
        copy.center = MascotPoint(x: center.x + dx, y: center.y + dy)
        copy.path = path.map { MascotPoint(x: $0.x + dx, y: $0.y + dy) }
        return copy
    }
}

/// Follows a goal with the spring above and remembers where it has been, for the trail.
final class MascotChaser {
    struct Sample {
        var time: Double
        var point: MascotPoint
    }

    /// How long a trail piece stays, in seconds.
    static let trailLength = 0.5

    private var follower: SmoothPoint?
    private var lastTime: Double?
    private(set) var trail: [Sample] = []

    var position: MascotPoint? { follower?.position }
    var speed: Double { follower?.speed ?? 0 }

    /// Moves toward `goal` and returns where it is now. `snap` jumps there at once.
    func advance(to goal: MascotPoint, smoothTime: Double, now: Double, snap: Bool) -> MascotPoint {
        guard var current = follower, !snap else {
            follower = SmoothPoint(goal)
            lastTime = now
            trail.removeAll()
            return goal
        }
        let dt = min(max(now - (lastTime ?? now), 0), 1.0 / 20.0)
        lastTime = now
        guard dt > 0 else { return current.position }
        current.advance(toward: goal, smoothTime: smoothTime, dt: dt)
        follower = current
        let position = current.position
        if current.speed > 25 {
            trail.append(Sample(time: now, point: position))
        }
        trail.removeAll { now - $0.time > Self.trailLength }
        return position
    }

    func shift(byX dx: Double, y dy: Double) {
        follower?.shift(byX: dx, y: dy)
        trail = trail.map { Sample(time: $0.time, point: MascotPoint(x: $0.point.x + dx, y: $0.point.y + dy)) }
    }

    /// Puts the body on `point` and forgets its speed, so a scripted stroke can
    /// hand the springs a resting start when the stroke ends.
    func relocate(to point: MascotPoint) {
        if let here = position {
            follower?.shift(byX: point.x - here.x, y: point.y - here.y)
            follower?.stop()
        } else {
            follower = SmoothPoint(point)
        }
        trail.removeAll()
    }
}

/// The pass the mascot demo plays on an exercise page, and the stills `-mascotDemoDir` writes.
/// The body rests in the corner, glides to a solution line, becomes a pen, underlines the
/// whole formula, circles one symbol (blue, and no underline), becomes an orb and goes home.
nonisolated enum MascotPreview {
    static let stageWidth = 680.0
    static let stageHeight = 420.0

    enum Kind: Equatable, Sendable {
        case rest
        case glide
        case becomePen
        /// The pen settles from where it morphed onto the start of the line.
        case approach
        case underline
        case circle
        /// The closed ring and the blue symbol, held before the body leaves.
        case circleHold
        case becomeOrb
        case returnHome
    }

    struct Beat: Equatable, Sendable {
        var kind: Kind
        var seconds: Double
    }

    /// Long enough that a glide settles before the morph, and a morph settles before the stroke.
    static let beats: [Beat] = [
        Beat(kind: .rest, seconds: 0.7),
        Beat(kind: .glide, seconds: 3.4),
        Beat(kind: .becomePen, seconds: 1.2),
        Beat(kind: .approach, seconds: 1.3),
        Beat(kind: .underline, seconds: 1.6),
        Beat(kind: .circle, seconds: 1.25),
        Beat(kind: .circleHold, seconds: 1),
        Beat(kind: .becomeOrb, seconds: 1.2),
        Beat(kind: .returnHome, seconds: 2.75),
    ]

    static var duration: Double { beats.reduce(0) { $0 + $1.seconds } }

    struct Glyph: Equatable, Sendable {
        var text: String
        var rect: MarkRect
        /// The one symbol that turns blue and is circled.
        var circled: Bool
    }

    /// A solution line. The `a` is the symbol; the underline spans every glyph.
    static let glyphs: [Glyph] = [
        Glyph(text: "v", rect: MarkRect(x: 248, y: 170, width: 18, height: 28), circled: false),
        Glyph(text: "=", rect: MarkRect(x: 274, y: 170, width: 20, height: 28), circled: false),
        Glyph(text: "v\u{2080}", rect: MarkRect(x: 304, y: 170, width: 32, height: 28), circled: false),
        Glyph(text: "+", rect: MarkRect(x: 346, y: 170, width: 18, height: 28), circled: false),
        Glyph(text: "a", rect: MarkRect(x: 374, y: 168, width: 20, height: 32), circled: true),
        Glyph(text: "t", rect: MarkRect(x: 404, y: 170, width: 16, height: 28), circled: false),
    ]

    static var formulaRect: MarkRect {
        let minX = glyphs.map(\.rect.x).min() ?? 0
        let minY = glyphs.map(\.rect.y).min() ?? 0
        let maxX = glyphs.map { $0.rect.x + $0.rect.width }.max() ?? minX
        let maxY = glyphs.map { $0.rect.y + $0.rect.height }.max() ?? minY
        return MarkRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    static var symbolRect: MarkRect {
        glyphs.first { $0.circled }?.rect ?? formulaRect
    }

    static var underlinePath: [MascotPoint] {
        let placed = formulaRect
        let y = placed.y + max(placed.height, 10) + 3
        return [
            MascotPoint(x: placed.x - 3, y: y),
            MascotPoint(x: placed.x + max(placed.width, 10) + 4, y: y),
        ]
    }

    /// Above the formula, on the way from the corner to `morphAnchor`.
    static var glideCorner: MascotPoint {
        MascotPoint(x: home.x, y: morphAnchor.y)
    }

    /// Gap kept between the glyph and the outside of the circle stroke.
    static let symbolPadding = 6.0

    /// An ellipse around the symbol: the glyph's bounds plus `symbolPadding`, with the
    /// stroke inside that padding so it does not run into the next glyph. The pen follows it.
    static var circlePath: [MascotPoint] {
        let rect = symbolRect
        let radiusX = rect.width / 2 + symbolPadding - circleStrokeWidth / 2
        let radiusY = rect.height / 2 + symbolPadding - circleStrokeWidth / 2
        let centerX = rect.x + rect.width / 2
        let centerY = rect.y + rect.height / 2
        let count = 64
        let start = -0.65 * Double.pi
        return (0...count).map { index in
            let angle = start + 2 * Double.pi * Double(index) / Double(count)
            return MascotPoint(x: centerX + radiusX * cos(angle), y: centerY + radiusY * sin(angle))
        }
    }

    /// Points. Thick enough to read as a circle, not a hairline on the glyph.
    static let circleStrokeWidth = 4.5

    /// Where the pen's centre sits when its nib is on the start of the underline.
    static var lineAnchor: MascotPoint {
        center(placing: .pen, on: underlinePath[0])
    }

    /// Where the body glides and morphs: above the formula, clear of every glyph.
    static var morphAnchor: MascotPoint {
        let top = glyphs.map(\.rect.y).min() ?? 0
        return MascotPoint(
            x: underlinePath[0].x + VoiceMascot.size * 0.3,
            y: top - VoiceMascot.size / 2 - 8
        )
    }

    /// The corner the exercise overlay uses: bottom trailing, inset by the body.
    static var home: MascotPoint {
        let inset = 20 + VoiceMascot.size / 2
        return MascotPoint(x: stageWidth - inset, y: stageHeight - inset)
    }

    struct FrameSample: Equatable, Sendable {
        var time: Double
        var beat: Kind
        var shape: MascotShape
        var morph: MascotMorph
        var center: MascotPoint
        var highlight: HighlightStyle?
        /// 0...1 along the stroke being drawn. Zero when nothing is being drawn.
        var stroke: Double
        var trail: [MascotPoint]
        /// Where the pen's nib is, or nil when the body is not a pen.
        var nib: MascotPoint? {
            guard shape == .pen else { return nil }
            let offset = MascotShapes.tip(of: .pen)
            return MascotPoint(x: center.x + offset.x * VoiceMascot.reach, y: center.y + offset.y * VoiceMascot.reach)
        }

        /// How opaque the body is. Where the pen would cover a glyph it fades, so the formula
        /// stays readable under it; the nib stays on the stroke either way.
        var bodyOpacity: Double {
            guard beat == .underline || beat == .circle || beat == .circleHold else { return 1 }
            let covered = MascotPreview.glyphCoverage(of: self)
            return 1 - (1 - MascotPreview.coveredOpacity) * min(1, covered / MascotPreview.fadeCoverage)
        }

        /// Blue only after the ring has closed, so the stroke is what you see first.
        var symbolBlue: Bool { highlight == .circleSymbol && stroke >= 0.999 }
    }

    /// Opacity of the pen body over the formula, at its most covering.
    static let coveredOpacity = 0.3

    /// The share of the formula's glyph area under the body at which it is fully faded.
    static let fadeCoverage = 0.03

    /// The pen's outline in stage points, as the view draws it.
    static func bodyOutline(of sample: FrameSample) -> [MascotPoint] {
        MascotShapes.covering(sample.morph).map {
            MascotPoint(x: sample.center.x + $0.x * VoiceMascot.reach, y: sample.center.y + $0.y * VoiceMascot.reach)
        }
    }

    /// The share, 0...1, of a grid of points over the glyphs that the body covers.
    static func glyphCoverage(of sample: FrameSample) -> Double {
        let outline = bodyOutline(of: sample)
        guard outline.count > 2 else { return 0 }
        let steps = 6
        var covered = 0, total = 0
        for glyph in glyphs {
            let rect = glyph.rect
            for column in 0..<steps {
                for row in 0..<steps {
                    let point = MascotPoint(
                        x: rect.x + rect.width * (Double(column) + 0.5) / Double(steps),
                        y: rect.y + rect.height * (Double(row) + 0.5) / Double(steps)
                    )
                    total += 1
                    if contains(outline, point) { covered += 1 }
                }
            }
        }
        return total > 0 ? Double(covered) / Double(total) : 0
    }

    private static func contains(_ polygon: [MascotPoint], _ point: MascotPoint) -> Bool {
        var inside = false
        var previous = polygon[polygon.count - 1]
        for current in polygon {
            if (current.y > point.y) != (previous.y > point.y),
               point.x < (previous.x - current.x) * (point.y - current.y) / (previous.y - current.y) + current.x {
                inside.toggle()
            }
            previous = current
        }
        return inside
    }

    /// One still per beat, at a moment that shows that beat. Names are the PNG stems.
    static var stills: [(name: String, time: Double)] {
        [
            ("00-corner", time(of: .rest, fraction: 0.5)),
            ("01-glide", time(of: .glide, fraction: 0.68)),
            ("02-morph-pen", time(of: .becomePen, fraction: 0.45)),
            ("03-underline", time(of: .underline, fraction: 0.55)),
            ("04-circle", time(of: .circle, fraction: 0.55)),
            ("05-circled", time(of: .circleHold, fraction: 0.45)),
            ("06-morph-orb", time(of: .becomeOrb, fraction: 0.45)),
            ("07-return", time(of: .returnHome, fraction: 0.45)),
        ]
    }

    static func start(of kind: Kind) -> Double {
        var cursor = 0.0
        for beat in beats {
            if beat.kind == kind { return cursor }
            cursor += beat.seconds
        }
        return cursor
    }

    static func time(of kind: Kind, fraction: Double) -> Double {
        let seconds = beats.first { $0.kind == kind }?.seconds ?? 0
        return start(of: kind) + seconds * fraction
    }

    static func sample(at time: Double) -> FrameSample {
        let chaser = MascotChaser()
        var morph = SmoothMorph(.settled(on: .orb))
        let dt = 1.0 / 60
        var now = 0.0
        _ = chaser.advance(to: home, smoothTime: 0.3, now: 0, snap: true)
        var latest = placed(at: 0, morph: morph.value, center: home, trail: [])
        let end = min(max(time, 0), max(duration - 1e-4, 0))
        while now < end - 1e-9 {
            let step = min(dt, end - now)
            now += step
            let placedBeat = beat(at: now)
            let goal = goal(placedBeat)
            morph.advance(toward: MascotMorph.settled(on: goal.shape), dt: step)
            let center = move(chaser, to: goal, now: now)
            latest = placed(at: now, morph: morph.value, center: center, trail: chaser.trail.map(\.point))
        }
        return latest
    }

    static func caption(for kind: Kind) -> String {
        switch kind {
        case .rest: return "Resting in the corner"
        case .glide: return "Gliding to the solution"
        case .becomePen: return "Morphing into a pen"
        case .approach: return "Settling the nib on the line"
        case .underline: return "Underlining the formula"
        case .circle: return "Circling a symbol"
        case .circleHold: return "The symbol, circled"
        case .becomeOrb: return "Morphing back into an orb"
        case .returnHome: return "Returning to the corner"
        }
    }

    // MARK: - Simulation

    private struct Moment {
        var kind: Kind
        var local: Double
        var length: Double
    }

    private struct Goal {
        var point: MascotPoint
        var shape: MascotShape
        var drawing: Bool
    }

    private static func beat(at time: Double) -> Moment {
        var cursor = 0.0
        for (index, beat) in beats.enumerated() {
            let ends = cursor + beat.seconds
            if time < ends || index == beats.count - 1 {
                return Moment(kind: beat.kind, local: max(0, time - cursor), length: beat.seconds)
            }
            cursor = ends
        }
        let last = beats[beats.count - 1]
        return Moment(kind: last.kind, local: last.seconds, length: last.seconds)
    }

    private static func goal(_ moment: Moment) -> Goal {
        switch moment.kind {
        case .rest:
            return Goal(point: home, shape: .orb, drawing: false)
        case .glide:
            // Rise beside the formula, then come in along the ceiling. A straight
            // line from the corner crosses the glyphs.
            let point = progress(moment) < 0.46 ? glideCorner : morphAnchor
            return Goal(point: point, shape: .orb, drawing: false)
        case .becomePen:
            return Goal(point: morphAnchor, shape: .pen, drawing: false)
        case .approach:
            return Goal(point: lineAnchor, shape: .pen, drawing: false)
        case .underline:
            let tip = point(on: underlinePath, fraction: MascotKinematics.ease(progress(moment)))
            return Goal(point: center(placing: .pen, on: tip), shape: .pen, drawing: true)
        case .circle:
            let tip = point(on: circlePath, fraction: MascotKinematics.ease(progress(moment)))
            return Goal(point: center(placing: .pen, on: tip), shape: .pen, drawing: true)
        case .circleHold:
            let tip = circlePath.last ?? lineAnchor
            return Goal(point: center(placing: .pen, on: tip), shape: .pen, drawing: false)
        case .becomeOrb:
            let tip = circlePath.last ?? lineAnchor
            return Goal(point: center(placing: .pen, on: tip), shape: .orb, drawing: false)
        case .returnHome:
            return Goal(point: home, shape: .orb, drawing: false)
        }
    }

    private static func move(_ chaser: MascotChaser, to goal: Goal, now: Double) -> MascotPoint {
        if goal.drawing {
            // The stroke's own ease is the motion, so the nib stays on the ink.
            // The chaser rests there and the trip home leaves from that spot.
            chaser.relocate(to: goal.point)
            return goal.point
        }
        let here = chaser.position ?? home
        let distance = hypot(goal.point.x - here.x, goal.point.y - here.y)
        let returning = goal.point == home && distance > 1
        let smooth = MascotKinematics.travelSmoothTime(distance: distance, returning: returning)
        return chaser.advance(to: goal.point, smoothTime: smooth, now: now, snap: false)
    }

    private static func placed(at time: Double, morph: MascotMorph, center: MascotPoint, trail: [MascotPoint]) -> FrameSample {
        let moment = beat(at: time)
        let highlight: HighlightStyle?
        switch moment.kind {
        case .underline: highlight = .underlineFormula
        case .circle, .circleHold: highlight = .circleSymbol
        default: highlight = nil
        }
        let stroke: Double
        switch moment.kind {
        case .underline, .circle: stroke = MascotKinematics.ease(progress(moment))
        case .circleHold: stroke = 1
        default: stroke = 0
        }
        return FrameSample(
            time: time,
            beat: moment.kind,
            shape: goal(moment).shape,
            morph: morph,
            center: center,
            highlight: highlight,
            stroke: stroke,
            trail: trail
        )
    }

    private static func progress(_ moment: Moment) -> Double {
        guard moment.length > 0 else { return 1 }
        return min(1, max(0, moment.local / moment.length))
    }

    private static func center(placing shape: MascotShape, on tip: MascotPoint) -> MascotPoint {
        MascotShapes.center(placing: shape, on: tip, reach: VoiceMascot.reach)
    }

    /// The point the nib is on while the pen draws `kind`: the stroke at `fraction`.
    static func strokePoint(of kind: Kind, fraction: Double) -> MascotPoint? {
        switch kind {
        case .underline: return point(on: underlinePath, fraction: MascotKinematics.ease(fraction))
        case .circle: return point(on: circlePath, fraction: MascotKinematics.ease(fraction))
        case .circleHold: return circlePath.last
        default: return nil
        }
    }

    private static func point(on path: [MascotPoint], fraction: Double) -> MascotPoint {
        guard let first = path.first else { return .init(x: 0, y: 0) }
        guard path.count > 1 else { return first }
        let fraction = min(1, max(0, fraction))
        let position = fraction * Double(path.count - 1)
        let index = min(Int(position), path.count - 2)
        let along = position - Double(index)
        let from = path[index], to = path[index + 1]
        return MascotPoint(x: from.x + (to.x - from.x) * along, y: from.y + (to.y - from.y) * along)
    }
}
