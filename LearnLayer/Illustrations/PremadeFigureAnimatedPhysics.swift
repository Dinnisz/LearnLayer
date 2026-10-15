//
//  PremadeFigureAnimatedPhysics.swift
//  LearnLayer
//

import Foundation

// MARK: - Shared kinematics (tests and compilers)

extension PremadeFigure {
    static func kinematicPosition(x0: Double, v0: Double, a: Double, t: Double) -> Double {
        x0 + v0 * t + 0.5 * a * t * t
    }

    static func kinematicVelocity(v0: Double, a: Double, t: Double) -> Double {
        v0 + a * t
    }

    static func verticalThrowApexTime(v0: Double, g: Double) -> Double {
        guard v0 > 0, g > 0 else { return 0 }
        return v0 / g
    }

    static func verticalThrowFlightTime(v0: Double, g: Double) -> Double {
        guard v0 > 0, g > 0 else { return 0 }
        return 2 * v0 / g
    }

    static func verticalThrowHeight(v0: Double, g: Double, t: Double) -> Double {
        v0 * t - 0.5 * g * t * t
    }

    static func verticalThrowVelocity(v0: Double, g: Double, t: Double) -> Double {
        v0 - g * t
    }

    static func inclineAcceleration(angleDegrees: Double, mu: Double, g: Double = 9.8) -> Double {
        let rad = angleDegrees * Double.pi / 180
        return g * (sin(rad) - mu * cos(rad))
    }

    /// Eased simulation clock used by physics scenes (matches `Anim.simTime` / `smoothRamp`).
    static func easedSimTime(t: Double, tMax: Double, from: Double, to: Double) -> Double {
        let u = max(0, min(1, (t - from) / max(to - from, 0.001)))
        let smooth = u * u * (3 - 2 * u)
        return tMax * smooth
    }

    /// MRU vs MRUA caption text (Portuguese or English), shared by the scene and tests.
    static func motionRegimeCaption(acceleration: Double, portuguese: Bool) -> String {
        abs(acceleration) < 1e-6
            ? (portuguese ? "MRU" : "uniform motion")
            : (portuguese ? "MRUA" : "uniformly accelerated motion")
    }

    /// Params with none of the scene's own keys (a typo, a wrong figure type) are not a request for the defaults.
    private func hasAnyNumber(_ keys: [String]) -> Bool { keys.contains { numberParam($0) != nil } }

    private func physicsMotionParams() -> (x0: Double, v0: Double, a: Double, tMax: Double)? {
        guard hasAnyNumber(["x0", "v0", "a", "tMax"]) else { return nil }
        let x0 = numberParam("x0") ?? 0
        let v0 = numberParam("v0") ?? 2
        let a = numberParam("a") ?? 0
        let tMax = numberParam("tMax") ?? 4
        guard tMax > 0.2, tMax <= 12, abs(a) <= 40, abs(v0) <= 60 else { return nil }
        return (x0, v0, a, tMax)
    }

    func compileMotionScene(title: String, language: String) -> Illustration? {
        guard let (x0, v0, a, tMax) = physicsMotionParams() else { return nil }
        let xEnd = Self.kinematicPosition(x0: x0, v0: v0, a: a, t: tMax)
        // With v0 and a of opposite sign the car turns round inside [0, tMax]; the turning point is the extreme.
        let turn = abs(a) > 1e-9 ? -v0 / a : -1
        let xTurn = turn > 0 && turn < tMax ? Self.kinematicPosition(x0: x0, v0: v0, a: a, t: turn) : x0
        var xLow = min(x0, xEnd, xTurn) - 0.4
        var xHigh = max(x0, xEnd, xTurn) + 0.4
        if xHigh - xLow < 1 { xLow -= 0.5; xHigh += 0.5 }
        let vMin = min(Self.kinematicVelocity(v0: v0, a: a, t: 0), Self.kinematicVelocity(v0: v0, a: a, t: tMax))
        let vMax = max(Self.kinematicVelocity(v0: v0, a: a, t: 0), Self.kinematicVelocity(v0: v0, a: a, t: tMax))
        var vLow = min(vMin, a) - 0.5
        var vHigh = max(vMax, a) + 0.5
        if vHigh - vLow < 1 { vLow -= 0.5; vHigh += 0.5 }

        let playStart = 1.0, playEnd = 8.5
        let tau = Anim.simTime(tMax: tMax, from: playStart, to: playEnd)
        let xPhys = "\(Anim.lit(x0))+\(Anim.lit(v0))*(\(tau))+\(Anim.lit(0.5 * a))*(\(tau))*(\(tau))"
        let span = max(xHigh - xLow, 1e-6)
        let carX = "\(Anim.lit(0.75)) + ((\(xPhys)) - \(Anim.lit(xLow)))/\(Anim.lit(span))*4.0"
        let roadY = 2.0

        var canvas = FigureCanvas(language: language)
        canvas.caption(canvas.say("Movimento retilíneo", "Straight-line motion"), row: 0, color: "white", visible: Anim.after(0.2))
        canvas.line(0.55, roadY, 4.95, roadY, color: "muted")
        canvas.line(0.55, roadY + 0.08, 4.95, roadY + 0.08, color: "muted", dashed: true)
        canvas.label(canvas.say("estrada", "road"), 2.75, roadY - 0.35, color: "muted")
        canvas.box("\(carX)-0.22", roadY - 0.11, width: 0.44, height: 0.22, color: "accent")
        canvas.movingLabel(canvas.say("carro", "car"), carX, "\(Anim.lit(roadY + 0.35))", color: "accent")

        let frameXT = PremadeFrame(xLow: 0, xHigh: tMax, yLow: xLow, yHigh: xHigh, left: 5.15, right: 9.45, bottom: 4.05, top: 5.05)
        let frameVT = PremadeFrame(xLow: 0, xHigh: tMax, yLow: vLow, yHigh: vHigh, left: 5.15, right: 9.45, bottom: 2.55, top: 3.55)
        let frameAT = PremadeFrame(xLow: 0, xHigh: tMax, yLow: min(a - 1, -1), yHigh: max(a + 1, 1), left: 5.15, right: 9.45, bottom: 1.05, top: 2.05)

        for (frame, name, fn) in [
            (frameXT, canvas.say("x(t)", "x(t)"), PlottedFunction("\(x0)+\(v0)*x+\(0.5 * a)*x^2")),
            (frameVT, canvas.say("v(t)", "v(t)"), PlottedFunction("\(v0)+\(a)*x")),
        ] {
            guard let fn else { return nil }
            canvas.axes(frame, xName: "t", yName: name, ticks: false)
            canvas.plot(fn, in: frame, from: 0, to: tMax, color: "white", start: playStart, end: playEnd)
            canvas.line(frame.xText(tau), frame.bottom, frame.xText(tau), frame.top, color: "second", dashed: true)
        }
        canvas.axes(frameAT, xName: "t", yName: canvas.say("a", "a"), ticks: false)
        canvas.line(frameAT.x(0), frameAT.y(a), frameAT.x(tMax), frameAT.y(a), color: "white",
                    visible: Anim.after(playStart))
        canvas.line(frameAT.xText(tau), frameAT.bottom, frameAT.xText(tau), frameAT.top, color: "second", dashed: true)

        let mode = Self.motionRegimeCaption(acceleration: a, portuguese: canvas.portuguese)
        if !canvas.labelBeside(mode, 2.75, 1.25, color: "white", visible: Anim.after(0.4)) {
            canvas.caption(mode, row: 1, color: "white", visible: Anim.after(0.4))
        }

        let parameters = [
            Self.slider("v0", label: "v₀", value: v0, min: -8, max: 12),
            Self.slider("a", label: "a", value: a, min: -4, max: 4),
            Self.slider("tMax", label: "t", value: tMax, min: 2, max: 10),
        ]
        canvas.recordSteps([0, playStart, playEnd, playEnd + 0.8])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: playEnd + 1.2), parameters: parameters))
    }

    private func verticalThrowParams() -> (v0: Double, g: Double)? {
        guard hasAnyNumber(["v0", "g"]) else { return nil }
        let v0 = numberParam("v0") ?? 10
        let g = numberParam("g") ?? 9.8
        guard v0 > 0, v0 <= 40, g > 0, g <= 20 else { return nil }
        return (v0, g)
    }

    func compileVerticalThrow(title: String, language: String) -> Illustration? {
        guard let (v0, g) = verticalThrowParams() else { return nil }
        let tFlight = Self.verticalThrowFlightTime(v0: v0, g: g)
        let hMax = v0 * v0 / (2 * g)
        let playStart = 1.0, playEnd = 8.0
        let tau = Anim.simTime(tMax: tFlight, from: playStart, to: playEnd)
        let height = "\(Anim.lit(v0))*(\(tau))-\(Anim.lit(0.5 * g))*(\(tau))*(\(tau))"
        let velocity = "\(Anim.lit(v0))-\(Anim.lit(g))*(\(tau))"
        let scale = 3.6 / max(hMax, 0.5)
        let ground = 1.35
        let ballX = 2.6
        let ballY = "\(Anim.lit(ground))+\(Anim.lit(scale))*(\(height))"
        let vArrowScale = 0.45 / v0

        var canvas = FigureCanvas(language: language)
        canvas.caption(canvas.say("Lançamento vertical", "Vertical throw"), row: 0, color: "white", visible: Anim.after(0.2))
        canvas.line(ballX - 0.05, ground, ballX - 0.05, 5.1, color: "muted", dashed: true)
        canvas.label(canvas.say("altura", "height"), ballX + 0.35, 4.9, anchor: "leading", color: "muted")
        canvas.dot(ballX, ballY, color: "accent")
        canvas.arrow(ballX, ballY, ballX, "\(ballY)+\(Anim.lit(vArrowScale))*(\(velocity))", color: "second",
                     visible: Anim.after(0.9))
        canvas.movingLabel("v", "\(ballX)+0.28", "\(ballY)+\(Anim.lit(0.15 * vArrowScale))*(\(velocity))", color: "second",
                           visible: Anim.after(0.9))
        canvas.arrow(ballX + 0.9, 4.6, ballX + 0.9, 3.5, color: "white", visible: Anim.after(0.5))
        canvas.label("g", ballX + 1.15, 4.05, anchor: "leading", color: "white", visible: Anim.after(0.5))

        let frameVT = PremadeFrame(xLow: 0, xHigh: tFlight, yLow: -v0 * 0.2, yHigh: v0 * 1.1,
                                   left: 5.0, right: 9.4, bottom: 1.2, top: 4.8)
        guard let vPlot = PlottedFunction("\(v0)-\(g)*x") else { return nil }
        canvas.axes(frameVT, xName: "t", yName: canvas.say("v(t)", "v(t)"))
        canvas.plot(vPlot, in: frameVT, from: 0, to: tFlight, color: "white", start: playStart, end: playEnd)
        canvas.line(frameVT.xText(tau), frameVT.bottom, frameVT.xText(tau), frameVT.top, color: "second", dashed: true)
        canvas.label(canvas.say("vértice: t = v₀/g", "apex: t = v₀/g"), 7.2, 5.35, color: "muted", visible: Anim.after(playEnd * 0.45))

        let parameters = [Self.slider("v0", label: "v₀", value: v0, min: 4, max: 24)]
        canvas.recordSteps([0, 0.8, playStart, playEnd * 0.5, playEnd, playEnd + 0.6])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: playEnd + 1), parameters: parameters))
    }

    private func inclinedBlockParams() -> (angle: Double, mu: Double, g: Double)? {
        guard hasAnyNumber(["angle", "mu", "μ", "g"]) else { return nil }
        let angle = numberParam("angle") ?? 30
        let mu = numberParam("mu") ?? numberParam("μ") ?? 0.2
        let g = numberParam("g") ?? 9.8
        guard angle > 0, angle < 89, mu >= 0, mu <= 1.2, g > 0 else { return nil }
        return (angle, mu, g)
    }

    func compileInclinedBlock(title: String, language: String) -> Illustration? {
        guard let (angle, mu, g) = inclinedBlockParams() else { return nil }
        let rad = angle * Double.pi / 180
        let accel = Self.inclineAcceleration(angleDegrees: angle, mu: mu, g: g)
        let cos = cos(rad), sin = sin(rad)
        let ax = 2.4, ay = 1.9
        let length = 4.0
        let bx = ax + length * cos, by = ay + length * sin
        let playStart = 4.2, playEnd = 8.5
        // The block stops short of the top of the ramp (arrows and labels stay in the picture): a fast slide is shortened, not sped up.
        let maxTravel = 3.3
        let slideTime = accel > 1e-6 ? min(3.5, (2 * maxTravel / accel).squareRoot()) : 3.5
        let tau = Anim.simTime(tMax: slideTime, from: playStart, to: playEnd)
        let travel = accel > 1e-6 ? "0.5*\(Anim.lit(accel))*(\(tau))*(\(tau))" : "0"
        let blockCX = "\(Anim.lit(ax))+\(Anim.lit(cos))*(\(travel))+\(Anim.lit(0.18 * cos))"
        let blockCY = "\(Anim.lit(ay))+\(Anim.lit(sin))*(\(travel))+\(Anim.lit(0.18 * sin))"
        let nx = -sin, ny = cos
        let px = cos, py = sin

        var canvas = FigureCanvas(language: language)
        canvas.caption(canvas.say("Plano inclinado", "Inclined plane"), row: 0, color: "white", visible: Anim.after(0.2))
        canvas.line(ax, ay, bx, by, color: "muted")
        canvas.box("\(blockCX)-0.2", "\(blockCY)-0.12", width: 0.4, height: 0.24, color: "accent")

        let showMotion = accel > 1e-6
        let forceLen = 0.75
        canvas.arrow(blockCX, blockCY, blockCX, "\(blockCY)-\(Anim.lit(forceLen))", color: "white", visible: Anim.after(0.9))
        canvas.movingLabel("P", "\(blockCX)+0.2", "\(blockCY)-\(Anim.lit(forceLen + 0.15))", anchor: "leading", color: "white",
                           visible: Anim.after(0.9))
        canvas.arrow(blockCX, blockCY,
                     "\(blockCX)+\(Anim.lit(nx * forceLen))", "\(blockCY)+\(Anim.lit(ny * forceLen))", color: "accent",
                     visible: Anim.after(1.9))
        canvas.movingLabel("N", "\(blockCX)+\(Anim.lit((nx + 0.2) * forceLen))", "\(blockCY)+\(Anim.lit((ny + 0.1) * forceLen))",
                           anchor: "leading", color: "accent", visible: Anim.after(1.9))
        canvas.arrow(blockCX, blockCY,
                     "\(blockCX)-\(Anim.lit(px * forceLen * 0.85))", "\(blockCY)-\(Anim.lit(py * forceLen * 0.85))", color: "second",
                     visible: Anim.after(2.9))
        canvas.movingLabel(canvas.say("Fa", "Ff"), "\(blockCX)-\(Anim.lit((px + 0.15) * forceLen))",
                           "\(blockCY)-\(Anim.lit((py + 0.2) * forceLen))", anchor: "trailing", color: "second",
                           visible: Anim.after(2.9))

        let accelText = canvas.say("a = g(sinθ − μcosθ)", "a = g(sinθ − μcosθ)")
        canvas.label(accelText, 7.0, 4.85, color: "white", visible: Anim.after(3.4))
        canvas.label(canvas.say("θ = \(canvas.number(angle, digits: 0))°", "θ = \(canvas.number(angle, digits: 0))°"), 7.0, 4.45, color: "muted",
                     visible: Anim.after(3.4))
        if showMotion {
            canvas.label(canvas.say("a ≈ \(canvas.number(accel)) m/s²", "a ≈ \(canvas.number(accel)) m/s²"), 7.0, 4.05, color: "accent",
                         visible: Anim.after(playStart))
        } else {
            canvas.label(canvas.say("sem movimento (a ≤ 0)", "no motion (a ≤ 0)"), 7.0, 4.05, color: "second", visible: Anim.after(3.4))
        }

        let parameters = [
            Self.slider("angle", label: "θ°", value: angle, min: 10, max: 60),
            Self.slider("mu", label: "μ", value: mu, min: 0, max: 0.9),
        ]
        canvas.recordSteps([0, 0.8, 1.8, 2.8, showMotion ? playStart : 3.2, playEnd])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: playEnd + 1), parameters: parameters))
    }
}
