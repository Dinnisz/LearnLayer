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
