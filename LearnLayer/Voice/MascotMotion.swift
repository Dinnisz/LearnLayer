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
}

/// The outlines the body morphs between. Each has the same number of points, picked
/// at equal steps along its edge, so a blend of two is a smooth in-between shape.
/// Unit coordinates: radius 1 around the centre, y growing downward.
nonisolated enum MascotShapes {
    static let samples = 64
    /// The pen leans this far (clockwise), its nib to the lower left.
    static let penTilt = Double.pi / 6

    static func tip(of shape: MascotShape) -> MascotPoint {
        switch shape {
        case .orb: return MascotPoint(x: 0, y: 0)
        case .pen: return rotated(MascotPoint(x: 0, y: 0.95), by: penTilt)
        case .arrow: return MascotPoint(x: 0, y: 0.95)
        }
    }

    static let orbOutline: [MascotPoint] = {
        let start = -75.0 * Double.pi / 180
        return (0..<MascotShapes.samples).map { index in
            let angle = start + 2 * Double.pi * Double(index) / Double(MascotShapes.samples)
            return MascotPoint(x: cos(angle), y: sin(angle))
        }
    }()

    static let penOutline: [MascotPoint] = {
        let body = [
            MascotPoint(x: 0, y: -0.95), MascotPoint(x: 0.22, y: -0.95), MascotPoint(x: 0.22, y: 0.35),
            MascotPoint(x: 0, y: 0.95), MascotPoint(x: -0.22, y: 0.35), MascotPoint(x: -0.22, y: -0.95),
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

    /// The blend of the three outlines by their weights.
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
}
