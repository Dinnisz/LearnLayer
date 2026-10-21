import Foundation
import Testing
@testable import LearnLayer

/// Semantic checks of the batch 3 physics figures: the numbers, geometry and words they draw.
@Suite @MainActor struct PremadeFigureBatch3PhysicsTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }

    private func scene(_ type: String, _ json: String) throws -> Illustration {
        try #require(AnimatedFigureCheck.scene(figure(type, json)))
    }

    /// The arrows drawn at `time` (default: the end): colour, tail, tip.
    private func arrows(_ built: Illustration, at time: Double? = nil) -> [(color: String, from: Point2D, to: Point2D)] {
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: time ?? 0.95 * (built.duration ?? 0))
        return built.elements.compactMap { element in
            if let visible = element.visible, (compiled.value(visible, values) ?? 0) <= 0 { return nil }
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

    // MARK: Collision

    @Test func collisionConservesMomentumAndFollowsRestitution() throws {
        // 2 kg at 3 m/s hits 1 kg at rest.
        let elastic = PremadeFigure.Collision(m1: 2, m2: 1, v1: 3, v2: 0, restitution: 1)
        #expect(abs(elastic.v1After - 1) < 1e-12 && abs(elastic.v2After - 4) < 1e-12)
        #expect(abs(elastic.momentumAfter - elastic.momentumBefore) < 1e-12 && abs(elastic.kineticAfter - elastic.kineticBefore) < 1e-12)
        let inelastic = PremadeFigure.Collision(m1: 2, m2: 1, v1: 3, v2: 0, restitution: 0)
        #expect(abs(inelastic.v1After - 2) < 1e-12 && abs(inelastic.v2After - 2) < 1e-12, "they move together")
        #expect(abs(inelastic.momentumAfter - 6) < 1e-12 && abs(inelastic.kineticAfter - 6) < 1e-12 && inelastic.kineticBefore == 9)
        // Kinetic energy lost is ½·μ·(1 − e²)·(v₁ − v₂)², with μ the reduced mass.
        for e in [0.0, 0.25, 0.5, 0.9, 1.0] {
            let hit = PremadeFigure.Collision(m1: 3, m2: 5, v1: 4, v2: -2, restitution: e)
            #expect(abs(hit.momentumAfter - hit.momentumBefore) < 1e-12, "e = \(e)")
            #expect(abs((hit.v2After - hit.v1After) + e * (hit.v2 - hit.v1)) < 1e-12, "Newton's law of restitution")
            let reduced = hit.m1 * hit.m2 / (hit.m1 + hit.m2)
            #expect(abs((hit.kineticBefore - hit.kineticAfter) - 0.5 * reduced * (1 - e * e) * 36) < 1e-9)
        }
        // Equal masses, elastic: the velocities are exchanged.
        let swap = PremadeFigure.Collision(m1: 1, m2: 1, v1: 3, v2: 1, restitution: 1)
        #expect(abs(swap.v1After - 1) < 1e-12 && abs(swap.v2After - 3) < 1e-12)
    }

    @Test func collisionBlocksTouchAtContactAndSeparateByTheRestitution() throws {
        let built = try scene("collision", #"{"m1": 1, "m2": 1, "v1": 3, "v2": 1, "e": 0.5}"#)
        let compiled = CompiledIllustration(built)
        let blocks = built.elements.filter { $0.kind == .rect }
        let first = try #require(blocks.first { $0.color == "accent" }), second = try #require(blocks.first { $0.color == "second" })
        func rightFaceOfFirst(_ t: Double) throws -> Double {
            try #require(compiled.value(first.x, AnimatedFigureCheck.values(at: t))) + (try #require(compiled.value(first.w, AnimatedFigureCheck.values(at: t))))
        }
        func leftFaceOfSecond(_ t: Double) throws -> Double { try #require(compiled.value(second.x, AnimatedFigureCheck.values(at: t))) }
        func gap(_ t: Double) throws -> Double { try leftFaceOfSecond(t) - rightFaceOfFirst(t) }
        let wait = 0.9, contact = 0.9 + 2.2
        // Closing at v₁ − v₂ = 2: the gap shrinks until the contact time, where it is zero.
        #expect(try gap(0) > 0.5 && abs(try gap(contact)) < 1e-6)
        let closing = (try gap(wait + 0.5) - gap(wait + 1.5)) / 1.0
        #expect(closing > 0)
        // After contact the separation speed is e times the closing speed (restitution 0.5).
        let separating = (try gap(contact + 1.5) - gap(contact + 0.5)) / 1.0
        #expect(abs(separating / closing - 0.5) < 1e-6, "separating \(separating), closing \(closing)")
        // Momentum, read off the picture (speed scale k cancels): m₁·ẋ₁ + m₂·ẋ₂ is the same before and after.
        func speed(_ block: Illustration.Element, from t: Double) throws -> Double {
            (try #require(compiled.value(block.x, AnimatedFigureCheck.values(at: t + 0.5))) - (try #require(compiled.value(block.x, AnimatedFigureCheck.values(at: t))))) / 0.5
        }
        let pBefore = try speed(first, from: wait + 0.2) + speed(second, from: wait + 0.2)
        let pAfter = try speed(first, from: contact + 0.4) + speed(second, from: contact + 0.4)
        #expect(abs(pBefore - pAfter) < 1e-6, "equal masses: the sum of the velocities is conserved")
        // The ratio of the speeds is the ratio of the velocities: v₁ : v₂ = 3 : 1 before.
        #expect(abs(try speed(first, from: wait + 0.2) / speed(second, from: wait + 0.2) - 3) < 1e-6)
        // Nothing leaves the picture at any time.
        for index in 0...80 {
            let problems = AnimatedFigureCheck.boundsProblems(built, at: (built.duration ?? 0) * Double(index) / 80)
            #expect(problems.isEmpty, "\(problems.prefix(2))")
        }
    }

    @Test func collisionWritesBeforeAndAfter() throws {
        let built = try scene("collision", #"{"m1": 2, "m2": 1, "v1": 3, "v2": 0, "kind": "elastic"}"#)
        let before = AnimatedFigureCheck.labels(built, at: 1.5)
        #expect(before.contains("Antes: p = m₁v₁ + m₂v₂ = 2·3 + 1·0 = 6 kg·m/s"), "\(before)")
        #expect(before.contains("Ec = ½m₁v₁² + ½m₂v₂² = 9 J"))
        #expect(before.contains("v₁") && !before.contains("v₂"), "a block at rest has no velocity arrow: \(before)")
        let after = AnimatedFigureCheck.finalLabels(built)
        #expect(after.contains("Depois: p′ = 2·1 + 1·4 = 6 kg·m/s (conservada)"), "\(after)")
        #expect(after.contains("Ec′ = 9 J: conserva-se (elástica)"), "\(after)")
        #expect(after.contains("v₁′") && after.contains("v₂′"))
        let sticky = AnimatedFigureCheck.finalLabels(try scene("collision", #"{"m1": 2, "m2": 3, "v1": 4, "v2": -1, "kind": "inelastic"}"#))
        #expect(sticky.contains("Depois: p′ = 2·1 + 3·1 = 5 kg·m/s (conservada)") && sticky.contains("Ec′ = 2,5 J: perdem-se 15 J (inelástica)"), "\(sticky)")
        // Arrow lengths follow the speeds: v₂′ = 4 is 4/1 of v₁′ = 1.
        let arrows = arrows(built)
        let lengths = arrows.map { abs($0.to.x - $0.from.x) }.sorted()
        #expect(lengths.count == 2 && abs(lengths[1] / lengths[0] - 4) < 1e-6)
    }

    @Test func collisionSlidersAndRefusals() throws {
        let base = figure("collision", #"{"m1": 2, "m2": 1, "v1": 3, "v2": 0, "kind": "elastic"}"#)
        #expect(base.needsParameterRecompile)
        let moved = try #require(base.mergingParameters(["e": 0, "m1": 1, "m2": 1, "v1": 2]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(moved).contains("Ec′ = 1 J: perdem-se 1 J (inelástica)"), "\(AnimatedFigureCheck.finalLabels(moved))")
        #expect(moved.parameters?.map(\.name) == ["m1", "m2", "e", "v1"])
        for json in [#"{"m1": 2, "m2": 1, "v1": 0, "v2": 1}"#, #"{"m1": -1, "m2": 1, "v1": 3}"#, #"{"m1": 2, "m2": 1, "v1": 3, "e": 1.5}"#,
                     #"{"m1": 2, "m2": 1, "v1": 3, "kind": "sticky"}"#, #"{"m1": 2, "m2": 1}"#] {
            #expect(figure("collision", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: Spring oscillator

    @Test func oscillatorFollowsSimpleHarmonicMotion() throws {
        let motion = try #require(figure("springOscillator", #"{"m": 0.5, "k": 20, "A": 0.2}"#).oscillator())
        #expect(abs(motion.omega - 40.0.squareRoot()) < 1e-12)
        #expect(abs(motion.period - 2 * Double.pi / 40.0.squareRoot()) < 1e-12 && abs(motion.period - 2 * Double.pi * (0.5 / 20.0).squareRoot()) < 1e-12)
        #expect(abs(motion.frequency * motion.period - 1) < 1e-12)
        #expect(abs(motion.maxSpeed - 0.2 * 40.0.squareRoot()) < 1e-12 && abs(motion.maxAcceleration - 0.2 * 40) < 1e-12)
        // Released from rest at x = A: back at A after one period, at −A after half, passing 0 at a quarter.
        #expect(abs(motion.position(at: 0) - 0.2) < 1e-12 && abs(motion.position(at: motion.period) - 0.2) < 1e-12)
        #expect(abs(motion.position(at: motion.period / 2) + 0.2) < 1e-12 && abs(motion.position(at: motion.period / 4)) < 1e-12)
        #expect(abs(abs(motion.velocity(at: motion.period / 4)) - motion.maxSpeed) < 1e-12, "fastest through the centre")
        // Energy: ½kA² = ½mv²max, and ½mv² + ½kx² is constant.
        #expect(abs(motion.energy - 0.5 * 0.5 * motion.maxSpeed * motion.maxSpeed) < 1e-12)
        for fraction in stride(from: 0.0, through: 2.0, by: 0.13) {
            let t = motion.period * fraction
            let total = 0.5 * 0.5 * pow(motion.velocity(at: t), 2) + 0.5 * 20 * pow(motion.position(at: t), 2)
            #expect(abs(total - motion.energy) < 1e-12)
            // a = −ω²x
            let acceleration = -motion.maxAcceleration * cos(motion.omega * t)
            #expect(abs(acceleration + motion.omega * motion.omega * motion.position(at: t)) < 1e-9)
        }
        // A stiffer spring makes the period shorter; a heavier mass longer; the amplitude does not matter.
        let stiff = try #require(figure("springOscillator", #"{"m": 0.5, "k": 80, "A": 0.2}"#).oscillator())
        let heavy = try #require(figure("springOscillator", #"{"m": 2, "k": 20, "A": 0.2}"#).oscillator())
        let wide = try #require(figure("springOscillator", #"{"m": 0.5, "k": 20, "A": 0.4}"#).oscillator())
        #expect(abs(stiff.period - motion.period / 2) < 1e-12 && abs(heavy.period - 2 * motion.period) < 1e-12 && wide.period == motion.period)
    }

    @Test func springBlockAndGraphKeepTheSamePeriod() throws {
        let built = try scene("springOscillator", #"{"m": 0.5, "k": 20, "A": 0.2}"#)
        let compiled = CompiledIllustration(built)
        let motion = try #require(figure("springOscillator", #"{"m": 0.5, "k": 20, "A": 0.2}"#).oscillator())
        let screenPeriod = PremadeFigure.screenPeriod(motion.period)
        let release = Teach.start(2)
        let block = try #require(built.elements.first { $0.kind == .rect && $0.color == "accent" })
        func centre(_ t: Double) throws -> Double {
            let values = AnimatedFigureCheck.values(at: t)
            return try #require(compiled.value(block.x, values)) + 0.4
        }
        // The block moves as a cosine in the period it is given: the extremes and the centre are where they should be.
        let right = try centre(release), left = try centre(release + screenPeriod / 2), mid = try centre(release + screenPeriod / 4)
        #expect(abs(try centre(release + screenPeriod) - right) < 1e-6, "back at +A after one screen period")
        #expect(abs(mid - (right + left) / 2) < 1e-6, "through the equilibrium after a quarter")
        #expect(right > left)
        let equilibrium = try #require(built.elements.first { $0.kind == .line && $0.dashed == true && $0.color == "muted" })
        #expect(abs((compiled.value(equilibrium.x, [:]) ?? -1) - mid) < 1e-6, "the dashed line marks x = 0")
        // The spring runs from the wall to the face of the block, always.
        let spring = try #require(built.elements.first { $0.kind == .spring })
        for time in [release, release + 0.7, release + 1.9, release + 3.3] {
            let values = AnimatedFigureCheck.values(at: time)
            #expect(abs((compiled.value(spring.x2, values) ?? -9) - (try centre(time) - 0.4)) < 1e-6)
            #expect((compiled.value(spring.x2, values) ?? 0) > (compiled.value(spring.x, values) ?? 9) + 0.3, "the spring never has to vanish")
        }
        // The graph: two periods, a cosine starting at its peak, symmetric about the t axis.
        let wave = try #require(built.elements.first { $0.kind == .curve })
        let points = AnimatedFigureCheck.curvePoints(wave, built, at: 0.95 * (built.duration ?? 0), samples: 400)
        let axis = try #require(built.elements.first { $0.kind == .arrow }.flatMap { Double($0.y ?? "") })
        let highest = points.map(\.y).max() ?? 0, lowest = points.map(\.y).min() ?? 0
        #expect(abs((highest - axis) + (lowest - axis)) < 1e-2, "peaks and troughs are equally far from the axis")
        let peaks = points.indices.filter { index in
            let y = points[index].y
            return y > highest - 1e-2 * (highest - lowest) && (index == 0 || y >= points[index - 1].y) && (index == points.count - 1 || y > points[index + 1].y - 1e-9)
        }
        let columns = peaks.map { points[$0].x }
        var distinct: [Double] = []
        for x in columns where distinct.last.map({ abs($0 - x) > 0.3 }) ?? true { distinct.append(x) }
        #expect(distinct.count == 3, "peaks at t = 0, T and 2T: \(distinct)")
        if distinct.count == 3 { #expect(abs((distinct[1] - distinct[0]) - (distinct[2] - distinct[1])) < 0.05) }
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("ω = √(k/m) = 6,32 rad/s  ·  T = 2π/ω = 0,993 s  ·  f = 1/T = 1,01 Hz"), "\(labels)")
        #expect(labels.contains { $0.contains("vmáx = Aω = 1,26 m/s") && $0.contains("aₘₐₓ = Aω² = 8 m/s²") }, "\(labels)")
        #expect(labels.contains("T = 0,993 s") && labels.contains("+A") && labels.contains("−A"))
    }

    @Test func springSlidersAndRefusals() throws {
        let base = figure("springOscillator", #"{"m": 0.5, "k": 20, "A": 0.2}"#)
        #expect(base.needsParameterRecompile)
        let heavier = try #require(base.mergingParameters(["m": 2, "k": 20, "A": 0.2]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(heavier).contains { $0.contains("T = 2π/ω = 1,99 s") }, "\(AnimatedFigureCheck.finalLabels(heavier))")
        // A slower oscillator also looks slower on the screen.
        #expect(PremadeFigure.screenPeriod(3) > PremadeFigure.screenPeriod(0.3))
        #expect(PremadeFigure.screenPeriod(100) == 4 && PremadeFigure.screenPeriod(0.01) == 1.5)
        for json in [#"{"m": 0}"#, #"{"k": -5}"#, #"{"A": 0}"#, #"{"m": 0.5, "k": 20, "A": 500}"#] {
            #expect(figure("springOscillator", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: Resistor networks

    @Test func seriesAndParallelResistorsObeyKirchhoff() throws {
        let series = PremadeFigure.ResistorNetwork(parallel: false, emf: 12, resistances: [10, 20, 30])
        #expect(series.equivalent == 60 && abs(series.current - 0.2) < 1e-12)
        #expect(series.branchCurrents == [series.current, series.current, series.current], "the same current everywhere in series")
        #expect(abs(series.voltages.reduce(0, +) - 12) < 1e-12, "KVL: the voltages add up to ε")
        for (voltage, resistance) in zip(series.voltages, series.resistances) { #expect(abs(voltage - series.current * resistance) < 1e-12) }
        let parallel = PremadeFigure.ResistorNetwork(parallel: true, emf: 12, resistances: [10, 20, 30])
        #expect(abs(parallel.equivalent - 60.0 / 11.0) < 1e-12, "1/Req = 1/10 + 1/20 + 1/30 = 11/60")
        #expect(parallel.voltages == [12, 12, 12], "the same voltage across every branch")
        #expect(abs(parallel.branchCurrents.reduce(0, +) - parallel.current) < 1e-12, "KCL: the branch currents add up to I")
        #expect(abs(parallel.branchCurrents[0] - 1.2) < 1e-12 && abs(parallel.branchCurrents[2] - 0.4) < 1e-12)
        // Two equal resistors: R/2 in parallel, 2R in series. In parallel Req is below the smallest R.
        #expect(PremadeFigure.ResistorNetwork(parallel: true, emf: 1, resistances: [8, 8]).equivalent == 4)
        #expect(PremadeFigure.ResistorNetwork(parallel: false, emf: 1, resistances: [8, 8]).equivalent == 16)
        #expect(PremadeFigure.ResistorNetwork(parallel: true, emf: 1, resistances: [6, 3]).equivalent == 2)
        #expect(parallel.equivalent < 10 && series.equivalent > 30)
    }

    @Test func seriesCircuitDrawsItsPartsAndWritesTheNumbers() throws {
        let built = try scene("resistorNetwork", #"{"kind": "series", "V": 12, "R": [10, 20, 30]}"#)
        let parts = built.elements.filter { $0.kind == .component }
        #expect(parts.filter { $0.component == "resistor" }.count == 3 && parts.filter { $0.component == "battery" }.count == 1)
        let labels = AnimatedFigureCheck.finalLabels(built)
        for text in ["R₁ = 10 Ω", "R₂ = 20 Ω", "R₃ = 30 Ω", "U₁ = 2 V", "U₂ = 4 V", "U₃ = 6 V", "I = 0,2 A", "ε = 12 V"] {
            #expect(labels.contains(text), "\(text) missing in \(labels)")
        }
        #expect(labels.contains("Req = R₁ + R₂ + R₃ = 10 + 20 + 30 = 60 Ω"), "\(labels)")
        #expect(labels.contains("I = ε/Req = 12/60 = 0,2 A  ·  ΣU = 12 V = ε"), "\(labels)")
        // The resistors sit on the top wire in the order R₁, R₂, R₃; the loop is closed (no gap along the top).
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        let resistors = try parts.filter { $0.component == "resistor" }.map { (try #require(compiled.value($0.x, values)), try #require(compiled.value($0.x2, values))) }
        #expect(resistors.map(\.0) == resistors.map(\.0).sorted())
        let top = built.elements.filter { $0.kind == .line || $0.kind == .component }.compactMap { element -> (Double, Double)? in
            guard (compiled.value(element.visible, values) ?? 1) > 0, let y = compiled.value(element.y, values), let y2 = compiled.value(element.y2, values), abs(y - 4.2) < 1e-6, abs(y2 - 4.2) < 1e-6,
                  let x = compiled.value(element.x, values), let x2 = compiled.value(element.x2, values) else { return nil }
            return (min(x, x2), max(x, x2))
        }.sorted { $0.0 < $1.0 }
        for index in 1..<top.count { #expect(abs(top[index].0 - top[index - 1].1) < 1e-6, "the wire is continuous") }
        // The current is the same in every wire; before the resistors are drawn there is a plain wire in their place.
        let early = AnimatedFigureCheck.values(at: Teach.start(0) + 0.3)
        let plain = built.elements.filter { $0.kind == .line && (compiled.value($0.visible, early) ?? 0) > 0 }
        #expect(plain.count >= 5)
        #expect(built.elements.filter { $0.component == "resistor" }.allSatisfy { (compiled.value($0.visible, early) ?? 0) <= 0 })
    }

    @Test func parallelCircuitShowsWhatEachRailCarries() throws {
        let built = try scene("resistorNetwork", #"{"kind": "parallel", "V": 12, "R": [10, 20, 30]}"#)
        let labels = AnimatedFigureCheck.finalLabels(built)
        for text in ["R₁ = 10 Ω", "I₁ = 1,2 A", "I₂ = 0,6 A", "I₃ = 0,4 A", "ε = 12 V"] { #expect(labels.contains(text), "\(text) missing in \(labels)") }
        #expect(labels.contains("1/Req = 1/R₁ + 1/R₂ + 1/R₃ = 1/10 + 1/20 + 1/30  ⇒  Req = 5,45 Ω"), "\(labels)")
        #expect(labels.contains("I = ε/Req = 2,2 A = I₁ + I₂ + I₃ = 1,2 + 0,6 + 0,4 A"), "\(labels)")
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        // The three resistors are branches between the two rails, side by side.
        let resistors = built.elements.filter { $0.component == "resistor" }
        #expect(resistors.count == 3)
        for resistor in resistors {
            let x = try #require(compiled.value(resistor.x, values)), x2 = try #require(compiled.value(resistor.x2, values))
            #expect(abs(x - x2) < 1e-9, "vertical")
            #expect(abs((compiled.value(resistor.y, values) ?? 0) - 4.2) < 1e-9 && abs((compiled.value(resistor.y2, values) ?? 0) - 1.8) < 1e-9)
        }
        // The current in the top rail falls by each branch's share: I, then I − I₁, then I − I₁ − I₂.
        let rails = built.elements.filter { $0.kind == .line && abs((compiled.value($0.y, values) ?? 0) - 4.2) < 1e-6 && abs((compiled.value($0.y2, values) ?? 0) - 4.2) < 1e-6 }
            .sorted { (compiled.value($0.x, values) ?? 0) < (compiled.value($1.x, values) ?? 0) }
        let carried = rails.compactMap { compiled.value($0.current, values) }
        #expect(carried.count == 3)
        for (value, wanted) in zip(carried, [2.2, 1.0, 0.4]) { #expect(abs(value - wanted) < 1e-6, "\(carried)") }
        // Two branches also work.
        #expect(AnimatedFigureCheck.finalLabels(try scene("resistorNetwork", #"{"kind": "parallel", "V": 9, "R": [6, 3]}"#)).contains { $0.contains("Req = 2 Ω") })
    }

    @Test func resistorSlidersRewriteTheNumbers() throws {
        let base = figure("resistorNetwork", #"{"kind": "series", "V": 12, "R": [10, 20, 30]}"#)
        #expect(base.needsParameterRecompile)
        let moved = try #require(base.mergingParameters(["V": 24, "R1": 20, "R2": 20, "R3": 20]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(moved).contains("Req = R₁ + R₂ + R₃ = 20 + 20 + 20 = 60 Ω"))
        #expect(AnimatedFigureCheck.finalLabels(moved).contains("I = 0,4 A"))
        #expect(moved.parameters?.map(\.name) == ["V", "R1", "R2", "R3"])
        let two = try scene("resistorNetwork", #"{"kind": "series", "V": 6, "R": [4, 8]}"#)
        #expect(two.parameters?.map(\.name) == ["V", "R1", "R2"])
        for json in [#"{"kind": "series", "R": [10]}"#, #"{"kind": "mixed", "R": [10, 20]}"#, #"{"kind": "series", "R": [10, 0]}"#,
                     #"{"kind": "series", "R": [10, 20, 30, 40]}"#, #"{"kind": "series", "V": -5, "R": [10, 20]}"#, #"{"kind": "parallel"}"#] {
            #expect(figure("resistorNetwork", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }

    // MARK: Pulleys

    @Test func pulleyAccelerationAndTensionSatisfyNewtonsLaws() throws {
        // Atwood: 2 kg and 3 kg.
        let atwood = PremadeFigure.PulleySystem(onTable: false, m1: 2, m2: 3, g: 9.8)
        #expect(abs(atwood.acceleration - 1.96) < 1e-12 && abs(atwood.tension - 23.52) < 1e-12 && atwood.direction == 1)
        // The heavier mass: m₂g − T = m₂a. The lighter: T − m₁g = m₁a.
        #expect(abs(3 * 9.8 - atwood.tension - 3 * atwood.acceleration) < 1e-12)
        #expect(abs(atwood.tension - 2 * 9.8 - 2 * atwood.acceleration) < 1e-12)
        #expect(atwood.tension > 2 * 9.8 && atwood.tension < 3 * 9.8, "T lies between the two weights")
        // Swapped, the other mass goes down; equal masses stay put with T = mg.
        let swapped = PremadeFigure.PulleySystem(onTable: false, m1: 3, m2: 2, g: 9.8)
        #expect(swapped.direction == -1 && abs(swapped.acceleration - atwood.acceleration) < 1e-12 && abs(swapped.tension - atwood.tension) < 1e-12)
        let balanced = PremadeFigure.PulleySystem(onTable: false, m1: 4, m2: 4, g: 9.8)
        #expect(balanced.direction == 0 && balanced.acceleration == 0 && abs(balanced.tension - 4 * 9.8) < 1e-12)
        // A block on a smooth table pulled by a hanging mass: a = m₂g/(m₁ + m₂), T = m₁a.
        let table = PremadeFigure.PulleySystem(onTable: true, m1: 2, m2: 3, g: 9.8)
        #expect(abs(table.acceleration - 5.88) < 1e-12 && abs(table.tension - 11.76) < 1e-12)
        #expect(abs(table.tension - 2 * table.acceleration) < 1e-12 && abs(3 * 9.8 - table.tension - 3 * table.acceleration) < 1e-12)
        #expect(table.acceleration < 9.8, "never faster than free fall")
    }

    @Test func atwoodRopesKeepTheirTotalLengthAndTheHeavierMassGoesDown() throws {
        let built = try scene("atwood", #"{"kind": "atwood", "m1": 2, "m2": 3}"#)
        let compiled = CompiledIllustration(built)
        let ropes = built.elements.filter { $0.kind == .line && $0.color == "white" && $0.x == $0.x2 && ($0.y2 != $0.y) }
            .sorted { (compiled.value($0.x, [:]) ?? 0) < (compiled.value($1.x, [:]) ?? 0) }
        #expect(ropes.count == 2)
        func length(_ rope: Illustration.Element, _ t: Double) throws -> Double {
            let values = AnimatedFigureCheck.values(at: t)
            return abs(try #require(compiled.value(rope.y, values)) - (try #require(compiled.value(rope.y2, values))))
        }
        let start = Teach.start(2)
        var totals: [Double] = []
        var tops: [(Double, Double)] = []
        for index in 0...40 {
            let t = start + 3.5 * Double(index) / 40
            totals.append(try length(ropes[0], t) + length(ropes[1], t))
            let values = AnimatedFigureCheck.values(at: t)
            tops.append((try #require(compiled.value(ropes[0].y2, values)), try #require(compiled.value(ropes[1].y2, values))))
        }
        for total in totals { #expect(abs(total - totals[0]) < 1e-3, "the rope does not stretch") }
        // m₂ (right, 3 kg) goes down and m₁ (left, 2 kg) goes up, by the same distance each instant.
        #expect(tops.last!.1 < tops.first!.1 - 0.5 && tops.last!.0 > tops.first!.0 + 0.5)
        for (left, right) in tops { #expect(abs((left - tops[0].0) + (right - tops[0].1)) < 1e-3) }
        // The distance grows as t²: after half of the time a quarter of the way (constant acceleration from rest).
        let halfway = tops[20].1, quarter = tops[0].1 - (tops[0].1 - tops[40].1) / 4
        #expect(abs(halfway - quarter) < 1e-3)
        // Forces and labels never collide, at any moment.
        for index in 0...100 {
            let t = (built.duration ?? 0) * Double(index) / 100
            #expect(AnimatedFigureCheck.overlapProblems(built, at: t).isEmpty, "t = \(t): \(AnimatedFigureCheck.overlapProblems(built, at: t).prefix(2))")
            #expect(AnimatedFigureCheck.boundsProblems(built, at: t).isEmpty, "t = \(t): \(AnimatedFigureCheck.boundsProblems(built, at: t).prefix(2))")
        }
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("a = (m₂ − m₁)g/(m₁ + m₂) = 1,96 m/s²") && labels.contains("T = 2m₁m₂g/(m₁ + m₂) = 23,5 N"), "\(labels)")
        #expect(labels.contains("m₁ = 2 kg  ·  m₂ = 3 kg") && labels.contains("P₁") && labels.contains("P₂") && labels.contains("T"))
        // The weight arrows are in proportion to the weights, and T is between them.
        let weights = built.elements.filter { $0.kind == .arrow && $0.color != "white" }
        let tensions = built.elements.filter { $0.kind == .arrow && $0.color == "white" }
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        func size(_ arrow: Illustration.Element) -> Double { abs((compiled.value(arrow.y2, values) ?? 0) - (compiled.value(arrow.y, values) ?? 0)) }
        #expect(weights.count == 2 && tensions.count == 2)
        let small = size(weights[0]), big = size(weights[1])
        #expect(abs(big / small - 1.5) < 1e-2, "3 kg weighs 1.5 times 2 kg")
        #expect(abs(size(tensions[0]) / small - 23.52 / 19.6) < 1e-2)
        // Equal masses: nothing moves, so one step fewer and no motion at all.
        let balanced = try scene("atwood", #"{"kind": "atwood", "m1": 4, "m2": 4}"#)
        #expect(balanced.stepPlayback?.stepCount == 4)
        #expect(AnimatedFigureCheck.finalLabels(balanced).contains { $0.contains("a = 0") })
    }

    @Test func blockOnTableIsPulledByTheHangingMass() throws {
        let built = try scene("atwood", #"{"kind": "table", "m1": 2, "m2": 3}"#)
        let compiled = CompiledIllustration(built)
        let blocks = built.elements.filter { $0.kind == .rect }
        let block = try #require(blocks.first { $0.color == "accent" }), hanging = try #require(blocks.first { $0.color == "second" })
        let start = Teach.start(2)
        let before = AnimatedFigureCheck.values(at: start - 0.1), after = AnimatedFigureCheck.values(at: start + 3.5)
        // The block moves right along the table as far as the hanging mass drops.
        let slid = try #require(compiled.value(block.x, after)) - (try #require(compiled.value(block.x, before)))
        let dropped = try #require(compiled.value(hanging.y, before)) - (try #require(compiled.value(hanging.y, after)))
        #expect(slid > 0.5 && abs(slid - dropped) < 1e-3, "the string is taut: \(slid) vs \(dropped)")
        // The block stays on the table top.
        #expect(abs((compiled.value(block.y, before) ?? 0) - (compiled.value(block.y, after) ?? 1)) < 1e-9)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains { $0.contains("a = m₂g/(m₁ + m₂) = 5,88 m/s²") }, "\(labels)")
        #expect(labels.contains("T = m₁m₂g/(m₁ + m₂) = 11,8 N"), "\(labels)")
        for index in 0...100 {
            let t = (built.duration ?? 0) * Double(index) / 100
            #expect(AnimatedFigureCheck.overlapProblems(built, at: t).isEmpty, "t = \(t)")
            #expect(AnimatedFigureCheck.boundsProblems(built, at: t).isEmpty, "t = \(t): \(AnimatedFigureCheck.boundsProblems(built, at: t).prefix(2))")
        }
    }

    @Test func pulleySlidersAndRefusals() throws {
        let base = figure("atwood", #"{"kind": "atwood", "m1": 2, "m2": 3}"#)
        #expect(base.needsParameterRecompile)
        let moved = try #require(base.mergingParameters(["m1": 5, "m2": 1]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(moved).contains("a = (m₂ − m₁)g/(m₁ + m₂) = 6,53 m/s²"), "\(AnimatedFigureCheck.finalLabels(moved))")
        for json in [#"{"kind": "atwood", "m1": 2}"#, #"{"kind": "spiral", "m1": 2, "m2": 3}"#, #"{"kind": "atwood", "m1": 0, "m2": 3}"#,
                     #"{"kind": "table", "m1": 2, "m2": -3}"#, #"{"kind": "atwood", "m1": 2, "m2": 3, "g": 0}"#] {
            #expect(figure("atwood", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}
