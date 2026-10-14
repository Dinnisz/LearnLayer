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

    /// x of the dashed time cursors at 41 moments of one loop, and of the curves that end the plots.
    @MainActor private func cursorXs(_ scene: Illustration) -> [Double] {
        let compiled = CompiledIllustration(scene)
        let duration = scene.duration ?? 0
        let cursors = scene.elements.filter { $0.kind == .line && $0.color == "muted" && $0.dashed == true }
        return (0...40).flatMap { step in
            cursors.compactMap { compiled.value($0.x, AnimatedFigureCheck.values(at: duration * Double(step) / 40)) }
        }
    }

    @Test @MainActor func motionSceneCarMatchesKinematics() throws {
        let json = #"{"x0": 0, "v0": 3, "a": 1.2, "tMax": 4}"#
        let scene = try #require(AnimatedFigureCheck.scene(figure("motionScene", json)))
        #expect((scene.stepPlayback?.stepCount ?? 0) >= 3)
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("MRUA"))
        let compiled = CompiledIllustration(scene)
        let x0 = 0.0, v0 = 3.0, a = 1.2, tMax = 4.0
        let (xLow, xHigh) = PremadeFigure.motionRange(x0: x0, v0: v0, a: a, tMax: tMax)
        let layout = PremadeFigure.MotionLayout.self
        let t = 8.0
        let tau = PremadeFigure.easedSimTime(t: t, tMax: tMax, from: layout.playStart, to: layout.playEnd)
        let xPhys = PremadeFigure.kinematicPosition(x0: x0, v0: v0, a: a, t: tau)
        let expectedCar = layout.carLeft + (xPhys - xLow) / (xHigh - xLow) * layout.carSpan
        // The rear wheel is the first white circle (the mascot's ring is muted): it sits PremadeFigure.CarArt.wheelXs[0] behind the car's centre.
        let wheel = try #require(scene.elements.first { $0.kind == .circle && $0.color == "white" })
        let wheelX = try #require(compiled.value(wheel.x, AnimatedFigureCheck.values(at: t)))
        #expect(abs(wheelX - (expectedCar + PremadeFigure.CarArt.wheelXs[0])) < 1e-3)
        // The first spoke turns by the distance driven over the wheel radius, clockwise.
        let spoke = try #require(scene.elements.first { $0.kind == .line && $0.x == wheel.x })
        let values = AnimatedFigureCheck.values(at: t)
        let hub = (x: try #require(compiled.value(spoke.x, values)), y: try #require(compiled.value(spoke.y, values)))
        let tip = (x: try #require(compiled.value(spoke.x2, values)), y: try #require(compiled.value(spoke.y2, values)))
        let driven = (xPhys - x0) / (xHigh - xLow) * layout.carSpan
        let expectedTurn = -driven / PremadeFigure.CarArt.wheelRadius
        let turn = atan2(tip.y - hub.y, tip.x - hub.x)
        #expect(abs(cos(turn) - cos(expectedTurn)) < 1e-3 && abs(sin(turn) - sin(expectedTurn)) < 1e-3)
        // Wheels are round: two tyres (each with a rim) and spokes that turn as the car drives.
        #expect(scene.elements.filter { $0.kind == .circle && $0.color == "white" }.count == 2)
        // The time cursors never leave the graphs, even after the clock stops at tMax.
        for x in cursorXs(scene) { #expect(x >= 5.25 - 1e-3 && x <= 9.35 + 1e-3) }
    }

    @Test @MainActor func motionRangeHoldsTheTurningPoint() {
        // Braking from 4 m/s at -2 m/s²: x peaks at 4 m before coming back to 0 at t = 4.
        let range = PremadeFigure.motionRange(x0: 0, v0: 4, a: -2, tMax: 4)
        #expect(range.high >= 4 + 0.39)
        #expect(range.low <= -0.39)
    }

    @Test @MainActor func throwGraphsAreDrawnWholeAndTheBallStaysAboveTheGround() throws {
        let scene = try #require(AnimatedFigureCheck.scene(figure("verticalThrow", #"{"v0": 12, "g": 9.8}"#)))
        let late = 0.95 * (scene.duration ?? 0)
        let plots = scene.elements.filter { element in
            element.kind == .curve && element.color == "white"
                && (AnimatedFigureCheck.curvePoints(element, scene, at: late).map(\.x).min() ?? 0) > 5.1
        }
        #expect(plots.count == 2)
        for plot in plots {
            let points = AnimatedFigureCheck.curvePoints(plot, scene, at: late)
            #expect((points.map(\.x).max() ?? 0) > 9.3)
        }
        for x in cursorXs(scene) { #expect(x >= 5.25 - 1e-3 && x <= 9.35 + 1e-3) }
        let compiled = CompiledIllustration(scene)
        let ball = try #require(scene.elements.first { $0.kind == .circle && $0.color == "accent" })
        let duration = scene.duration ?? 0
        for step in 0...40 {
            let y = try #require(compiled.value(ball.y, AnimatedFigureCheck.values(at: duration * Double(step) / 40)))
            #expect(y >= PremadeFigure.ThrowLayout.ground + PremadeFigure.ThrowLayout.radius - 1e-3)
            #expect(y <= 5.1)
        }
    }

    @Test @MainActor func blockSitsOnTheInclineWithItsBaseFlush() throws {
        for (angle, mu) in [(30.0, 0.2), (18.0, 0.75)] {
            let scene = try #require(AnimatedFigureCheck.scene(figure("inclinedBlock", "{\"angle\": \(angle), \"mu\": \(mu)}")))
            let body = try #require(scene.elements.first { $0.kind == .shape && $0.color == "accent" })
            let (ax, ay, length) = PremadeFigure.inclineLayout(angle: angle)
            let rad = angle * Double.pi / 180
            let duration = scene.duration ?? 0
            for time in [0.5 * duration, 0.95 * duration] {
                let points = AnimatedFigureCheck.curvePoints(body, scene, at: time, samples: 120)
                // Distance above the slope and position along it.
                let above = points.map { -($0.x - ax) * sin(rad) + ($0.y - ay) * cos(rad) }
                let along = points.map { ($0.x - ax) * cos(rad) + ($0.y - ay) * sin(rad) }
                #expect((above.min() ?? -1) > -0.01, "block sinks into the slope at t = \(time)")
                #expect((above.min() ?? 1) < 0.02, "block floats above the slope at t = \(time)")
                #expect((along.min() ?? -1) > -0.01 && (along.max() ?? length + 1) < length + 0.01)
            }
        }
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
