//
//  PremadeFigureHeatingCurve.swift
//  LearnLayer
//

import Foundation

/// The heating curve of water: temperature against the energy supplied, as plateaus where it melts and boils.
extension PremadeFigure {
    /// One stretch of the curve: the substance warming in one state, or changing state at a fixed temperature.
    struct HeatingStage: Equatable {
        enum Kind: Equatable { case ice, fusion, liquid, boiling, vapour }
        var kind: Kind
        var from: Double
        var to: Double
        /// Energy in kJ.
        var energy: Double

        var changesState: Bool { kind == .fusion || kind == .boiling }
    }

    /// Water heated from `start` to `end` °C: the stages it goes through and the energy each takes.
    struct HeatingCurve: Equatable {
        var mass: Double
        var start: Double
        var end: Double
        var iceHeat = 2.10
        var waterHeat = 4.18
        var vapourHeat = 2.00
        var fusionHeat = 334.0
        var boilingHeat = 2260.0

        static let meltingPoint = 0.0
        static let boilingPoint = 100.0

        /// Mass in kg; energies are kJ from c in kJ/(kg·K) and L in kJ/kg.
        private var kilograms: Double { mass / 1000 }

        var stages: [HeatingStage] {
            var list: [HeatingStage] = []
            var at = start
            if at < Self.meltingPoint {
                let to = min(end, Self.meltingPoint)
                list.append(HeatingStage(kind: .ice, from: at, to: to, energy: kilograms * iceHeat * (to - at)))
                at = to
            }
            if at == Self.meltingPoint, end > Self.meltingPoint, start < Self.meltingPoint {
                list.append(HeatingStage(kind: .fusion, from: at, to: at, energy: kilograms * fusionHeat))
            }
            if at >= Self.meltingPoint, at < Self.boilingPoint, end > at {
                let to = min(end, Self.boilingPoint)
                list.append(HeatingStage(kind: .liquid, from: at, to: to, energy: kilograms * waterHeat * (to - at)))
                at = to
            }
            if at == Self.boilingPoint, end > Self.boilingPoint, start < Self.boilingPoint {
                list.append(HeatingStage(kind: .boiling, from: at, to: at, energy: kilograms * boilingHeat))
            }
            if at >= Self.boilingPoint, end > at {
                list.append(HeatingStage(kind: .vapour, from: at, to: end, energy: kilograms * vapourHeat * (end - at)))
            }
            return list
        }

        var totalEnergy: Double { stages.reduce(0) { $0 + $1.energy } }
    }

    func heatingCurve() -> HeatingCurve? {
        guard let mass = numberParam("m"), let end = numberParam("T1") ?? numberParam("Tf") ?? numberParam("end") else { return nil }
        // A temperature that is written but is not a number is a mistake, not a reason to guess.
        for key in ["T0", "Ti", "start"] where params[key] != nil && numberParam(key) == nil { return nil }
        let start = numberParam("T0") ?? numberParam("Ti") ?? numberParam("start") ?? -20
        guard (1...10_000).contains(mass), (-100...150).contains(start), (-50...300).contains(end), end > start else { return nil }
        var curve = HeatingCurve(mass: mass, start: start, end: end)
        for (key, keep) in [("cIce", \HeatingCurve.iceHeat), ("cWater", \HeatingCurve.waterHeat), ("cVapour", \HeatingCurve.vapourHeat),
                            ("Lf", \HeatingCurve.fusionHeat), ("Lv", \HeatingCurve.boilingHeat)] as [(String, WritableKeyPath<HeatingCurve, Double>)] {
            if params[key] != nil {
                guard let value = numberParam(key),  (0.1...10_000).contains(value) else { return nil }
                curve[keyPath: keep] = value
            }
        }
        return curve.stages.isEmpty ? nil : curve
    }

    func compileHeatingCurve(title: String, language: String) -> Illustration? {
        guard let curve = heatingCurve() else { return nil }
        let stages = curve.stages
        var canvas = FigureCanvas(language: language)
        func n(_ value: Double) -> String { canvas.number(value, digits: 3) }
        func degrees(_ value: Double) -> String { n(value) + " °C" }

        // The horizontal extent of each stage is not to scale (a state change would swallow the rest):
        // each gets a share of the axis, leaning on its energy.
        let total = max(curve.totalEnergy, 1e-9)
        let weights = stages.map { 0.5 * $0.energy / total + 0.5 / Double(stages.count) }
        let weightSum = weights.reduce(0, +)
        var edges: [Double] = [0]
        for weight in weights { edges.append(edges[edges.count - 1] + weight / weightSum) }
        let span = curve.end - curve.start
        let frame = PremadeFrame(xLow: 0, xHigh: 1, yLow: curve.start - 0.1 * span, yHigh: curve.end + 0.1 * span,
                                 left: 1.7, right: 8.9, bottom: 1.5, top: 4.65)

        // Words: what the figure is, then one line per stage.
        canvas.caption(canvas.say("Curva de aquecimento da água (m = \(n(curve.mass)) g)", "Heating curve of water (m = \(n(curve.mass)) g)"),
                       row: 0, color: "white", visible: Anim.after(Teach.start(0)))
        func caption(_ stage: HeatingStage) -> String {
            let energy = n(stage.energy) + " kJ"
            switch stage.kind {
            case .ice:
                return canvas.say("Aquecer o gelo de \(n(stage.from)) a \(degrees(stage.to)): Q = m·c·ΔT = \(energy)",
                                  "Warm the ice from \(n(stage.from)) to \(degrees(stage.to)): Q = m·c·ΔT = \(energy)")
            case .fusion:
                return canvas.say("Fusão a \(degrees(stage.from)): Q = m·Lf = \(energy), T constante",
                                  "Melting at \(degrees(stage.from)): Q = m·Lf = \(energy), constant T")
            case .liquid:
                return canvas.say("Aquecer a água de \(n(stage.from)) a \(degrees(stage.to)): Q = m·c·ΔT = \(energy)",
                                  "Warm the water from \(n(stage.from)) to \(degrees(stage.to)): Q = m·c·ΔT = \(energy)")
            case .boiling:
                return canvas.say("Ebulição a \(degrees(stage.from)): Q = m·Lv = \(energy), T constante",
                                  "Boiling at \(degrees(stage.from)): Q = m·Lv = \(energy), constant T")
            case .vapour:
                return canvas.say("Aquecer o vapor de \(n(stage.from)) a \(degrees(stage.to)): Q = m·c·ΔT = \(energy)",
                                  "Warm the steam from \(n(stage.from)) to \(degrees(stage.to)): Q = m·c·ΔT = \(energy)")
            }
        }
        for (index, stage) in stages.enumerated() {
            let visible = index == stages.count - 1 ? Anim.after(Teach.start(index)) : Anim.window(Teach.start(index), Teach.start(index + 1))
            canvas.caption(caption(stage), row: 1, color: stage.changesState ? "accent" : "white", visible: visible, claim: false)
        }

        // Axes: temperature up, the energy supplied to the right (a plain arrow, no scale).
        canvas.arrow(frame.left, frame.bottom, frame.right + 0.35, frame.bottom, color: "muted")
        canvas.arrow(frame.left, frame.bottom, frame.left, frame.top + 0.25, color: "muted")
        canvas.label(canvas.say("energia fornecida, Q", "energy supplied, Q"), frame.right + 0.3, frame.bottom - 0.3, anchor: "trailing", color: "muted")
        canvas.label("T (°C)", frame.left + 0.15, frame.top + 0.25, anchor: "leading", color: "muted")

        // The curve, stage by stage, as drawn by hand; every stage is one step.
        func point(_ stage: Int, atStart: Bool) -> (x: Double, y: Double) {
            let temperature = atStart ? stages[stage].from : stages[stage].to
            return (frame.x(atStart ? edges[stage] : edges[stage + 1]), frame.y(temperature))
        }
        var strokes: [Point2D] = []
        for (index, stage) in stages.enumerated() {
            let a = point(index, atStart: true), b = point(index, atStart: false)
            let begin = Teach.start(index)
            let grow = Anim.ramp(begin, begin + 0.9)
            canvas.curve(x: "\(Anim.n(a.x)) + \(Anim.lit(b.x - a.x))*s", y: "\(Anim.n(a.y)) + \(Anim.lit(b.y - a.y))*s",
                         from: "0", to: grow, color: stage.changesState ? "accent" : "white")
            let samples = max(2, Int(hypot(b.x - a.x, b.y - a.y) / 0.05))
            for step in 0...samples {
                strokes.append(Point2D(x: a.x + (b.x - a.x) * Double(step) / Double(samples), y: a.y + (b.y - a.y) * Double(step) / Double(samples)))
            }
        }
        canvas.reserveStrokes(along: strokes)

        // The temperatures the curve turns at, read off the axis with dashed guides.
        // The states' own temperatures come first: where two are too close to read, the end ones give way.
        var marked: [Double] = stages.filter(\.changesState).map(\.from)
        for temperature in [curve.end, curve.start] where !marked.contains(temperature) { marked.append(temperature) }
        for temperature in marked {
            let y = frame.y(temperature)
            let reaches = stages.firstIndex { $0.from == temperature || $0.to == temperature } ?? 0
            let stage = stages[reaches]
            let atStart = stage.from == temperature
            let x = point(reaches, atStart: atStart).x
            let shown = Anim.after(Teach.start(reaches) + (atStart ? 0 : 0.9))
            if x - frame.left > 0.3 { canvas.line(frame.left, y, x, y, color: "muted", dashed: true, visible: shown) }
            canvas.label(n(temperature), frame.left - 0.12, y, anchor: "trailing", color: stage.changesState && stage.from == temperature ? "accent" : "muted",
                         visible: shown)
        }

        // The name of each stage, beside its stretch of the curve.
        func name(_ stage: HeatingStage) -> String {
            switch stage.kind {
            case .ice: return canvas.say("gelo", "ice")
            case .fusion: return canvas.say("fusão", "melting")
            case .liquid: return canvas.say("água líquida", "liquid water")
            case .boiling: return canvas.say("ebulição", "boiling")
            case .vapour: return canvas.say("vapor", "steam")
            }
        }
        for (index, stage) in stages.enumerated() {
            let a = point(index, atStart: true), b = point(index, atStart: false)
            let middleX = (a.x + b.x) / 2, middleY = (a.y + b.y) / 2
            let text = name(stage)
            let spots: [(Double, Double, String)]
            if stage.changesState {
                spots = [(middleX, middleY + 0.3, "center"), (middleX, middleY - 0.3, "center")]
            } else {
                spots = [(b.x + 0.25, middleY - 0.25, "leading"), (a.x - 0.25, middleY + 0.25, "trailing"), (middleX + 0.3, middleY - 0.3, "leading"),
                         (middleX - 0.3, middleY + 0.3, "trailing"), (b.x + 0.25, middleY + 0.1, "leading"), (a.x - 0.25, middleY - 0.1, "trailing")]
            }
            let shown = Anim.after(Teach.start(index) + 0.9)
            for spot in spots where canvas.label(text, spot.0, spot.1, anchor: spot.2, color: stage.changesState ? "accent" : "white", visible: shown,
                                                 avoidStrokes: true, clearance: 0.04) { break }
        }

        // The total, once the whole curve is drawn.
        let last = Teach.start(stages.count - 1) + 0.9
        canvas.label(canvas.say("Q total = \(n(curve.totalEnergy)) kJ", "Total Q = \(n(curve.totalEnergy)) kJ"), frame.right + 0.3, frame.top + 0.25,
                     anchor: "trailing", color: "second", visible: Anim.after(last), claim: false)

        canvas.recordSteps([0] + stages.indices.map { Teach.start($0) + 0.95 })
        var parameters = [Self.slider("m", label: canvas.say("massa (g)", "mass (g)"), value: curve.mass, min: max(1, curve.mass / 2), max: curve.mass * 2)]
        if curve.start < 0 {
            parameters.append(Self.slider("T0", label: canvas.say("temperatura inicial (°C)", "initial temperature (°C)"), value: curve.start, min: -40, max: -1))
        }
        if curve.end > 100 {
            parameters.append(Self.slider("T1", label: canvas.say("temperatura final (°C)", "final temperature (°C)"), value: curve.end, min: 101, max: 150))
        }
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: last + 0.6), parameters: parameters)
    }
}
