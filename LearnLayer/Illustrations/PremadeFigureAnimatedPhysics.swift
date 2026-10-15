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

    /// Eased simulation clock used by physics scenes (matches `Anim.calmTime`).
    static func easedSimTime(t: Double, tMax: Double, from: Double, to: Double) -> Double {
        let u = max(0, min(1, (t - from) / max(to - from, 0.001)))
        return tMax * (0.5 - 0.5 * cos(Double.pi * u))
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

    // MARK: Motion on a road

    enum MotionLayout {
        /// The car's centre travels between these x values on the road.
        static let carLeft = 1.45, carSpan = 2.35
        static let roadY = 3.0
        static let playStart = 5.2, playEnd = 12.0
    }

    func compileMotionScene(title: String, language: String) -> Illustration? {
        guard let (x0, v0, a, tMax) = physicsMotionParams() else { return nil }
        let layout = MotionLayout.self
        let (xLow, xHigh) = Self.motionRange(x0: x0, v0: v0, a: a, tMax: tMax)
        let span = max(xHigh - xLow, 1e-6)
        let vEnd = Self.kinematicVelocity(v0: v0, a: a, t: tMax)
        var vLow = min(v0, vEnd, 0) - 0.5, vHigh = max(v0, vEnd, 0) + 0.5
        if vHigh - vLow < 1 { vLow -= 0.5; vHigh += 0.5 }
        let aLow = min(a, 0) - 1, aHigh = max(a, 0) + 1

        let play = layout.playStart, end = layout.playEnd, roadY = layout.roadY
        let tau = Anim.calmTime(tMax: tMax, from: play, to: end)
        let cursor = Anim.clamp(tau, 0, tMax)
        let shift = "(\(Anim.lit(v0))*(\(tau))+\(Anim.lit(0.5 * a))*(\(tau))*(\(tau)))"
        let drive = "\(shift)/\(Anim.lit(span))*\(Anim.lit(layout.carSpan))"
        let targetX = layout.carLeft + (x0 - xLow) / span * layout.carSpan
        let trip = MascotTrip(target: Point2D(x: targetX, y: roadY + CarArt.halfHeight), radius: 0.3)
        let centreX = "\(trip.x)+\(drive)"
        let fixedX = "\(Anim.lit(targetX))+\(drive)"

        var canvas = FigureCanvas(language: language)
        canvas.caption(canvas.say("Movimento retilíneo", "Straight-line motion"), row: 0, color: "white", visible: Anim.after(0.2))

        // Road: a soft band with a surface line; the car's shadow lies on it.
        let roadShown = Anim.after(trip.moveStart)
        canvas.shape([Point2D(x: 0.25, y: roadY), Point2D(x: 5.0, y: roadY), Point2D(x: 5.0, y: roadY - 0.34), Point2D(x: 0.25, y: roadY - 0.34)],
                     originX: "0", originY: "0", color: "white", fill: 0.07, stroke: false, visible: roadShown)
        canvas.line(0.25, roadY, 5.0, roadY, color: "muted", visible: roadShown)
        let bloom = Anim.smootherRamp(trip.morphStart + 1.4, trip.morphEnd + 0.8)
        canvas.softShadow(centerX: fixedX, centerY: Anim.n(roadY - 0.04), halfWidth: "\(Anim.lit(0.98 * CarArt.k))*\(bloom)", halfHeight: 0.075,
                          visible: Anim.after(trip.morphStart + 1.4))

        // The mascot glides in and its outline flows into the car's silhouette.
        canvas.mascotBody(trip: trip, centerX: centreX, centerY: trip.y, shape: CarArt.centred)
        canvas.mascotFace(trip: trip, centerX: centreX, centerY: trip.y)

        let shown = Anim.after(trip.morphEnd)
        for window in CarArt.windows {
            canvas.shape(window, originX: fixedX, originY: Anim.n(roadY), color: "white", fill: 0.8, stroke: false, visible: shown)
        }
        let doorX = Anim.lit(-0.01 * CarArt.k)
        canvas.line("(\(fixedX))+\(doorX)", Anim.n(roadY + 0.57 * CarArt.k), "(\(fixedX))+\(doorX)", Anim.n(roadY + 0.26 * CarArt.k),
                    color: "muted", visible: shown)
        canvas.shape(Self.ellipsePoints(centre: CarArt.p(0.80, 0.41), rx: 0.045 * CarArt.k, ry: 0.032 * CarArt.k), originX: fixedX, originY: Anim.n(roadY),
                     color: "white", fill: 0.9, visible: shown)

        // Round wheels spring out of the body and turn exactly as far as the car has driven.
        let wheel = CarArt.wheelRadius
        let growStart = trip.morphStart + 0.8
        let grow = Anim.springRamp(growStart, trip.morphEnd + 0.5)
        let rolled = "(-(\(drive))/\(Anim.lit(wheel)))"
        for wheelX in CarArt.wheelXs {
            let cx = "(\(fixedX))+\(Anim.lit(wheelX))", cy = Anim.n(roadY + wheel)
            canvas.ring(cx, cy, radius: "\(Anim.lit(wheel))*\(grow)", color: "white", fill: 0.2, visible: Anim.after(growStart))
            canvas.ring(cx, cy, radius: "\(Anim.lit(wheel * 0.58))*\(grow)", color: "muted", visible: Anim.after(growStart + 0.2))
            let spokesShown = Anim.after(trip.morphEnd + 0.4)
            for spoke in 0..<5 {
                let turn = "\(rolled)+\(Anim.n(Double(spoke) * 2 * Double.pi / 5))"
                canvas.line(cx, cy, "\(cx)+\(Anim.lit(wheel * 0.58))*cos(\(turn))", "\(cy)+\(Anim.lit(wheel * 0.58))*sin(\(turn))",
                            color: "white", visible: spokesShown)
            }
        }

        // x(t), v(t), a(t): drawn with the same clock as the car; a cursor and a dot ride along.
        let frameXT = PremadeFrame(xLow: 0, xHigh: tMax, yLow: xLow, yHigh: xHigh, left: 5.25, right: 9.35, bottom: 3.85, top: 5.0)
        let frameVT = PremadeFrame(xLow: 0, xHigh: tMax, yLow: vLow, yHigh: vHigh, left: 5.25, right: 9.35, bottom: 2.4, top: 3.55)
        let frameAT = PremadeFrame(xLow: 0, xHigh: tMax, yLow: aLow, yHigh: aHigh, left: 5.25, right: 9.35, bottom: 0.95, top: 2.1)
        let series: [(frame: PremadeFrame, name: String, text: String, value: String)] = [
            (frameXT, "x(t)", "\(Anim.lit(x0))+\(Anim.lit(v0))*x+\(Anim.lit(0.5 * a))*x^2", "\(Anim.lit(x0))+\(shift)"),
            (frameVT, "v(t)", "\(Anim.lit(v0))+\(Anim.lit(a))*x", "\(Anim.lit(v0))+\(Anim.lit(a))*(\(tau))"),
            (frameAT, "a", Anim.lit(a), Anim.lit(a)),
        ]
        for (frame, name, text, value) in series {
            guard let function = PlottedFunction(text) else { return nil }
            canvas.axes(frame, xName: "t", yName: name, ticks: false, visible: shown, nameBeyondArrow: true)
            canvas.plot(function, in: frame, from: 0, to: tMax, color: "white", start: play, end: end, eased: true)
            canvas.line(frame.xText(cursor), frame.bottom, frame.xText(cursor), frame.top, color: "muted", dashed: true, visible: shown)
            canvas.dot(frame.xText(cursor), frame.yText(value), color: "accent", visible: shown)
        }

        let law = abs(a) < 1e-6 ? "x = x₀ + vt" : "x = x₀ + v₀t + ½at²"
        let mode = abs(a) < 1e-6 ? canvas.say("MRU", "uniform motion") : canvas.say("MRUA", "uniformly accelerated motion")
        let facts = "v₀ = \(canvas.number(v0)) m/s" + (abs(a) < 1e-6 ? "" : " · a = \(canvas.number(a)) m/s²")
        canvas.label(mode, 2.6, 1.95, color: "white", visible: Anim.after(play - 0.6))
        canvas.label(law, 2.6, 1.45, color: "muted", visible: Anim.after(play - 0.3))
        canvas.label(facts, 2.6, 0.95, color: "muted", visible: Anim.after(play))

        let parameters = [
            Self.slider("v0", label: "v₀", value: v0, min: -8, max: 12),
            Self.slider("a", label: "a", value: a, min: -4, max: 4),
            Self.slider("tMax", label: "t", value: tMax, min: 2, max: 10),
        ]
        canvas.recordSteps([0, trip.moveEnd, trip.morphEnd + 0.4, play, end, end + 0.8])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1.2), parameters: parameters), trip: trip)
    }

    // MARK: Vertical throw

    private func verticalThrowParams() -> (v0: Double, g: Double)? {
        guard hasAnyNumber(["v0", "g"]) else { return nil }
        let v0 = numberParam("v0") ?? 10
        let g = numberParam("g") ?? 9.8
        guard v0 > 0, v0 <= 40, g > 0, g <= 20 else { return nil }
        return (v0, g)
    }

    enum ThrowLayout {
        static let ground = 1.2, ballX = 2.0, rise = 3.4, radius = 0.3
        static let playStart = 5.2, playEnd = 11.0
    }

    func compileVerticalThrow(title: String, language: String) -> Illustration? {
        guard let (v0, g) = verticalThrowParams() else { return nil }
        let layout = ThrowLayout.self
        let flight = Self.verticalThrowFlightTime(v0: v0, g: g)
        let hMax = v0 * v0 / (2 * g)
        let play = layout.playStart, end = layout.playEnd, ground = layout.ground, ballX = layout.ballX
        let radius = layout.radius
        let trip = MascotTrip(target: Point2D(x: ballX, y: ground + radius), radius: radius)
        let scale = layout.rise / max(hMax, 0.5)
        let tau = Anim.calmTime(tMax: flight, from: play, to: end)
        let cursor = Anim.clamp(tau, 0, flight)
        // τ stops at the flight time, so the height ends on the ground and never goes below it.
        let height = "(\(Anim.lit(v0))*(\(tau))-\(Anim.lit(0.5 * g))*(\(tau))*(\(tau)))"
        let velocity = "(\(Anim.lit(v0))-\(Anim.lit(g))*(\(tau)))"
        let centreX = trip.x
        let centreY = "\(trip.y)+\(Anim.lit(scale))*(\(height))"
        let arrowScale = 0.55 / v0

        var canvas = FigureCanvas(language: language)
        canvas.caption(canvas.say("Lançamento vertical", "Vertical throw"), row: 0, color: "white", visible: Anim.after(0.2))
        let groundShown = Anim.after(trip.moveStart)
        canvas.shape([Point2D(x: 1.3, y: ground), Point2D(x: 2.7, y: ground), Point2D(x: 2.7, y: ground - 0.3), Point2D(x: 1.3, y: ground - 0.3)],
                     originX: "0", originY: "0", color: "white", fill: 0.07, stroke: false, visible: groundShown)
        canvas.line(1.3, ground, 2.7, ground, color: "muted", visible: groundShown)
        // The shadow shrinks and fades a little as the ball climbs.
        canvas.softShadow(centerX: Anim.n(ballX), centerY: Anim.n(ground - 0.04),
                          halfWidth: "0.42*(1-0.45*(\(height))/\(Anim.lit(hMax)))*\(Anim.smootherRamp(trip.morphStart, trip.morphEnd))",
                          halfHeight: 0.07, visible: Anim.after(trip.morphStart))
        let rulerTop = ground + radius + layout.rise
        for (y, from, to) in [(ground, 0.9, 1.1), (rulerTop, 0.9, 1.1)] {
            canvas.line(from, y, to, y, color: "muted", visible: Anim.after(trip.moveEnd))
        }
        canvas.line(1.0, ground, 1.0, rulerTop, color: "muted", visible: Anim.after(trip.moveEnd))
        canvas.label(canvas.say("altura", "height"), 1.0, ground + radius + layout.rise + 0.4, color: "muted",
                     visible: Anim.after(trip.moveEnd))

        // The mascot glides to the launch point and shades itself into a ball.
        canvas.ring(centreX, centreY, radius: radius, color: "accent", fill: 0.92, stroke: false,
                    shading: Anim.smootherRamp(trip.morphStart, trip.morphEnd))
        canvas.mascotFace(trip: trip, centerX: centreX, centerY: centreY)

        let armed = Anim.after(play - 0.5)
        canvas.arrow(ballX + 0.6, centreY, ballX + 0.6, "\(centreY)+\(Anim.lit(arrowScale))*\(velocity)", color: "white", visible: armed)
        canvas.movingLabel("v", Anim.n(ballX + 0.88), "\(centreY)+\(Anim.lit(0.5 * arrowScale))*\(velocity)", color: "white", visible: armed)
        canvas.arrow(ballX + 1.5, 3.7, ballX + 1.5, 2.7, color: "muted", visible: armed)
        canvas.label("g", ballX + 1.8, 3.2, color: "muted", visible: armed)

        // y(t) stays on or above its axis; v(t) crosses zero at the apex. Both share the ball's clock.
        let frameYT = PremadeFrame(xLow: 0, xHigh: flight, yLow: -0.03 * hMax, yHigh: 1.3 * hMax,
                                   left: 5.25, right: 9.35, bottom: 3.35, top: 5.0)
        let frameVT = PremadeFrame(xLow: 0, xHigh: flight, yLow: -1.15 * v0, yHigh: 1.15 * v0,
                                   left: 5.25, right: 9.35, bottom: 1.05, top: 2.85)
        guard let heightPlot = PlottedFunction("\(Anim.lit(v0))*x-\(Anim.lit(0.5 * g))*x^2"),
              let velocityPlot = PlottedFunction("\(Anim.lit(v0))-\(Anim.lit(g))*x") else { return nil }
        let shown = Anim.after(trip.morphEnd)
        for (frame, name, function, value) in [
            (frameYT, "y(t)", heightPlot, height), (frameVT, "v(t)", velocityPlot, velocity),
        ] {
            canvas.axes(frame, xName: "t", yName: name, ticks: false, visible: shown, nameBeyondArrow: true)
            canvas.plot(function, in: frame, from: 0, to: flight, color: "white", start: play, end: end, eased: true)
            canvas.line(frame.xText(cursor), frame.bottom, frame.xText(cursor), frame.top, color: "muted", dashed: true, visible: shown)
            canvas.dot(frame.xText(cursor), frame.yText(value), color: "accent", visible: shown)
        }
        let late = Anim.after(play + (end - play) * 0.45)
        // Values named outside the graphs, so the sweeping cursor never crosses them: the height under the ground, the apex time left of the axis.
        canvas.line(frameYT.left, frameYT.y(hMax), frameYT.x(flight / 2), frameYT.y(hMax), color: "muted", dashed: true, visible: late)
        canvas.label("\(canvas.say("hmáx", "hmax")) = \(canvas.number(hMax, digits: 2)) m", ballX, 0.55, color: "muted", visible: late)
        canvas.line(frameVT.x(flight / 2), frameVT.axisY - 0.1, frameVT.x(flight / 2), frameVT.axisY + 0.1, color: "muted", visible: late)
        canvas.label("t = v₀/g", frameVT.left - 0.1, frameVT.axisY, anchor: "trailing", color: "muted", visible: late)

        let parameters = [Self.slider("v0", label: "v₀", value: v0, min: 4, max: 24)]
        canvas.recordSteps([0, trip.moveEnd, trip.morphEnd + 0.2, play, (play + end) / 2, end, end + 0.6])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1), parameters: parameters), trip: trip)
    }

    // MARK: Block on an incline

    private func inclinedBlockParams() -> (angle: Double, mu: Double, g: Double)? {
        guard hasAnyNumber(["angle", "mu", "μ", "g"]) else { return nil }
        let angle = numberParam("angle") ?? 30
        let mu = numberParam("mu") ?? numberParam("μ") ?? 0.2
        let g = numberParam("g") ?? 9.8
        guard angle > 0, angle < 89, mu >= 0, mu <= 1.2, g > 0 else { return nil }
        return (angle, mu, g)
    }

    /// Lower corner of the incline and its length along the slope, kept inside the left half of the picture.
    static func inclineLayout(angle: Double) -> (ax: Double, ay: Double, length: Double) {
        let rad = angle * Double.pi / 180
        return (0.8, 1.2, min(4.2, 3.0 / sin(rad), 4.0 / cos(rad)))
    }

    func compileInclinedBlock(title: String, language: String) -> Illustration? {
        guard let (angle, mu, g) = inclinedBlockParams() else { return nil }
        let rad = angle * Double.pi / 180
        let accel = Self.inclineAcceleration(angleDegrees: angle, mu: mu, g: g)
        let showMotion = accel > 1e-6
        let ux = cos(rad), uy = sin(rad)   // up the slope
        let nx = -uy, ny = ux              // out of the slope
        let (ax, ay, length) = Self.inclineLayout(angle: angle)
        let bx = ax + length * ux, by = ay + length * uy
        let blockW = 0.78, blockH = 0.52
        let startAlong = length - 0.65, stopAlong = 0.7

        let moveTimes = (play: 8.0, end: 12.5)
        let forceTimes = [4.9, 5.8, 6.7]
        let slideTime = showMotion ? min(3.5, (2 * (startAlong - stopAlong) / accel).squareRoot()) : 0
        let tau = Anim.calmTime(tMax: slideTime, from: moveTimes.play, to: moveTimes.end)
        let slide = showMotion ? "(\(Anim.lit(0.5 * accel))*(\(tau))*(\(tau)))" : "0"

        let trip = MascotTrip(target: Point2D(x: ax + startAlong * ux + blockH / 2 * nx, y: ay + startAlong * uy + blockH / 2 * ny),
                              radius: blockH / 2)
        let centreX = "\(trip.x)-\(Anim.lit(ux))*\(slide)"
        let centreY = "\(trip.y)-\(Anim.lit(uy))*\(slide)"

        var canvas = FigureCanvas(language: language)
        canvas.caption(canvas.say("Plano inclinado", "Inclined plane"), row: 0, color: "white", visible: Anim.after(0.2))
        let drawn = Anim.after(trip.moveStart)
        canvas.shape([Point2D(x: ax - 0.3, y: ay), Point2D(x: bx + 0.3, y: ay), Point2D(x: bx + 0.3, y: ay - 0.3), Point2D(x: ax - 0.3, y: ay - 0.3)],
                     originX: "0", originY: "0", color: "white", fill: 0.07, stroke: false, visible: drawn)
        canvas.shape([Point2D(x: ax, y: ay), Point2D(x: bx, y: ay), Point2D(x: bx, y: by)], originX: "0", originY: "0",
                     color: "white", fill: 0.05, stroke: false, visible: drawn)
        canvas.line(bx, ay, bx, by, color: "muted", visible: drawn)
        canvas.line(ax - 0.3, ay, bx + 0.3, ay, color: "muted", visible: drawn)
        canvas.line(ax, ay, bx, by, color: "white", visible: drawn)
        canvas.line(bx - 0.18, ay, bx - 0.18, ay + 0.18, color: "muted", visible: drawn)
        canvas.line(bx - 0.18, ay + 0.18, bx, ay + 0.18, color: "muted", visible: drawn)
        canvas.arc(centerX: Anim.n(ax), centerY: Anim.n(ay), radius: 0.7, from: 0, to: rad, color: "white", visible: drawn)
        canvas.label("θ", ax + 0.98, ay + 0.2, color: "white", visible: drawn)

        // The mascot glides to the top of the slope and its outline flows into the block, flush on the surface.
        canvas.mascotBody(trip: trip, centerX: centreX, centerY: centreY,
                          shape: Self.rotatedBox(width: blockW, height: blockH, angle: rad))
        canvas.mascotFace(trip: trip, centerX: centreX, centerY: centreY)

        // Free-body diagram on the right, so no force label can touch the incline or another label.
        let fx = 7.6, fy = 3.95, reach = 1.3
        let tilted = Self.rotatedBox(width: 0.64, height: 0.38, angle: rad, chamfer: 0.06)
        canvas.shape(tilted, originX: Anim.n(fx), originY: Anim.n(fy), color: "accent", fill: 0.92, stroke: false, visible: Anim.after(trip.morphEnd))
        let surfaceX = fx - 0.19 * nx, surfaceY = fy - 0.19 * ny
        canvas.line(surfaceX - 0.8 * ux, surfaceY - 0.8 * uy, surfaceX + 0.8 * ux, surfaceY + 0.8 * uy, color: "muted",
                    visible: Anim.after(trip.morphEnd))
        let weight = (x: 0.0, y: -reach)
        let normal = (x: nx * reach * ux, y: ny * reach * ux)
        let frictionLength = reach * (showMotion ? mu * ux : uy)
        var forces: [(name: String, dx: Double, dy: Double, color: String, time: Double)] = [
            (canvas.say("P", "W"), weight.x, weight.y, "white", forceTimes[0]),
            ("N", normal.x, normal.y, "white", forceTimes[1]),
        ]
        if frictionLength > 0.1 {
            forces.append((canvas.say("Fa", "Ff"), ux * frictionLength, uy * frictionLength, "second", forceTimes[2]))
        }
        for force in forces {
            let size = hypot(force.dx, force.dy)
            canvas.arrow(fx, fy, fx + force.dx, fy + force.dy, color: force.color, visible: Anim.after(force.time))
            canvas.label(force.name, fx + force.dx * (1 + 0.3 / size), fy + force.dy * (1 + 0.3 / size), color: force.color,
                         visible: Anim.after(force.time))
        }

        let infoTime = forceTimes[2] + 0.6
        canvas.label(canvas.say("a = g(sinθ − μcosθ)", "a = g(sinθ − μcosθ)"), 7.6, 1.75, color: "white", visible: Anim.after(infoTime))
        canvas.label("θ = \(Int(angle.rounded()))°", 7.6, 1.28, color: "muted", visible: Anim.after(infoTime))
        if showMotion {
            canvas.label("a ≈ \(canvas.number(accel)) m/s²", 7.6, 0.8, color: "accent", visible: Anim.after(moveTimes.play))
        } else {
            canvas.label(canvas.say("sem movimento (a ≤ 0)", "no motion (a ≤ 0)"), 7.6, 0.8, color: "second", visible: Anim.after(infoTime))
        }

        let parameters = [
            Self.slider("angle", label: "θ°", value: angle, min: 10, max: 60),
            Self.slider("mu", label: "μ", value: mu, min: 0, max: 0.9),
        ]
        canvas.recordSteps([0, trip.moveEnd] + forceTimes + [showMotion ? moveTimes.play : infoTime, moveTimes.end])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: moveTimes.end + 1), parameters: parameters), trip: trip)
    }
}
