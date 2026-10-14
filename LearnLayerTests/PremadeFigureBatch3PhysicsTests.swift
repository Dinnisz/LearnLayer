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
}
