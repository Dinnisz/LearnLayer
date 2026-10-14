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
