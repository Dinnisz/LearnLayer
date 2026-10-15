//
//  PremadeFigureBatch3Physics.swift
//  LearnLayer
//

import Foundation

// MARK: - Free-body diagram

extension PremadeFigure {
    /// The forces on a block on a horizontal floor, pulled by F at an angle above the horizontal.
    /// One coefficient μ serves as the limit of static friction and as the kinetic friction.
    struct BlockForces: Equatable {
        var weight: Double
        var normal: Double
        var pullX: Double
        var pullY: Double
        var friction: Double
        var acceleration: Double
        var sliding: Bool
    }

    static func blockForces(mass: Double, pull: Double, angleDegrees: Double, mu: Double, g: Double = 9.8) -> BlockForces? {
        guard mass > 0, pull >= 0, mu >= 0, g > 0, angleDegrees >= 0, angleDegrees < 90 else { return nil }
        let angle = angleDegrees * Double.pi / 180
        let weight = mass * g
        let pullX = pull * cos(angle), pullY = pull * sin(angle)
        let normal = weight - pullY
        // A pull that lifts the block off the floor is not this diagram.
        guard normal > 1e-9 else { return nil }
        let limit = mu * normal
        if pullX <= limit + 1e-9 {
            return BlockForces(weight: weight, normal: normal, pullX: pullX, pullY: pullY, friction: pullX, acceleration: 0, sliding: false)
        }
        return BlockForces(weight: weight, normal: normal, pullX: pullX, pullY: pullY, friction: limit,
                           acceleration: (pullX - limit) / mass, sliding: true)
    }

    func compileFreeBody(title: String, language: String) -> Illustration? {
        let mass = numberParam("m") ?? 5, pull = numberParam("F") ?? 20
        let angle = numberParam("angle") ?? 0, mu = numberParam("mu") ?? 0.2
        let g = numberParam("g") ?? 9.8
        guard mass <= 1e4, pull <= 1e5, let forces = Self.blockForces(mass: mass, pull: pull, angleDegrees: angle, mu: mu, g: g) else { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        let pulling = pull > 1e-9
        let steps = pulling ? 5 : 3

        // Words first.
        canvas.caption("N = mg − F·sin α = \(n(forces.weight)) − \(n(forces.pullY)) = \(n(forces.normal)) N", row: 0, color: "white",
                       visible: Anim.after(Teach.start(1)))
        let last = Teach.start(steps - 1)
        if !pulling {
            canvas.caption(canvas.say("Sem força aplicada: ΣF = 0, o bloco fica em repouso", "No applied force: ΣF = 0, the block stays at rest"),
                           row: 1, color: "accent", visible: Anim.after(last))
        } else if forces.sliding {
            canvas.caption("ΣFₓ = F·cos α − Fₐ = m·a  ⇒  a = \(n(forces.acceleration)) m/s²", row: 1, color: "accent", visible: Anim.after(last))
        } else {
            canvas.caption(canvas.say("F·cos α ≤ μN: Fₐ = F·cos α, ΣF = 0, o bloco não desliza",
                                      "F·cos α ≤ μN: Fₐ = F·cos α, ΣF = 0, the block does not slide"),
                           row: 1, color: "accent", visible: Anim.after(last))
        }

        // Arrows are drawn to one scale, so that their lengths compare the forces.
        let biggest = max(forces.weight, forces.normal, pull, forces.friction, forces.acceleration * mass)
        let scale = 1.9 / biggest
        let centre = Point2D(x: 4.4, y: 3.0)
        canvas.box(centre.x - 0.25, centre.y - 0.2, width: 0.5, height: 0.4, color: "muted")
        let radians = angle * Double.pi / 180

        // Step 1: the weight. Step 2: the normal force.
        let weightTip = Point2D(x: centre.x, y: centre.y - scale * forces.weight)
        canvas.growingArrow(centre, weightTip, start: Teach.start(0), color: "white")
        canvas.label("P = \(n(forces.weight)) N", centre.x + 0.15, weightTip.y, anchor: "leading", color: "white", visible: Anim.after(Teach.start(0) + 0.8))
        let normalTip = Point2D(x: centre.x, y: centre.y + scale * forces.normal)
        canvas.growingArrow(centre, normalTip, start: Teach.start(1), color: "accent")
        canvas.label("N = \(n(forces.normal)) N", centre.x + 0.15, normalTip.y, anchor: "leading", color: "accent", visible: Anim.after(Teach.start(1) + 0.8))
        if pulling {
            // Step 3: the applied force and its components. Step 4: friction. Step 5: the resultant.
            let tip = Point2D(x: centre.x + scale * pull * cos(radians), y: centre.y + scale * pull * sin(radians))
            canvas.growingArrow(centre, tip, start: Teach.start(2), color: "white")
            canvas.label("F = \(n(pull)) N", tip.x + 0.15, tip.y + 0.2, anchor: "leading", color: "white", visible: Anim.after(Teach.start(2) + 0.8))
            if angle > 1e-9 {
                let foot = Point2D(x: tip.x, y: centre.y)
                canvas.line(centre.x, centre.y, foot.x, foot.y, color: "muted", dashed: true, visible: Anim.after(Teach.start(2) + 0.8))
                canvas.line(foot.x, foot.y, tip.x, tip.y, color: "muted", dashed: true, visible: Anim.after(Teach.start(2) + 0.8))
            }
            let frictionTip = Point2D(x: centre.x - scale * forces.friction, y: centre.y)
            if forces.friction > 1e-9 {
                canvas.growingArrow(centre, frictionTip, start: Teach.start(3), color: "second")
                canvas.label("Fₐ = \(n(forces.friction)) N", frictionTip.x - 0.12, centre.y, anchor: "trailing", color: "second",
                             visible: Anim.after(Teach.start(3) + 0.8))
            }
            let resultant = forces.acceleration * mass
            let from = Point2D(x: 7.2, y: 1.7)
            if forces.sliding {
                canvas.growingArrow(from, Point2D(x: from.x + scale * resultant, y: from.y), start: Teach.start(4), color: "accent")
                canvas.label("ΣF = m·a = \(n(resultant)) N", from.x, from.y + 0.35, anchor: "leading", color: "accent", visible: Anim.after(Teach.start(4) + 0.8))
            } else {
                canvas.label("ΣF = 0", from.x, from.y, anchor: "leading", color: "accent", visible: Anim.after(Teach.start(4)))
            }
        }
        canvas.recordSteps(Teach.boundaries(steps: steps))
        let parameters = [
            Self.slider("m", label: "m (kg)", value: mass, min: 2, max: 10),
            Self.slider("F", label: "F (N)", value: pull, min: 0, max: 30),
            Self.slider("angle", label: "α (°)", value: angle, min: 0, max: 30),
            Self.slider("mu", label: "μ", value: mu, min: 0, max: 0.8),
        ]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 0.6), parameters: parameters)
    }
}

// MARK: - Uniform circular motion

extension PremadeFigure {
    struct CircularMotion: Equatable {
        var radius: Double
        var speed: Double

        var angularSpeed: Double { speed / radius }
        var period: Double { 2 * Double.pi * radius / speed }
        var frequency: Double { speed / (2 * Double.pi * radius) }
        /// Centripetal acceleration v²/r, which is also ω²r.
        var centripetal: Double { speed * speed / radius }
    }

    /// The radius, and the speed given directly, or through the period or the angular speed.
    func circularMotion() -> CircularMotion? {
        guard let r = numberParam("r") ?? numberParam("radius"), r > 0.05, r <= 1e3 else { return nil }
        let v: Double
        if let speed = numberParam("v") {
            v = speed
        } else if let period = numberParam("T"), period > 0 {
            v = 2 * Double.pi * r / period
        } else if let omega = numberParam("omega"), omega > 0 {
            v = omega * r
        } else {
            return nil
        }
        guard v > 0.05, v <= 1e4 else { return nil }
        return CircularMotion(radius: r, speed: v)
    }

    func compileCircularMotion(title: String, language: String) -> Illustration? {
        guard let motion = circularMotion() else { return nil }
        let mass = numberParam("m")
        if let mass, mass <= 0 || mass > 1e6 { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        let steps = 3

        // Words first.
        canvas.caption("v = ωr  ·  ω = v/r = \(n(motion.angularSpeed)) rad/s  ·  T = 2πr/v = \(n(motion.period)) s",
                       row: 0, color: "white", visible: Anim.after(Teach.start(1)))
        var force = ""
        if let mass { force = "  ·  F = m·aₙ = \(n(mass * motion.centripetal)) N" }
        canvas.caption(canvas.say("aₙ = v²/r = \(n(motion.centripetal)) m/s², para o centro\(force)", "aₙ = v²/r = \(n(motion.centripetal)) m/s², towards the centre\(force)"),
                       row: 1, color: "accent", visible: Anim.after(Teach.start(2)))

        // The picture is drawn in proportion to nothing but the order of size: a bigger r, v or aₙ gives a bigger circle or arrow.
        let centre = Point2D(x: 4.6, y: 3.0)
        let radius = min(1.5, max(0.8, 0.55 + 0.25 * motion.radius))
        let velocityLength = min(0.8, max(0.5, 0.45 + 0.08 * motion.speed))
        let accelerationLength = max(0.35, min(0.4 + 0.9 * motion.centripetal / (motion.centripetal + 10), 0.6 * radius))
        let start = Teach.start(1)
        let elapsed = "((t-\(Anim.lit(start))+abs(t-\(Anim.lit(start))))/2)"
        let angle = "1.4*\(elapsed)"
        let px = "\(Anim.n(centre.x)) + \(Anim.n(radius))*cos(\(angle))", py = "\(Anim.n(centre.y)) + \(Anim.n(radius))*sin(\(angle))"
        canvas.ring(centre.x, centre.y, radius: radius, color: "muted", dashed: true, visible: Anim.after(Teach.start(0)))
        canvas.dot(centre.x, centre.y, color: "white", visible: Anim.after(Teach.start(0)))
        canvas.line(centre.x, centre.y, px, py, color: "muted", dashed: true, visible: Anim.after(Teach.start(0)))
        canvas.elements.append(.init(kind: .point, x: px, y: py, color: "accent", visible: Anim.after(Teach.start(0))))
        // Counter-clockwise: v is tangent, aₙ points at the centre.
        let vx = "-\(Anim.n(velocityLength))*sin(\(angle))", vy = "\(Anim.n(velocityLength))*cos(\(angle))"
        canvas.arrow(px, py, "(\(px)) + \(vx)", "(\(py)) + \(vy)", color: "second", visible: Anim.after(start))
        canvas.movingLabel("v", "(\(px)) + \(Anim.n(velocityLength + 0.3))*(-sin(\(angle)))", "(\(py)) + \(Anim.n(velocityLength + 0.3))*cos(\(angle))",
                           color: "second", visible: Anim.after(start))
        let second = Teach.start(2)
        let ax = "-\(Anim.n(accelerationLength))*cos(\(angle))", ay = "-\(Anim.n(accelerationLength))*sin(\(angle))"
        canvas.arrow(px, py, "(\(px)) + \(ax)", "(\(py)) + \(ay)", color: "accent", visible: Anim.after(second))
        // The name of aₙ sits beside the middle of its arrow, on the side v points to, clear of the centre.
        let half = Anim.n(accelerationLength / 2)
        canvas.movingLabel("aₙ", "(\(px)) - \(half)*cos(\(angle)) - 0.32*sin(\(angle))", "(\(py)) - \(half)*sin(\(angle)) + 0.32*cos(\(angle))",
                           color: "accent", visible: Anim.after(second))
        canvas.recordSteps(Teach.boundaries(steps: steps))
        let parameters = [
            Self.slider("r", label: "r (m)", value: motion.radius, min: min(0.5, motion.radius), max: max(5, motion.radius)),
            Self.slider("v", label: "v (m/s)", value: motion.speed, min: min(1, motion.speed), max: max(10, motion.speed)),
        ]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 4.0), parameters: parameters)
    }
}

// MARK: - Energy bars

extension PremadeFigure {
    struct EnergyState: Equatable {
        var height: Double
        var speed: Double
        var kinetic: Double
        var potential: Double
        var total: Double
    }

    /// A body launched straight up at `upSpeed` from `height` (0 for a body that is dropped), no air resistance.
    static func energyState(mass: Double, height: Double, upSpeed: Double, g: Double, time: Double) -> EnergyState {
        let y = height + upSpeed * time - 0.5 * g * time * time
        let v = upSpeed - g * time
        let kinetic = 0.5 * mass * v * v, potential = mass * g * y
        return EnergyState(height: y, speed: v, kinetic: kinetic, potential: potential,
                           total: mass * g * height + 0.5 * mass * upSpeed * upSpeed)
    }

    /// When the body reaches the ground.
    static func timeToGround(height: Double, upSpeed: Double, g: Double) -> Double {
        (upSpeed + (upSpeed * upSpeed + 2 * g * height).squareRoot()) / g
    }

    func compileEnergyBars(title: String, language: String) -> Illustration? {
        let mass = numberParam("m") ?? 2, height = numberParam("h") ?? 10, launch = numberParam("v0") ?? 0
        let g = numberParam("g") ?? 9.8
        guard (0.001...1e4).contains(mass), (0.1...1e3).contains(height), (0...200).contains(launch), g > 0, g <= 30 else { return nil }
        let flight = Self.timeToGround(height: height, upSpeed: launch, g: g)
        let total = mass * g * height + 0.5 * mass * launch * launch
        let peak = height + launch * launch / (2 * g)
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }

        // Words first.
        let formula = launch > 0
            ? "Em = mgh + ½mv₀² = \(n(mass))·\(n(g))·\(n(height)) + ½·\(n(mass))·\(n(launch))² = \(n(total)) J"
            : "Em = mgh = \(n(mass))·\(n(g))·\(n(height)) = \(n(total)) J"
        canvas.caption(formula, row: 0, color: "white", visible: Anim.after(Teach.start(1)))
        let motionStart = Teach.start(2), motionEnd = motionStart + 4.0
        canvas.caption(canvas.say("Ec + Ep = Em em cada instante · no solo: Ec = Em = \(n(total)) J, Ep = 0",
                                  "KE + PE = E at every moment · at the ground: KE = E = \(n(total)) J, PE = 0"),
                       row: 1, color: "accent", visible: Anim.after(motionEnd + 0.2))

        // The body on its track: ground, a ruler for the height, and the ball.
        let ground = 1.3, top = 4.9
        func worldY(_ y: String) -> String { "\(Anim.n(ground)) + \(Anim.n((top - ground) / peak))*(\(y))" }
        canvas.line(1.0, ground, 3.4, ground, color: "muted")
        canvas.line(1.7, ground, 1.7, ground + (top - ground) * height / peak, color: "muted", dashed: true, visible: Anim.after(Teach.start(0)))
        canvas.label("h = \(n(height)) m", 1.58, ground + (top - ground) * height / peak / 2, anchor: "trailing", color: "muted", visible: Anim.after(Teach.start(0)))
        let tau = Anim.simTime(tMax: flight, from: motionStart, to: motionEnd)
        let y = "\(Anim.lit(height)) + \(Anim.lit(launch))*(\(tau)) - \(Anim.lit(0.5 * g))*(\(tau))*(\(tau))"
        canvas.elements.append(.init(kind: .point, x: "2.4", y: worldY(y), text: nil, color: "white"))

        // The three bars grow from the same base: Ec, Ep, and their sum Em, which does not change.
        let barBase = ground, barMax = 3.4
        let speedText = "(\(Anim.lit(launch)) - \(Anim.lit(g))*(\(tau)))"
        let kineticFraction = "0.5*\(speedText)*\(speedText)/\(Anim.n(total / mass))"
        let potentialFraction = "\(Anim.lit(g))*(\(y))/\(Anim.n(total / mass))"
        let bars: [(name: String, x: Double, color: String, fraction: String)] = [
            (canvas.say("Ec", "KE"), 5.0, "accent", kineticFraction),
            (canvas.say("Ep", "PE"), 6.5, "second", potentialFraction),
            (canvas.say("Em", "E"), 8.0, "white", "1"),
        ]
        canvas.line(4.6, barBase, 9.2, barBase, color: "muted", visible: Anim.after(Teach.start(1)))
        for bar in bars {
            canvas.elements.append(.init(kind: .rect, x: Anim.n(bar.x), y: Anim.n(barBase), w: "0.9", h: "\(Anim.n(barMax))*(\(bar.fraction))",
                                         color: bar.color, visible: Anim.after(Teach.start(1))))
            canvas.label(bar.name, bar.x + 0.45, barBase - 0.3, anchor: "center", color: bar.color, visible: Anim.after(Teach.start(1)))
        }
        canvas.recordSteps([0, Teach.start(0) + 0.95, Teach.start(1) + 0.95, motionEnd + 0.05, motionEnd + 0.4])
        let parameters = [
            Self.slider("h", label: "h (m)", value: height, min: min(2, height), max: max(30, height)),
            Self.slider("v0", label: "v₀ (m/s)", value: launch, min: 0, max: max(15, launch)),
            Self.slider("m", label: "m (kg)", value: mass, min: min(1, mass), max: max(10, mass)),
        ]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: motionEnd + 1.0), parameters: parameters)
    }
}

// MARK: - Collision before and after

extension PremadeFigure {
    struct Collision: Equatable {
        var m1: Double
        var m2: Double
        var v1: Double
        var v2: Double
        /// Coefficient of restitution: 1 elastic, 0 perfectly inelastic.
        var restitution: Double

        /// The velocities after the collision, from momentum conservation and v₂′ − v₁′ = −e(v₂ − v₁).
        var v1After: Double { ((m1 - restitution * m2) * v1 + (1 + restitution) * m2 * v2) / (m1 + m2) }
        var v2After: Double { ((m2 - restitution * m1) * v2 + (1 + restitution) * m1 * v1) / (m1 + m2) }
        var momentumBefore: Double { m1 * v1 + m2 * v2 }
        var momentumAfter: Double { m1 * v1After + m2 * v2After }
        var kineticBefore: Double { 0.5 * m1 * v1 * v1 + 0.5 * m2 * v2 * v2 }
        var kineticAfter: Double { 0.5 * m1 * v1After * v1After + 0.5 * m2 * v2After * v2After }
    }

    func collision() -> Collision? {
        guard let m1 = numberParam("m1"), let m2 = numberParam("m2"), let v1 = numberParam("v1") else { return nil }
        let v2 = numberParam("v2") ?? 0
        var restitution = 1.0
        if let given = numberParam("e") {
            restitution = given
        } else if let kind = textParam("kind") {
            switch kind {
            case "elastic": restitution = 1
            case "inelastic": restitution = 0
            default: return nil
            }
        }
        // Block 1 is on the left and must be catching up with block 2.
        guard (0.01...1e3).contains(m1), (0.01...1e3).contains(m2), abs(v1) <= 100, abs(v2) <= 100, v1 > v2,
              (0...1).contains(restitution) else { return nil }
        return Collision(m1: m1, m2: m2, v1: v1, v2: v2, restitution: restitution)
    }

    func compileCollision(title: String, language: String) -> Illustration? {
        guard let hit = collision() else { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        let after1 = hit.v1After, after2 = hit.v2After

        // Timing: the blocks wait, then travel for `approach` seconds to touch at the contact time, then separate (or not).
        let wait = 0.9, approach = 2.2, tail = 2.4
        let contact = wait + approach, end = contact + tail
        let kindText: String
        if abs(hit.restitution - 1) < 1e-9 {
            kindText = canvas.say("elástica", "elastic")
        } else if hit.restitution < 1e-9 {
            kindText = canvas.say("inelástica", "perfectly inelastic")
        } else {
            kindText = canvas.say("parcial, e = \(n(hit.restitution))", "partial, e = \(n(hit.restitution))")
        }

        // Words first: momentum above, energy below; the "after" lines replace the "before" ones.
        canvas.caption(canvas.say("Antes: p = m₁v₁ + m₂v₂ = \(n(hit.m1))·\(n(hit.v1)) + \(n(hit.m2))·\(n(hit.v2)) = \(n(hit.momentumBefore)) kg·m/s",
                                  "Before: p = m₁v₁ + m₂v₂ = \(n(hit.m1))·\(n(hit.v1)) + \(n(hit.m2))·\(n(hit.v2)) = \(n(hit.momentumBefore)) kg·m/s"),
                       row: 0, color: "white", visible: Anim.window(0.3, contact))
        canvas.caption(canvas.say("Depois: p′ = \(n(hit.m1))·\(n(after1)) + \(n(hit.m2))·\(n(after2)) = \(n(hit.momentumAfter)) kg·m/s (conservada)",
                                  "After: p′ = \(n(hit.m1))·\(n(after1)) + \(n(hit.m2))·\(n(after2)) = \(n(hit.momentumAfter)) kg·m/s (conserved)"),
                       row: 0, color: "white", visible: Anim.after(contact), claim: false)
        canvas.caption("Ec = ½m₁v₁² + ½m₂v₂² = \(n(hit.kineticBefore)) J", row: 1, color: "accent", visible: Anim.window(0.3, contact))
        let lost = hit.kineticBefore - hit.kineticAfter
        let energyAfter = lost < 1e-9 * max(1, hit.kineticBefore)
            ? canvas.say("Ec′ = \(n(hit.kineticAfter)) J: conserva-se (\(kindText))", "KE′ = \(n(hit.kineticAfter)) J: conserved (\(kindText))")
            : canvas.say("Ec′ = \(n(hit.kineticAfter)) J: perdem-se \(n(lost)) J (\(kindText))", "KE′ = \(n(hit.kineticAfter)) J: \(n(lost)) J lost (\(kindText))")
        canvas.caption(energyAfter, row: 1, color: "accent", visible: Anim.after(contact), claim: false)

        // Block sizes grow with the mass; both sit on the floor, and meet at the contact point.
        let floor = 2.2
        let width1 = min(1.6, max(0.7, 0.6 + 0.1 * hit.m1)), width2 = min(1.6, max(0.7, 0.6 + 0.1 * hit.m2))
        let height1 = min(1.1, max(0.6, 0.5 + 0.06 * hit.m1)), height2 = min(1.1, max(0.6, 0.5 + 0.06 * hit.m2))
        let lower = 1.9, upper = 8.1
        let meeting = (lower + width1 + upper - width2) / 2
        // The picture's speed scale k: world units per (m/s · s), as large as keeps both blocks inside [lower, upper] all the time.
        var scale = 0.6
        func limit(_ base: Double, _ coefficient: Double) {
            if coefficient > 1e-12 { scale = min(scale, (upper - base) / coefficient) }
            if coefficient < -1e-12 { scale = min(scale, (lower - base) / coefficient) }
        }
        // Positions of the right face of block 1 and the left face of block 2 at the start and at the end.
        limit(meeting, -hit.v1 * approach); limit(meeting - width1, -hit.v1 * approach); limit(meeting - width1, hit.v1After * tail)
        limit(meeting, -hit.v2 * approach); limit(meeting + width2, -hit.v2 * approach); limit(meeting + width2, hit.v2After * tail)
        limit(meeting, hit.v2After * tail)
        limit(meeting, hit.v1After * tail)
        scale = max(scale, 0.01)
        let u = "((t-\(Anim.lit(wait))+abs(t-\(Anim.lit(wait))))/2)"
        let capped = "((\(u)+\(Anim.n(approach + tail))-abs(\(u)-\(Anim.n(approach + tail))))/2)"
        let before = "((\(capped)+\(Anim.n(approach))-abs(\(capped)-\(Anim.n(approach))))/2)"
        let afterContact = "((\(capped)-\(Anim.n(approach))+abs(\(capped)-\(Anim.n(approach))))/2)"
        func face(_ v: Double, _ vAfter: Double) -> String {
            "\(Anim.n(meeting)) + \(Anim.lit(scale))*(\(Anim.lit(v))*(\(before)-\(Anim.n(approach))) + \(Anim.lit(vAfter))*\(afterContact))"
        }
        let right1 = face(hit.v1, after1), left2 = face(hit.v2, after2)
        canvas.line(0.7, floor, 9.3, floor, color: "muted")
        canvas.elements.append(.init(kind: .rect, x: "(\(right1)) - \(Anim.n(width1))", y: Anim.n(floor), w: Anim.n(width1), h: Anim.n(height1), text: "m₁", color: "accent"))
        canvas.elements.append(.init(kind: .rect, x: left2, y: Anim.n(floor), w: Anim.n(width2), h: Anim.n(height2), text: "m₂", color: "second"))

        // Velocity arrows over each block, at two heights so that their names never meet; a velocity of zero draws none.
        let arrowLength = 0.2
        func velocityArrow(centre: String, y: Double, speed: Double, name: String, color: String, visible: String) {
            guard abs(speed) > 1e-9 else { return }
            let length = max(-1.0, min(1.0, arrowLength * speed))
            canvas.arrow(centre, Anim.n(y), "(\(centre)) + \(Anim.lit(length))", Anim.n(y), color: color, visible: visible)
            let reach = length + (length > 0 ? 0.32 : -0.32)
            canvas.movingLabel(name, "(\(centre)) + \(Anim.lit(reach))", Anim.n(y), color: color, visible: visible)
        }
        let centre1 = "(\(right1)) - \(Anim.n(width1 / 2))", centre2 = "(\(left2)) + \(Anim.n(width2 / 2))"
        let row1 = 3.7, row2 = 4.4
        let beforeShown = Anim.window(0.3, contact), afterShown = Anim.after(contact)
        velocityArrow(centre: centre1, y: row1, speed: hit.v1, name: "v₁", color: "accent", visible: beforeShown)
        velocityArrow(centre: centre2, y: row2, speed: hit.v2, name: "v₂", color: "second", visible: beforeShown)
        velocityArrow(centre: centre1, y: row1, speed: after1, name: "v₁′", color: "accent", visible: afterShown)
        velocityArrow(centre: centre2, y: row2, speed: after2, name: "v₂′", color: "second", visible: afterShown)
        canvas.recordSteps([0, 0.6, contact + 0.3, end + 0.1])
        let parameters = [
            Self.slider("m1", label: "m₁ (kg)", value: hit.m1, min: min(0.5, hit.m1), max: max(5, hit.m1)),
            Self.slider("m2", label: "m₂ (kg)", value: hit.m2, min: min(0.5, hit.m2), max: max(5, hit.m2)),
            Self.slider("e", label: "e", value: hit.restitution, min: 0, max: 1),
            Self.slider("v1", label: "v₁ (m/s)", value: hit.v1, min: min(hit.v2 + 0.5, hit.v1), max: max(8, hit.v1)),
        ]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.8), parameters: parameters)
    }
}

// MARK: - Mass on a spring

extension PremadeFigure {
    struct Oscillator: Equatable {
        var mass: Double
        var stiffness: Double
        var amplitude: Double

        var omega: Double { (stiffness / mass).squareRoot() }
        var period: Double { 2 * Double.pi / omega }
        var frequency: Double { 1 / period }
        var maxSpeed: Double { amplitude * omega }
        var maxAcceleration: Double { amplitude * omega * omega }
        /// ½kA², which is also ½mv²ₘₐₓ and the potential energy at the turning points.
        var energy: Double { 0.5 * stiffness * amplitude * amplitude }
        /// x(t) = A cos ωt: released from rest at x = A.
        func position(at time: Double) -> Double { amplitude * cos(omega * time) }
        func velocity(at time: Double) -> Double { -amplitude * omega * sin(omega * time) }
    }

    /// The seconds one period of the oscillator takes on the screen: slower oscillators look slower, within reason.
    static func screenPeriod(_ period: Double) -> Double { min(4, max(1.5, 1.2 + 0.7 * period)) }

    func oscillator() -> Oscillator? {
        let mass = numberParam("m") ?? 0.5, stiffness = numberParam("k") ?? 20, amplitude = numberParam("A") ?? 0.2
        guard (0.001...1e3).contains(mass), (0.01...1e5).contains(stiffness), (0.001...100).contains(amplitude) else { return nil }
        return Oscillator(mass: mass, stiffness: stiffness, amplitude: amplitude)
    }

    func compileSpringOscillator(title: String, language: String) -> Illustration? {
        guard let motion = oscillator() else { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        let pull = Teach.start(1), release = Teach.start(2)
        let screenPeriod = Self.screenPeriod(motion.period)
        let oscillationEnd = release + 2 * screenPeriod

        // Words first.
        canvas.caption("ω = √(k/m) = \(n(motion.omega)) rad/s  ·  T = 2π/ω = \(n(motion.period)) s  ·  f = 1/T = \(n(motion.frequency)) Hz",
                       row: 0, color: "white", visible: Anim.after(release))
        let top = canvas.say("vmáx", "vmax")
        canvas.caption("x(t) = A·cos ωt  ·  \(top) = Aω = \(n(motion.maxSpeed)) m/s  ·  aₘₐₓ = Aω² = \(n(motion.maxAcceleration)) m/s²",
                       row: 1, color: "accent", visible: Anim.after(Teach.start(3)))

        // The block on its spring: the picture's amplitude grows with A, within the room there is.
        let equilibrium = 3.1, wall = 0.9, floor = 2.6
        let visual = 0.5 + 0.9 * min(1, max(0, (motion.amplitude - 0.05) / 0.45))
        canvas.line(wall, floor, 4.95, floor, color: "muted")
        canvas.line(wall, 2.3, wall, 3.9, color: "white")
        canvas.line(equilibrium, 2.3, equilibrium, 3.9, color: "muted", dashed: true, visible: Anim.after(Teach.start(0)))
        canvas.label("0", equilibrium, 2.1, anchor: "center", color: "muted", visible: Anim.after(Teach.start(0)))
        for (name, sign) in [("−A", -1.0), ("+A", 1.0)] {
            canvas.line(equilibrium + sign * visual, 2.3, equilibrium + sign * visual, 3.9, color: "muted", dashed: true, visible: Anim.after(pull + 0.8))
            canvas.label(name, equilibrium + sign * visual, 2.1, anchor: "center", color: "muted", visible: Anim.after(pull + 0.8))
        }
        let osc = "((t-\(Anim.lit(release))+abs(t-\(Anim.lit(release))))/2)"
        let phase = "2*pi*\(osc)/\(Anim.n(screenPeriod))"
        let centre = "\(Anim.n(equilibrium)) + \(Anim.n(visual))*\(Anim.ramp(pull, pull + 0.8))*cos(\(phase))"
        canvas.elements.append(.init(kind: .rect, x: "(\(centre)) - 0.4", y: Anim.n(floor), w: "0.8", h: "0.8", text: "m", color: "accent"))
        canvas.elements.append(.init(kind: .spring, x: Anim.n(wall), y: "3.0", x2: "(\(centre)) - 0.4", y2: "3.0", color: "white"))

        // The graph of x against t over two periods, drawn as the block moves.
        let frame = PremadeFrame(xLow: 0, xHigh: 2 * motion.period, yLow: -1.3 * motion.amplitude, yHigh: 1.3 * motion.amplitude,
                                 left: 5.7, right: 8.7, bottom: 2.0, top: 4.4)
        // The curve ends at the right edge, so "t (s)" stands past the arrow's tip, clear of it.
        canvas.axes(frame, xName: "t (s)", yName: "x (m)", ticks: false, xNameBeyond: true)
        canvas.reserveStrokes(along: (0...120).map { step in
            let time = 2 * motion.period * Double(step) / 120
            return Point2D(x: frame.x(time), y: frame.y(motion.amplitude * cos(2 * Double.pi * time / motion.period)))
        })
        canvas.axisTicks(frame)
        let head = "\(Anim.n(2 * motion.period))*\(Anim.clamp01("(\(osc)/\(Anim.n(2 * screenPeriod)))"))"
        let wave = "\(Anim.n(motion.amplitude))*cos(2*pi*s/\(Anim.n(motion.period)))"
        canvas.curve(x: frame.xText("s"), y: frame.yText(wave), from: "0", to: head, color: "accent", visible: Anim.after(release))
        let headWave = "\(Anim.n(motion.amplitude))*cos(2*pi*(\(head))/\(Anim.n(motion.period)))"
        canvas.elements.append(.init(kind: .point, x: frame.xText(head), y: frame.yText(headWave), color: "white", visible: Anim.after(release)))
        canvas.line(frame.xText(head), frame.axisY, frame.xText(head), frame.yText(headWave), color: "muted", dashed: true, visible: Anim.after(release))
        // One period is marked once the block has been round once.
        let periodMarked = Anim.after(release + screenPeriod)
        let bracketY = frame.y(-1.15 * motion.amplitude)
        canvas.arrow(frame.x(0), bracketY, frame.x(motion.period), bracketY, color: "second", visible: periodMarked)
        canvas.label("T = \(n(motion.period)) s", frame.x(motion.period / 2), bracketY - 0.28, anchor: "center", color: "second", visible: periodMarked)
        canvas.recordSteps([0, Teach.start(0) + 0.95, pull + 0.95, oscillationEnd + 0.1, oscillationEnd + 0.6])
        let parameters = [
            Self.slider("m", label: "m (kg)", value: motion.mass, min: min(0.1, motion.mass), max: max(5, motion.mass)),
            Self.slider("k", label: "k (N/m)", value: motion.stiffness, min: min(5, motion.stiffness), max: max(200, motion.stiffness)),
            Self.slider("A", label: "A (m)", value: motion.amplitude, min: min(0.05, motion.amplitude), max: max(0.5, motion.amplitude)),
        ]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: oscillationEnd + 1.2), parameters: parameters)
    }
}

// MARK: - Resistors in series or in parallel

extension PremadeFigure {
    struct ResistorNetwork: Equatable {
        var parallel: Bool
        var emf: Double
        var resistances: [Double]

        var equivalent: Double {
            parallel ? 1 / resistances.reduce(0) { $0 + 1 / $1 } : resistances.reduce(0, +)
        }
        /// The current the source delivers.
        var current: Double { emf / equivalent }
        /// The current in each resistor: the same in series, ε/Rᵢ in parallel.
        var branchCurrents: [Double] { parallel ? resistances.map { emf / $0 } : resistances.map { _ in current } }
        /// The voltage across each resistor: the same ε in parallel, I·Rᵢ in series.
        var voltages: [Double] { parallel ? resistances.map { _ in emf } : resistances.map { current * $0 } }
    }

    func resistorNetwork() -> ResistorNetwork? {
        let kind = textParam("kind") ?? "series"
        let emf = numberParam("V") ?? numberParam("emf") ?? 12
        guard kind == "series" || kind == "parallel", (0.001...1e4).contains(emf) else { return nil }
        var resistances: [Double] = []
        if let first = numberParam("R1"), let second = numberParam("R2") {
            resistances = [first, second] + (numberParam("R3").map { [$0] } ?? [])
        } else if let list = numbersParam("R") {
            // A slider moves one resistor at a time: it overrides the list.
            resistances = list.enumerated().map { numberParam("R\($0.offset + 1)") ?? $0.element }
        } else {
            return nil
        }
        guard (2...3).contains(resistances.count), resistances.allSatisfy({ (0.01...1e6).contains($0) }) else { return nil }
        return ResistorNetwork(parallel: kind == "parallel", emf: emf, resistances: resistances)
    }

    func compileResistorNetwork(title: String, language: String) -> Illustration? {
        guard let network = resistorNetwork() else { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        let count = network.resistances.count
        let names = (1...count).map { "R" + Self.subscripted($0) }
        let steps = 4
        let drawn = Teach.start(1), solved = Teach.start(2), shown = Teach.start(3)
        let currents = network.branchCurrents, voltages = network.voltages

        // Words first.
        if network.parallel {
            let reciprocal = network.resistances.map { "1/\(n($0))" }.joined(separator: " + ")
            canvas.caption("1/Req = \(names.map { "1/\($0)" }.joined(separator: " + ")) = \(reciprocal)  ⇒  Req = \(n(network.equivalent)) Ω",
                           row: 0, color: "white", visible: Anim.after(solved))
            let sum = currents.map { n($0) }.joined(separator: " + ")
            canvas.caption("I = ε/Req = \(n(network.current)) A = " + (0..<count).map { "I" + Self.subscripted($0 + 1) }.joined(separator: " + ") + " = \(sum) A",
                           row: 1, color: "accent", visible: Anim.after(shown))
        } else {
            canvas.caption("Req = \(names.joined(separator: " + ")) = \(network.resistances.map { n($0) }.joined(separator: " + ")) = \(n(network.equivalent)) Ω",
                           row: 0, color: "white", visible: Anim.after(solved))
            canvas.caption("I = ε/Req = \(n(network.emf))/\(n(network.equivalent)) = \(n(network.current)) A  ·  ΣU = \(n(voltages.reduce(0, +))) V = ε",
                           row: 1, color: "accent", visible: Anim.after(shown))
        }

        // The loop: the source on the left, wires round, the resistors in their place.
        let top = 4.2, bottom = 1.8, left = 1.4, right = 8.6
        let flowing = { (value: Double) in "\(Anim.n(value))*\(Anim.ramp(shown, shown + 0.3))" }
        func wire(_ x: Double, _ y: Double, _ x2: Double, _ y2: Double, current: Double, visible: String? = nil) {
            canvas.elements.append(.init(kind: .line, x: Anim.n(x), y: Anim.n(y), x2: Anim.n(x2), y2: Anim.n(y2), current: flowing(current),
                                         visible: visible ?? Anim.after(Teach.start(0))))
        }
        func part(_ name: String, _ x: Double, _ y: Double, _ x2: Double, _ y2: Double, current: Double, visible: String? = nil) {
            canvas.elements.append(.init(kind: .component, x: Anim.n(x), y: Anim.n(y), x2: Anim.n(x2), y2: Anim.n(y2), color: nil,
                                         component: name, current: flowing(current), visible: visible))
        }
        // The wires and the source come first; where a resistor will go, a plain wire stands until it is drawn.
        let first = Teach.start(0)
        let wired = Anim.after(first)
        let beforeResistors = Anim.window(first, drawn)
        part("battery", left, bottom, left, top, current: network.current, visible: wired)
        canvas.label("ε = \(n(network.emf)) V", left - 0.15, 3.0, anchor: "trailing", color: "white", visible: wired)
        if network.parallel {
            let xs = count == 2 ? [4.4, 6.8] : [3.6, 5.5, 7.4]
            // What each stretch of the rails carries: everything, then what the branches before it did not take.
            var carried = network.current
            var previousX = left
            for (index, x) in xs.enumerated() {
                wire(previousX, top, x, top, current: carried)
                wire(x, bottom, previousX, bottom, current: carried)
                carried -= currents[index]
                previousX = x
            }
            for (index, x) in xs.enumerated() {
                wire(x, top, x, bottom, current: currents[index], visible: beforeResistors)
                part("resistor", x, top, x, bottom, current: currents[index], visible: Anim.after(drawn))
                canvas.dot(x, top, color: "white", visible: wired)
                canvas.dot(x, bottom, color: "white", visible: wired)
                canvas.label("\(names[index]) = \(n(network.resistances[index])) Ω", x - 0.35, 3.45, anchor: "trailing", color: "white", visible: Anim.after(drawn))
                canvas.label("I\(Self.subscripted(index + 1)) = \(n(currents[index])) A", x - 0.35, 2.75, anchor: "trailing", color: "accent", visible: Anim.after(shown))
            }
        } else {
            let length = 1.4
            let gap = (right - left - Double(count) * length) / Double(count + 1)
            var x = left
            for index in 0..<count {
                let start = left + gap * Double(index + 1) + length * Double(index), end = start + length
                wire(x, top, start, top, current: network.current)
                wire(start, top, end, top, current: network.current, visible: beforeResistors)
                part("resistor", start, top, end, top, current: network.current, visible: Anim.after(drawn))
                canvas.label("\(names[index]) = \(n(network.resistances[index])) Ω", (start + end) / 2, top + 0.55, anchor: "center", color: "white", visible: Anim.after(drawn))
                canvas.label("U\(Self.subscripted(index + 1)) = \(n(voltages[index])) V", (start + end) / 2, top - 0.55, anchor: "center", color: "accent", visible: Anim.after(shown))
                x = end
            }
            wire(x, top, right, top, current: network.current)
            wire(right, top, right, bottom, current: network.current)
            wire(right, bottom, left, bottom, current: network.current)
            canvas.label("I = \(n(network.current)) A", right - 0.15, 3.0, anchor: "trailing", color: "accent", visible: Anim.after(shown))
        }
        canvas.recordSteps(Teach.boundaries(steps: steps))
        var parameters = [Self.slider("V", label: "ε (V)", value: network.emf, min: min(1, network.emf), max: max(24, network.emf))]
        for (index, value) in network.resistances.enumerated() {
            parameters.append(Self.slider("R\(index + 1)", label: "R\(Self.subscripted(index + 1)) (Ω)", value: value, min: min(5, value), max: max(60, value)))
        }
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 1.0), parameters: parameters)
    }
}

// MARK: - Pulleys: Atwood's machine and a block pulled over a table

extension PremadeFigure {
    struct PulleySystem: Equatable {
        /// False: two masses hang over a pulley. True: m₁ on a smooth table pulled by the hanging m₂.
        var onTable: Bool
        var m1: Double
        var m2: Double
        var g: Double

        /// The size of the acceleration. For the hanging pair the heavier mass goes down.
        var acceleration: Double {
            onTable ? m2 * g / (m1 + m2) : abs(m2 - m1) * g / (m1 + m2)
        }
        /// The tension in the string, from Newton's second law on either mass.
        var tension: Double {
            onTable ? m1 * m2 * g / (m1 + m2) : 2 * m1 * m2 * g / (m1 + m2)
        }
        /// +1 when m₂ goes down, −1 when m₁ does, 0 when nothing moves.
        var direction: Double {
            if onTable { return 1 }
            return m2 > m1 ? 1 : (m1 > m2 ? -1 : 0)
        }
    }

    func pulleySystem() -> PulleySystem? {
        let kind = textParam("kind") ?? "atwood"
        guard kind == "atwood" || kind == "table", let m1 = numberParam("m1"), let m2 = numberParam("m2") else { return nil }
        let g = numberParam("g") ?? 9.8
        guard (0.01...1e3).contains(m1), (0.01...1e3).contains(m2), g > 0, g <= 30 else { return nil }
        return PulleySystem(onTable: kind == "table", m1: m1, m2: m2, g: g)
    }

    func compilePulley(title: String, language: String) -> Illustration? {
        guard let system = pulleySystem() else { return nil }
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        let steps = system.acceleration > 1e-9 ? 4 : 3
        let motion = Teach.start(2), travel = 3.5
        let after = Anim.ramp(motion, motion + travel)
        let drop = system.onTable ? 0.9 : 0.75
        // Constant acceleration from rest: the distance grows with the square of the time.
        let distance = "\(Anim.n(drop))*\(after)*\(after)"
        let sign = system.direction

        // Words first.
        canvas.label("m₁ = \(n(system.m1)) kg  ·  m₂ = \(n(system.m2)) kg", 0.5, 4.9, anchor: "leading", color: "muted")
        if system.onTable {
            canvas.caption("m₂g − T = m₂a  e  T = m₁a  ⇒  a = m₂g/(m₁ + m₂) = \(n(system.acceleration)) m/s²", row: 0, color: "white", visible: Anim.after(motion))
            canvas.caption("T = m₁m₂g/(m₁ + m₂) = \(n(system.tension)) N", row: 1, color: "accent", visible: Anim.after(Teach.start(1)))
        } else {
            let line = system.acceleration > 1e-9
                ? "a = (m₂ − m₁)g/(m₁ + m₂) = \(n(system.acceleration)) m/s²"
                : canvas.say("m₁ = m₂: a = 0, o sistema fica em equilíbrio", "m₁ = m₂: a = 0, the system stays in balance")
            canvas.caption(line, row: 0, color: "white", visible: Anim.after(motion))
            canvas.caption("T = 2m₁m₂g/(m₁ + m₂) = \(n(system.tension)) N", row: 1, color: "accent", visible: Anim.after(Teach.start(1)))
        }

        // Arrows share one scale, so that P and T can be compared; the heavier pull wins.
        let strongest = max(system.m1 * system.g, system.m2 * system.g, system.tension)
        let unit = (system.onTable ? 0.55 : 0.6) / strongest
        let shown1 = Anim.after(Teach.start(0)), forces = Anim.after(Teach.start(1))
        func box(centreX: String, top: String, width: Double, height: Double, name: String, color: String) {
            canvas.elements.append(.init(kind: .rect, x: "(\(centreX)) - \(Anim.n(width / 2))", y: "(\(top)) - \(Anim.n(height))", w: Anim.n(width), h: Anim.n(height),
                                         text: name, color: color, visible: shown1))
        }
        func vertical(_ x: String, from y: String, to y2: String, color: String, dashed: Bool = false, visible: String? = nil) {
            canvas.elements.append(.init(kind: .line, x: x, y: y, x2: x, y2: y2, color: color, dashed: dashed ? true : nil, visible: visible ?? shown1))
        }
        if !system.onTable {
            let pulley = Point2D(x: 5.0, y: 4.5), radius = 0.35
            let width1 = min(0.6, 0.3 + 0.04 * system.m1), width2 = min(0.6, 0.3 + 0.04 * system.m2)
            let height1 = min(0.7, 0.35 + 0.06 * system.m1), height2 = min(0.7, 0.35 + 0.06 * system.m2)
            let left = pulley.x - radius, right = pulley.x + radius
            canvas.line(4.3, 4.95, 5.7, 4.95, color: "muted", visible: shown1)
            canvas.line(pulley.x, 4.95, pulley.x, pulley.y, color: "muted", visible: shown1)
            canvas.ring(pulley.x, pulley.y, radius: radius, color: "white", visible: shown1)
            canvas.dot(pulley.x, pulley.y, color: "white", visible: shown1)
            let start = 3.2
            // m₂ goes down by `distance` when it is the heavier, m₁ goes up by as much, and the other way round.
            let top1 = "\(Anim.n(start)) + \(Anim.lit(sign))*(\(distance))", top2 = "\(Anim.n(start)) - \(Anim.lit(sign))*(\(distance))"
            vertical(Anim.n(left), from: Anim.n(pulley.y), to: top1, color: "white")
            vertical(Anim.n(right), from: Anim.n(pulley.y), to: top2, color: "white")
            box(centreX: Anim.n(left), top: top1, width: width1, height: height1, name: "m₁", color: "accent")
            box(centreX: Anim.n(right), top: top2, width: width2, height: height2, name: "m₂", color: "second")
            // Forces on each mass, from its centre: T up, its weight down.
            for (index, (x, top, height, mass, color)) in [(left, top1, height1, system.m1, "accent"), (right, top2, height2, system.m2, "second")].enumerated() {
                let centre = "(\(top)) - \(Anim.n(height / 2))"
                let outward = index == 0 ? -1.0 : 1.0
                let anchor = index == 0 ? "trailing" : "leading"
                let sub = Self.subscripted(index + 1)
                canvas.arrow(Anim.n(x), centre, Anim.n(x), "(\(centre)) + \(Anim.n(unit * system.tension))", color: "white", visible: forces)
                canvas.arrow(Anim.n(x), centre, Anim.n(x), "(\(centre)) - \(Anim.n(unit * mass * system.g))", color: color, visible: forces)
                canvas.movingLabel("T", "\(Anim.n(x + outward * 0.15))", "(\(centre)) + \(Anim.n(unit * system.tension + 0.15))", anchor: anchor, color: "white", visible: forces)
                canvas.movingLabel("P\(sub)", "\(Anim.n(x + outward * 0.15))", "(\(centre)) - \(Anim.n(unit * mass * system.g + 0.15))", anchor: anchor, color: color, visible: forces)
            }
        } else {
            let tableTop = 3.4
            let blockWidth = min(0.75, 0.35 + 0.05 * system.m1), blockHeight = min(0.6, 0.3 + 0.05 * system.m1)
            let hangWidth = min(0.7, 0.35 + 0.05 * system.m2), hangHeight = min(0.6, 0.3 + 0.05 * system.m2)
            let ropeY = tableTop + blockHeight / 2
            let pulley = Point2D(x: 6.1, y: ropeY - 0.3)
            canvas.line(0.9, tableTop, 6.1, tableTop, color: "muted", visible: shown1)
            canvas.line(1.1, tableTop, 1.1, 1.7, color: "muted", visible: shown1)
            canvas.line(5.8, tableTop, 5.8, 1.7, color: "muted", visible: shown1)
            canvas.ring(pulley.x, pulley.y, radius: 0.3, color: "white", visible: shown1)
            canvas.dot(pulley.x, pulley.y, color: "white", visible: shown1)
            let blockCentre = "3.3 + \(distance)"
            let hangTop = "\(Anim.n(pulley.y - 0.4)) - (\(distance))"
            canvas.elements.append(.init(kind: .line, x: "(\(blockCentre)) + \(Anim.n(blockWidth / 2))", y: Anim.n(ropeY), x2: Anim.n(pulley.x), y2: Anim.n(ropeY),
                                         color: "white", visible: shown1))
            vertical(Anim.n(pulley.x + 0.3), from: Anim.n(pulley.y), to: hangTop, color: "white")
            box(centreX: blockCentre, top: Anim.n(tableTop + blockHeight), width: blockWidth, height: blockHeight, name: "m₁", color: "accent")
            box(centreX: Anim.n(pulley.x + 0.3), top: hangTop, width: hangWidth, height: hangHeight, name: "m₂", color: "second")
            // The block feels T alone along the table (its weight and the table cancel); the hanging mass feels T and P₂.
            let blockMid = Anim.n(tableTop + blockHeight / 2)
            canvas.arrow(blockCentre, blockMid, "(\(blockCentre)) + \(Anim.n(unit * system.tension))", blockMid, color: "white", visible: forces)
            canvas.movingLabel("T", "(\(blockCentre)) + \(Anim.n(unit * system.tension + 0.2))", "\(Anim.n(tableTop + blockHeight / 2 + 0.3))", anchor: "leading", color: "white", visible: forces)
            let hangCentre = "(\(hangTop)) - \(Anim.n(hangHeight / 2))"
            let hangX = Anim.n(pulley.x + 0.3)
            canvas.arrow(hangX, hangCentre, hangX, "(\(hangCentre)) + \(Anim.n(unit * system.tension))", color: "white", visible: forces)
            canvas.arrow(hangX, hangCentre, hangX, "(\(hangCentre)) - \(Anim.n(unit * system.m2 * system.g))", color: "second", visible: forces)
            canvas.movingLabel("T", "\(Anim.n(pulley.x + 0.45))", "(\(hangCentre)) + \(Anim.n(unit * system.tension + 0.15))", anchor: "leading", color: "white", visible: forces)
            canvas.movingLabel("P₂", "\(Anim.n(pulley.x + 0.45))", "(\(hangCentre)) - \(Anim.n(unit * system.m2 * system.g + 0.15))", anchor: "leading", color: "second", visible: forces)
        }
        var boundaries = [0, Teach.start(0) + 0.95, Teach.start(1) + 0.95, motion + 0.2]
        if steps == 4 { boundaries.append(motion + travel + 0.05) }
        canvas.recordSteps(boundaries)
        let parameters = [
            Self.slider("m1", label: "m₁ (kg)", value: system.m1, min: min(0.5, system.m1), max: max(8, system.m1)),
            Self.slider("m2", label: "m₂ (kg)", value: system.m2, min: min(0.5, system.m2), max: max(8, system.m2)),
        ]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: motion + travel + 1.0), parameters: parameters)
    }
}
