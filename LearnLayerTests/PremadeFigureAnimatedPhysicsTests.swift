import Foundation
import Testing
@testable import LearnLayer

@Suite struct PremadeFigureAnimatedPhysicsTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }

    @Test func kinematicFormulas() {
        #expect(PremadeFigure.kinematicPosition(x0: 2, v0: 3, a: -1, t: 4) == 2 + 12 - 8)
        #expect(PremadeFigure.kinematicVelocity(v0: 3, a: -1, t: 4) == -1)
    }

    @Test func verticalThrowApexAndFlight() {
        let v0 = 12, g = 9.8
        let apex = PremadeFigure.verticalThrowApexTime(v0: Double(v0), g: g)
        #expect(abs(apex - Double(v0) / g) < 1e-12)
        #expect(abs(PremadeFigure.verticalThrowHeight(v0: Double(v0), g: g, t: apex) - Double(v0) * Double(v0) / (2 * g)) < 1e-9)
        #expect(abs(PremadeFigure.verticalThrowVelocity(v0: Double(v0), g: g, t: apex)) < 1e-9)
        #expect(abs(PremadeFigure.verticalThrowFlightTime(v0: Double(v0), g: g) - 2 * apex) < 1e-12)
    }

    @Test func inclineAccelerationAndStaticCase() {
        let moving = PremadeFigure.inclineAcceleration(angleDegrees: 30, mu: 0.2)
        let expected = 9.8 * (sin(30 * Double.pi / 180) - 0.2 * cos(30 * Double.pi / 180))
        #expect(abs(moving - expected) < 1e-9)
        #expect(moving > 0)
        let stuck = PremadeFigure.inclineAcceleration(angleDegrees: 18, mu: 0.75)
        #expect(stuck <= 0)
    }

    @Test @MainActor func motionSceneCarMatchesKinematics() throws {
        let json = #"{"x0": 0, "v0": 3, "a": 1.2, "tMax": 4}"#
        let scene = try #require(AnimatedFigureCheck.scene(figure("motionScene", json)))
        #expect((scene.stepPlayback?.stepCount ?? 0) >= 3)
        let labels = AnimatedFigureCheck.finalLabels(scene)
        let a = 1.2
        #expect(labels.contains(PremadeFigure.motionRegimeCaption(acceleration: a, portuguese: true)))
        let compiled = CompiledIllustration(scene)
        let x0 = 0.0, v0 = 3.0, tMax = 4.0
        let xEnd = PremadeFigure.kinematicPosition(x0: x0, v0: v0, a: a, t: tMax)
        var xLow = min(x0, xEnd) - 0.4
        var xHigh = max(x0, xEnd) + 0.4
        if xHigh - xLow < 1 { xLow -= 0.5; xHigh += 0.5 }
        let span = xHigh - xLow
        let playStart = 1.0, playEnd = 8.5
        let t = 5.0
        let tau = PremadeFigure.easedSimTime(t: t, tMax: tMax, from: playStart, to: playEnd)
        let xPhys = PremadeFigure.kinematicPosition(x0: x0, v0: v0, a: a, t: tau)
        let expectedCar = 0.75 + (xPhys - xLow) / span * 4.0
        let car = try #require(scene.elements.first { $0.kind == .rect && $0.color == "accent" })
        let values = AnimatedFigureCheck.values(at: t)
        let left = try #require(compiled.value(car.x, values))
        let center = left + 0.22
        #expect(abs(center - expectedCar) < 0.08)
    }

    @Test @MainActor func physicsScenesCompileWithPortugueseLabels() throws {
        for (type, json, snippet) in [
            ("motionScene", #"{"x0": 0, "v0": 2, "a": 0, "tMax": 3}"#, "Movimento"),
            ("verticalThrow", #"{"v0": 10}"#, "Lançamento"),
            ("inclinedBlock", #"{"angle": 25, "mu": 0.15}"#, "Plano inclinado"),
        ] {
            let scene = try #require(AnimatedFigureCheck.scene(figure(type, json)))
            #expect(CompiledIllustration(scene).isDrawable)
            #expect(AnimatedFigureCheck.finalLabels(scene).contains(where: { $0.contains(snippet) }), Comment(rawValue: type))
            #expect((scene.duration ?? 0) > 0)
        }
        #expect(PremadeFigure.sample("motionScene", #"{"v0": 200, "a": 0}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("verticalThrow", #"{"v0": -1}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("inclinedBlock", #"{"angle": 95, "mu": 0.2}"#).compile(title: "t", language: "English") == nil)
    }
}
