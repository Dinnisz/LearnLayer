import Foundation
import Testing
@testable import LearnLayer

/// Semantic checks of the batch 3 physics figures: the numbers, geometry and words they draw.
@Suite @MainActor struct PremadeFigureBatch3PhysicsTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }

    private func scene(_ type: String, _ json: String) throws -> Illustration {
        try #require(AnimatedFigureCheck.scene(figure(type, json)))
    }

    /// Arrows at `time` (default: the end): colour, tail, tip.
    private func arrows(_ built: Illustration, at time: Double? = nil) -> [(color: String, from: Point2D, to: Point2D)] {
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: time ?? 0.95 * (built.duration ?? 0))
        return built.elements.compactMap { element in
            guard element.kind == .arrow, let x = compiled.value(element.x, values), let y = compiled.value(element.y, values),
                  let x2 = compiled.value(element.x2, values), let y2 = compiled.value(element.y2, values) else { return nil }
            return (element.color ?? "white", Point2D(x: x, y: y), Point2D(x: x2, y: y2))
        }
    }

    // MARK: Free-body diagram

    @Test func blockForcesFollowNewton() throws {
        let flat = try #require(PremadeFigure.blockForces(mass: 5, pull: 20, angleDegrees: 0, mu: 0.2))
        #expect(abs(flat.weight - 49) < 1e-12 && abs(flat.normal - 49) < 1e-12)
        #expect(flat.sliding && abs(flat.friction - 9.8) < 1e-12 && abs(flat.acceleration - (20 - 9.8) / 5) < 1e-12)
        // Pulled upwards at 30°: the floor pushes less, so friction is smaller, but F cos α is smaller too:
        // a = (17.32 − 0.2·39)/5 = 1.904 m/s², a little less than the flat pull's 2.04.
        let tilted = try #require(PremadeFigure.blockForces(mass: 5, pull: 20, angleDegrees: 30, mu: 0.2))
        #expect(abs(tilted.pullY - 10) < 1e-12 && abs(tilted.normal - 39) < 1e-12)
        #expect(abs(tilted.pullX - 20 * cos(Double.pi / 6)) < 1e-12)
        #expect(tilted.friction < flat.friction && abs(tilted.acceleration - 1.9043) < 1e-3 && tilted.acceleration < flat.acceleration)
        #expect(abs(tilted.acceleration * 5 - (tilted.pullX - tilted.friction)) < 1e-12, "ΣFx = ma")
        // Too weak a pull: friction matches it exactly and nothing moves.
        let held = try #require(PremadeFigure.blockForces(mass: 5, pull: 5, angleDegrees: 0, mu: 0.2))
        #expect(!held.sliding && held.acceleration == 0 && abs(held.friction - 5) < 1e-12)
        let none = try #require(PremadeFigure.blockForces(mass: 5, pull: 0, angleDegrees: 0, mu: 0.2))
        #expect(!none.sliding && none.friction == 0)
        // A pull that would lift the block is not this diagram.
        #expect(PremadeFigure.blockForces(mass: 5, pull: 100, angleDegrees: 60, mu: 0.2) == nil)
        #expect(PremadeFigure.blockForces(mass: -1, pull: 1, angleDegrees: 0, mu: 0.2) == nil)
    }

    @Test func freeBodyArrowsAreDrawnToScaleAndInTheRightDirections() throws {
        let built = try scene("freeBody", #"{"m": 5, "F": 20, "angle": 30, "mu": 0.2}"#)
        let all = arrows(built)
        let weight = try #require(all.first { $0.color == "white" && $0.to.y < $0.from.y })
        let normal = try #require(all.first { $0.color == "accent" && $0.to.y > $0.from.y })
        let pull = try #require(all.first { $0.color == "white" && $0.to.x > $0.from.x })
        let friction = try #require(all.first { $0.color == "second" })
        func length(_ a: (color: String, from: Point2D, to: Point2D)) -> Double { hypot(a.to.x - a.from.x, a.to.y - a.from.y) }
        // Everything starts at the centre of the block; weight down, normal up, friction against the pull.
        for arrow in [weight, normal, pull, friction] { #expect(arrow.from == weight.from) }
        #expect(abs(weight.to.x - weight.from.x) < 1e-3 && abs(normal.to.x - normal.from.x) < 1e-3)
        #expect(friction.to.x < friction.from.x && abs(friction.to.y - friction.from.y) < 1e-3)
        // One scale: the lengths are in the proportion of the forces (P = 49, N = 39, F = 20, Fa = 7.8).
        #expect(abs(length(normal) / length(weight) - 39.0 / 49.0) < 1e-3)
        #expect(abs(length(pull) / length(weight) - 20.0 / 49.0) < 1e-3)
        #expect(abs(length(friction) / length(weight) - 7.8 / 49.0) < 1e-3)
        // F is drawn at 30° above the horizontal.
        #expect(abs(atan2(pull.to.y - pull.from.y, pull.to.x - pull.from.x) * 180 / Double.pi - 30) < 0.1)
        let labels = AnimatedFigureCheck.finalLabels(built)
        for text in ["P = 49 N", "N = 39 N", "F = 20 N", "Fₐ = 7,8 N"] { #expect(labels.contains(text), "\(text) missing in \(labels)") }
        #expect(labels.contains("N = mg − F·sin α = 49 − 10 = 39 N"), "\(labels)")
        #expect(labels.contains { $0.contains("a = 1,9 m/s²") }, "\(labels)")
        #expect(labels.contains { $0.hasPrefix("ΣF = m·a = 9,52") })
    }

    @Test func freeBodyStepsFollowTheTeachingOrder() throws {
        let sliding = try scene("freeBody", #"{"m": 5, "F": 20, "angle": 0, "mu": 0.2}"#)
        #expect(sliding.stepPlayback?.stepCount == 6)
        // Step 1 shows the weight alone; the normal force comes second; friction only after the pull.
        let first = AnimatedFigureCheck.labels(sliding, at: sliding.stepPlayback?.time(atStep: 1) ?? 0)
        #expect(first == ["P = 49 N"], "\(first)")
        let second = AnimatedFigureCheck.labels(sliding, at: sliding.stepPlayback?.time(atStep: 2) ?? 0)
        #expect(second.contains("N = 49 N") && !second.contains { $0.hasPrefix("F =") } && !second.contains { $0.hasPrefix("Fₐ") })
        // At rest the figure says so and draws no resultant; with no pull it has two steps fewer.
        let held = AnimatedFigureCheck.finalLabels(try scene("freeBody", #"{"m": 4, "F": 10, "angle": 0, "mu": 0.4}"#))
        #expect(held.contains("ΣF = 0") && held.contains { $0.contains("não desliza") }, "\(held)")
        let idle = try scene("freeBody", #"{"m": 3, "F": 0, "angle": 0, "mu": 0.3}"#)
        #expect(idle.stepPlayback?.stepCount == 4)
        #expect(AnimatedFigureCheck.finalLabels(idle).contains { $0.contains("repouso") })
    }

    @Test func freeBodySlidersChangeTheForces() throws {
        let base = figure("freeBody", #"{"m": 5, "F": 20, "angle": 0, "mu": 0.2}"#)
        #expect(base.needsParameterRecompile)
        let moved = try #require(base.mergingParameters(["F": 30, "angle": 20, "mu": 0.5, "m": 8]).compile(title: "t", language: AnimatedFigureCheck.language))
        // N = 8·9.8 − 30·sin 20° = 78.4 − 10.26 = 68.1 N.
        #expect(AnimatedFigureCheck.finalLabels(moved).contains("N = 68,1 N"), "\(AnimatedFigureCheck.finalLabels(moved))")
        #expect(moved.parameters?.map(\.name) == ["m", "F", "angle", "mu"])
        for json in [#"{"m": 5, "F": 100, "angle": 60}"#, #"{"m": 0}"#, #"{"mu": -0.1}"#, #"{"angle": 95}"#] {
            #expect(figure("freeBody", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: Circular motion

    @Test func circularMotionQuantitiesAreConsistent() throws {
        let motion = try #require(figure("circularMotion", #"{"r": 2, "v": 4}"#).circularMotion())
        #expect(motion.angularSpeed == 2 && abs(motion.period - Double.pi) < 1e-12)
        #expect(motion.centripetal == 8 && abs(motion.centripetal - motion.angularSpeed * motion.angularSpeed * motion.radius) < 1e-12)
        #expect(abs(motion.frequency * motion.period - 1) < 1e-12)
        // The same motion given by its period, or by ω.
        let byPeriod = try #require(figure("circularMotion", #"{"r": 2, "T": 3.141592653589793}"#).circularMotion())
        #expect(abs(byPeriod.speed - 4) < 1e-12)
        let byOmega = try #require(figure("circularMotion", #"{"r": 2, "omega": 2}"#).circularMotion())
        #expect(abs(byOmega.speed - 4) < 1e-12)
        #expect(figure("circularMotion", #"{"r": 2}"#).circularMotion() == nil)
        #expect(figure("circularMotion", #"{"r": -2, "v": 1}"#).circularMotion() == nil)
    }

    @Test func circularMotionKeepsRadiusAndDirectionsAtEveryMoment() throws {
        let built = try scene("circularMotion", #"{"r": 2, "v": 4, "m": 1.5}"#)
        let compiled = CompiledIllustration(built)
        let ring = try #require(built.elements.first { $0.kind == .circle })
        let centreX = try #require(compiled.value(ring.x, [:])), centreY = try #require(compiled.value(ring.y, [:]))
        let radius = try #require(compiled.value(ring.r, [:]))
        let velocity = try #require(built.elements.first { $0.kind == .arrow && $0.color == "second" })
        let acceleration = try #require(built.elements.first { $0.kind == .arrow && $0.color == "accent" })
        let duration = built.duration ?? 0
        var previousAngle: Double?
        var step: Double?
        for index in 0...120 {
            let time = Teach.start(2) + 0.6 + (duration - Teach.start(2) - 0.6) * Double(index) / 120
            let values = AnimatedFigureCheck.values(at: time)
            func point(_ element: Illustration.Element) throws -> (tail: Point2D, tip: Point2D) {
                (Point2D(x: try #require(compiled.value(element.x, values)), y: try #require(compiled.value(element.y, values))),
                 Point2D(x: try #require(compiled.value(element.x2, values)), y: try #require(compiled.value(element.y2, values))))
            }
            let v = try point(velocity), a = try point(acceleration)
            // The particle stays on the circle.
            let rx = v.tail.x - centreX, ry = v.tail.y - centreY
            #expect(abs(hypot(rx, ry) - radius) < 1e-3, "t = \(time)")
            // v is tangent (perpendicular to the radius), aₙ points at the centre (opposite the radius).
            let vx = v.tip.x - v.tail.x, vy = v.tip.y - v.tail.y
            #expect(abs(vx * rx + vy * ry) < 1e-3, "v ⟂ r at t = \(time)")
            let ax = a.tip.x - a.tail.x, ay = a.tip.y - a.tail.y
            #expect(abs(ax * ry - ay * rx) < 1e-3 && ax * rx + ay * ry < 0, "aₙ towards the centre at t = \(time)")
            // v is counter-clockwise: r × v > 0, and the particle turns by the same angle every instant.
            #expect(rx * vy - ry * vx > 0)
            let angle = atan2(ry, rx)
            if let previousAngle {
                var turned = angle - previousAngle
                if turned < -Double.pi { turned += 2 * Double.pi }
                if let step { #expect(abs(turned - step) < 1e-3, "uniform angular speed at t = \(time)") } else { step = turned }
            }
            previousAngle = angle
            // The labels v and aₙ travel with their arrows and never cover each other or the words.
            #expect(AnimatedFigureCheck.overlapProblems(built, at: time).isEmpty, "\(AnimatedFigureCheck.overlapProblems(built, at: time).prefix(2))")
            #expect(AnimatedFigureCheck.boundsProblems(built, at: time).isEmpty, "\(AnimatedFigureCheck.boundsProblems(built, at: time).prefix(2))")
        }
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("v = ωr  ·  ω = v/r = 2 rad/s  ·  T = 2πr/v = 3,14 s"), "\(labels)")
        #expect(labels.contains("aₙ = v²/r = 8 m/s², para o centro  ·  F = m·aₙ = 12 N"), "\(labels)")
    }

    @Test func circularMotionSlidersAndRefusals() throws {
        let byPeriod = figure("circularMotion", #"{"r": 0.8, "T": 2}"#)
        #expect(byPeriod.needsParameterRecompile)
        // The speed slider replaces the period that was given.
        let faster = try #require(byPeriod.mergingParameters(["r": 0.8, "v": 5]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(faster).contains { $0.contains("ω = v/r = 6,25 rad/s") }, "\(AnimatedFigureCheck.finalLabels(faster))")
        #expect(byPeriod.mergingParameters(["v": 5]).params["T"] == nil)
        // The picture grows with r: a bigger circle for a bigger radius.
        let small = try scene("circularMotion", #"{"r": 1, "v": 3}"#), big = try scene("circularMotion", #"{"r": 4, "v": 3}"#)
        func ringRadius(_ built: Illustration) -> Double {
            CompiledIllustration(built).value(built.elements.first { $0.kind == .circle }?.r, [:]) ?? 0
        }
        #expect(ringRadius(big) > ringRadius(small))
        for json in [#"{"r": 2}"#, #"{"v": 3}"#, #"{"r": 0, "v": 3}"#, #"{"r": 2, "v": -1}"#, #"{"r": 2, "v": 3, "m": -1}"#, #"{"r": 2, "T": 0}"#] {
            #expect(figure("circularMotion", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: Energy bars

    @Test func mechanicalEnergyIsConservedAlongTheFlight() {
        for (mass, height, launch) in [(2.0, 10.0, 0.0), (1.0, 5.0, 8.0), (3.5, 20.0, 12.0)] {
            let flight = PremadeFigure.timeToGround(height: height, upSpeed: launch, g: 9.8)
            // It lands: height zero at the end, and all the energy is kinetic.
            let landing = PremadeFigure.energyState(mass: mass, height: height, upSpeed: launch, g: 9.8, time: flight)
            #expect(abs(landing.height) < 1e-9 && abs(landing.potential) < 1e-6)
            #expect(abs(landing.kinetic - landing.total) < 1e-6, "Ec = Em at the ground")
            for fraction in stride(from: 0.0, through: 1.0, by: 0.1) {
                let state = PremadeFigure.energyState(mass: mass, height: height, upSpeed: launch, g: 9.8, time: flight * fraction)
                #expect(abs(state.kinetic + state.potential - state.total) < 1e-9, "Ec + Ep = Em")
                #expect(state.height > -1e-9)
            }
        }
        // Dropped: v = √(2gh) at the ground, Em = mgh = 196 J for 2 kg from 10 m.
        let dropped = PremadeFigure.energyState(mass: 2, height: 10, upSpeed: 0, g: 9.8, time: PremadeFigure.timeToGround(height: 10, upSpeed: 0, g: 9.8))
        #expect(abs(abs(dropped.speed) - (2 * 9.8 * 10).squareRoot()) < 1e-9 && abs(dropped.total - 196) < 1e-9)
        // Thrown up: at the top (t = v₀/g) it is momentarily at rest, all energy potential.
        let apex = PremadeFigure.energyState(mass: 1, height: 5, upSpeed: 8, g: 9.8, time: 8 / 9.8)
        #expect(abs(apex.speed) < 1e-9 && abs(apex.kinetic) < 1e-9 && abs(apex.potential - apex.total) < 1e-9)
        #expect(abs(apex.height - (5 + 64 / (2 * 9.8))) < 1e-9)
    }

    @Test func energyBarsAddUpToTheTotalAtEveryMoment() throws {
        let built = try scene("energyBars", #"{"m": 1, "h": 5, "v0": 8}"#)
        let compiled = CompiledIllustration(built)
        let rects = built.elements.filter { $0.kind == .rect }
        #expect(rects.count == 3)
        let kinetic = try #require(rects.first { $0.color == "accent" }), potential = try #require(rects.first { $0.color == "second" })
        let total = try #require(rects.first { $0.color == "white" })
        let duration = built.duration ?? 0
        var sawKineticRise = false, last: Double?
        for index in 0...100 {
            let values = AnimatedFigureCheck.values(at: duration * Double(index) / 100)
            let hk = try #require(compiled.value(kinetic.h, values)), hp = try #require(compiled.value(potential.h, values))
            let ht = try #require(compiled.value(total.h, values))
            #expect(abs(hk + hp - ht) < 1e-3, "Ec + Ep = Em at index \(index)")
            #expect(hk > -1e-3 && hp > -1e-3)
            if let last, hk > last + 1e-6 { sawKineticRise = true }
            last = hk
        }
        #expect(sawKineticRise)
        // Em is the same height all the time; at the end Ec has all of it and Ep none.
        let finalValues = AnimatedFigureCheck.values(at: 0.95 * duration)
        let heightOfTotal = try #require(compiled.value(total.h, finalValues))
        #expect(abs(try #require(compiled.value(kinetic.h, finalValues)) - heightOfTotal) < 1e-3)
        #expect(abs(try #require(compiled.value(potential.h, finalValues))) < 1e-3)
        // At the start Ep and Ec follow mgh = 49 J and ½mv₀² = 32 J out of 81 J.
        let startValues = AnimatedFigureCheck.values(at: Teach.start(1) + 0.2)
        #expect(abs(try #require(compiled.value(potential.h, startValues)) / heightOfTotal - 49.0 / 81.0) < 1e-3)
        #expect(abs(try #require(compiled.value(kinetic.h, startValues)) / heightOfTotal - 32.0 / 81.0) < 1e-3)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("Em = mgh + ½mv₀² = 1·9,8·5 + ½·1·8² = 81 J"), "\(labels)")
        for name in ["Ec", "Ep", "Em", "h = 5 m"] { #expect(labels.contains(name), "\(name) missing in \(labels)") }
        #expect(labels.contains { $0.contains("no solo: Ec = Em = 81 J, Ep = 0") })
        let dropped = AnimatedFigureCheck.finalLabels(try scene("energyBars", #"{"m": 2, "h": 10}"#))
        #expect(dropped.contains("Em = mgh = 2·9,8·10 = 196 J"), "\(dropped)")
    }

    @Test func energyBarsSlidersAndRefusals() throws {
        let base = figure("energyBars", #"{"m": 2, "h": 10}"#)
        #expect(base.needsParameterRecompile)
        let moved = try #require(base.mergingParameters(["h": 20, "m": 1, "v0": 0]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(moved).contains("Em = mgh = 1·9,8·20 = 196 J"))
        let english = try #require(base.compile(title: "t", language: "English"))
        #expect(AnimatedFigureCheck.finalLabels(english).contains("KE") && AnimatedFigureCheck.finalLabels(english).contains("PE"))
        for json in [#"{"h": 0}"#, #"{"m": -1, "h": 5}"#, #"{"h": 5, "v0": -3}"#, #"{"h": 5, "g": 0}"#] {
            #expect(figure("energyBars", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}
