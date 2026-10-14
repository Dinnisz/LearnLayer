//
//  PremadeFigureKinds.swift
//  LearnLayer
//

import Foundation

extension PremadeFigure {
    enum ExtendedKind: String {
        case sineCosine, integralArea, parabola, circle, unitCircle, electricField, magneticField, lenzLaw
        case projectile, wave, lens, orbitalDiagram, ruffini, equationSteps, statsChart
    }

    func compileExtended(title: String, language: String) -> Illustration? {
        guard let kind = ExtendedKind(rawValue: type) else { return nil }
        switch kind {
        case .sineCosine: return compileSineCosine(title: title, language: language)
        case .integralArea: return compileIntegralArea(title: title, language: language)
        case .parabola: return compileParabola(title: title, language: language)
        case .circle: return compileCircle(title: title, language: language)
        case .unitCircle: return compileUnitCircle(title: title, language: language)
        case .electricField: return compileElectricField(title: title)
        case .magneticField: return compileMagneticField(title: title)
        case .lenzLaw: return compileLenzLaw(title: title)
        case .projectile: return compileProjectile(title: title)
        case .wave: return compileWave(title: title, language: language)
        case .lens: return compileLens(title: title)
        case .orbitalDiagram: return compileOrbitalDiagram(title: title)
        case .ruffini: return compileRuffini(title: title)
        case .equationSteps: return compileEquationSteps(title: title)
        case .statsChart: return compileStatsChart(title: title)
        }
    }

    private func compileSineCosine(title: String, language: String) -> Illustration? {
        let amplitude = params["amplitude"]?.number ?? 1
        let period = params["period"]?.number ?? (2 * Double.pi)
        let phase = params["phase"]?.number ?? 0
        let shift = params["shift"]?.number ?? 0
        guard period > 0 else { return nil }
        let f = "\(amplitude)*sin(2*pi/\(period)*(x-\(phase)))+\(shift)"
        var template = IllustrationTemplate(kind: .function, f: f, xMin: 0, xMax: period)
        template.xName = "x"
        template.yName = "y"
        return templateScene(template, title: title, language: language)
    }

    private func compileIntegralArea(title: String, language: String) -> Illustration? {
        guard let f = params["f"]?.string, let a = params["a"]?.number, let b = params["b"]?.number, b > a else { return nil }
        var template = IllustrationTemplate(kind: .function, f: f, xMin: a - 0.2 * (b - a), xMax: b + 0.2 * (b - a))
        template.marks = [
            .init(x: String(a), text: "a"),
            .init(x: String(b), text: "b"),
        ]
        if let second = params["g"]?.string {
            template.g = second
        }
        return templateScene(template, title: title, language: language)
    }

    private func compileParabola(title: String, language: String) -> Illustration? {
        let vx = params["vertexX"]?.number ?? 0
        let vy = params["vertexY"]?.number ?? 0
        let a = params["a"]?.number ?? 1
        let f = "\(a)*(x-\(vx))^2+\(vy)"
        var template = IllustrationTemplate(kind: .function, f: f, xMin: vx - 3, xMax: vx + 3)
        if let roots = params["roots"]?.asArray, roots.count >= 1 {
            template.marks = roots.compactMap { entry in
                guard let x = entry.number ?? Double(entry.string ?? "") else { return nil }
                return IllustrationTemplate.Mark(x: String(x), text: nil)
            }
        }
        return templateScene(template, title: title, language: language)
    }

    private func compileCircle(title: String, language: String) -> Illustration? {
        let cx = params["cx"]?.number ?? 0
        let cy = params["cy"]?.number ?? 0
        let r = params["radius"]?.number ?? 1
        guard r > 0 else { return nil }
        var template = IllustrationTemplate(kind: .geometry, axes: params["axes"]?.bool ?? true)
        template.figurePoints = [
            .init(name: "C", x: String(cx), y: String(cy), answer: false),
        ]
        template.circles = [.init(centre: "C", radius: String(r), through: nil)]
        return templateScene(template, title: title, language: language)
    }

    private func compileUnitCircle(title: String, language: String) -> Illustration? {
        let angle = params["angle"]?.number ?? Double.pi / 4
        var template = IllustrationTemplate(kind: .unitCircle)
        template.angles = [.init(value: String(angle), text: params["label"]?.string ?? "α")]
        template.showSinCos = params["showSinCos"]?.bool ?? true
        return templateScene(template, title: title, language: language)
    }

    private func compileElectricField(title: String) -> Illustration? {
        guard let charges = params["charges"]?.asArray, !charges.isEmpty else { return nil }
        var elements: [Illustration.Element] = []
        for entry in charges {
            guard case .object(let object) = entry,
                  let x = object["x"]?.number, let y = object["y"]?.number,
                  let q = object["q"]?.number else { return nil }
            elements.append(.init(kind: .charge, x: String(x), y: String(y), q: String(q)))
        }
        elements.append(.init(kind: .fieldLines))
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: fitToCanvas(elements))
    }

    private func compileMagneticField(title: String) -> Illustration? {
        let kind = params["kind"]?.string ?? "wire"
        var elements: [Illustration.Element] = []
        switch kind {
        case "wire":
            elements = [
                .init(kind: .line, x: "5", y: "1", x2: "5", y2: "5", color: "accent"),
                .init(kind: .label, x: "5.3", y: "3", text: "I", color: "accent", anchor: "leading"),
                .init(kind: .curve, curveX: "5 + 0.8*cos(s)", curveY: "3 + 0.8*sin(s)", from: "0", to: "6.28", color: "muted", dashed: true),
            ]
        case "solenoid":
            for index in 0..<6 {
                let x = 2.5 + Double(index) * 1.0
                elements.append(.init(kind: .circle, x: String(x), y: "3", r: "0.35", color: "muted", dashed: true))
            }
            elements.append(.init(kind: .arrow, x: "2", y: "3", x2: "8", y2: "3", color: "accent"))
        default:
            elements = [
                .init(kind: .rect, x: "4", y: "2.2", w: "2", h: "1.6", color: "white"),
                .init(kind: .label, x: "5", y: "3", text: "N", anchor: "center"),
                .init(kind: .curve, curveX: "5 + 1.2*cos(s)", curveY: "3 + 0.6*sin(2*s)", from: "0", to: "6.28", color: "muted"),
            ]
        }
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: fitToCanvas(elements))
    }

    private func compileLenzLaw(title: String) -> Illustration? {
        let into = params["into"]?.bool ?? true
        var elements: [Illustration.Element] = [
            .init(kind: .circle, x: "6", y: "3", r: "1.1", color: "muted", dashed: true),
            .init(kind: .label, x: "6", y: "3", text: "coil", anchor: "center", color: "muted"),
            .init(kind: .rect, x: "2.2", y: "2.3", w: "0.8", h: "1.4", color: "white"),
            .init(kind: .label, x: "2.6", y: "3", text: "S", anchor: "center"),
        ]
        elements.append(.init(kind: .arrow, x: into ? "3.2" : "3.8", y: "3", x2: into ? "4.8" : "4.2", y2: "3", color: "accent"))
        let current = into ? "↺" : "↻"
        elements.append(.init(kind: .label, x: "6", y: "4.4", text: "induced \(current)", color: "accent", anchor: "center"))
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
    }

    private func compileProjectile(title: String) -> Illustration? {
        let v0 = params["v0"]?.number ?? 10
        let angle = params["angle"]?.number ?? 45
        let g = params["g"]?.number ?? 9.8
        let rad = angle * Double.pi / 180
        let curveY = "\(v0)*sin(\(rad))*s - 0.5*\(g)*s^2/(\(v0)*cos(\(rad)))^2"
        let elements: [Illustration.Element] = [
            .init(kind: .arrow, x: "1", y: "1", x2: "9", y2: "1", color: "muted"),
            .init(kind: .arrow, x: "1", y: "1", x2: "1", y2: "5.5", color: "muted"),
            .init(kind: .curve, color: "accent", curveX: "1 + s", curveY: curveY, from: "0", to: String(2 * v0 * cos(rad) / g)),
            .init(kind: .label, x: "5", y: "0.5", text: "x", color: "muted", anchor: "center"),
            .init(kind: .label, x: "0.5", y: "3", text: "y", color: "muted", anchor: "center"),
        ]
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: fitToCanvas(elements))
    }

    private func compileWave(title: String, language: String) -> Illustration? {
        let wavelength = params["wavelength"]?.number ?? 4
        let amplitude = params["amplitude"]?.number ?? 1
        guard wavelength > 0 else { return nil }
        let f = "\(amplitude)*sin(2*pi/\(wavelength)*x)"
        var template = IllustrationTemplate(kind: .function, f: f, xMin: 0, xMax: 2 * wavelength)
        template.marks = [.init(x: "0", text: "λ = \(wavelength)")]
        return templateScene(template, title: title, language: language)
    }

    private func compileLens(title: String) -> Illustration? {
        let converging = params["converging"]?.bool ?? true
        let cx = 5.0
        let elements: [Illustration.Element] = [
            .init(kind: .line, x: String(cx), y: "1", x2: String(cx), y2: "5", color: "white"),
            .init(kind: .curve, color: "white", curveX: String(cx) + (converging ? " - 0.15*abs(s)" : " + 0.15*abs(s)"), curveY: "3 + s", from: "-1.8", to: "1.8"),
            .init(kind: .arrow, x: "1.5", y: "3.8", x2: String(cx - 0.2), y2: "3.2", color: "accent"),
            .init(kind: .arrow, x: String(cx - 0.2), y: "3.2", x2: "8.5", y2: "2.6", color: "accent"),
            .init(kind: .line, x: "2", y: "4.2", x2: "2", y2: "1.8", color: "muted", dashed: true),
            .init(kind: .label, x: "2.2", y: "4.4", text: "object", color: "muted", anchor: "leading"),
        ]
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
    }

    private func compileOrbitalDiagram(title: String) -> Illustration? {
        guard let config = params["config"]?.string ?? params["electrons"]?.string else { return nil }
        let boxes = config.split(separator: " ").map(String.init)
        guard !boxes.isEmpty, boxes.count <= 7 else { return nil }
        var elements: [Illustration.Element] = []
        let startX = 1.2, boxW = 1.1, gap = 0.25
        for (index, box) in boxes.enumerated() {
            let x = startX + Double(index) * (boxW + gap)
            elements.append(.init(kind: .rect, x: String(x), y: "2.5", w: String(boxW), h: "1.2", color: "white"))
            elements.append(.init(kind: .label, x: String(x + boxW / 2), y: "3.1", text: box, anchor: "center"))
        }
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
    }

    private func compileRuffini(title: String) -> Illustration? {
        guard let coeffs = params["coefficients"]?.asArray, coeffs.count >= 2,
              let root = params["root"]?.number else { return nil }
        let numbers = coeffs.compactMap(\.number)
        guard numbers.count == coeffs.count else { return nil }
        var elements: [Illustration.Element] = []
        let topY = 4.8, row = 0.55, left = 1.5
        for (index, value) in numbers.enumerated() {
            elements.append(.init(kind: .label, x: String(left + Double(index) * 0.9), y: String(topY), text: String(format: "%g", value), anchor: "center"))
        }
        elements.append(.init(kind: .label, x: String(left - 0.8), y: String(topY - row), text: String(format: "%g", root), anchor: "center", color: "accent"))
        elements.append(.init(kind: .line, x: String(left - 1.1), y: String(topY - row * 0.3), x2: String(left + Double(numbers.count) * 0.9), y2: String(topY - row * 0.3), color: "muted"))
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
    }

    private func compileEquationSteps(title: String) -> Illustration? {
        guard let steps = params["steps"]?.asArray, !steps.isEmpty else { return nil }
        var elements: [Illustration.Element] = []
        var y = 5.2
        for entry in steps {
            guard case .object(let object) = entry, let line = object["line"]?.string else { return nil }
            let highlight = object["highlight"]?.string
            let color = highlight == nil ? "white" : "accent"
            elements.append(.init(kind: .label, x: "1", y: String(y), text: line, color: color, anchor: "leading"))
            if let highlight, !highlight.isEmpty {
                elements.append(.init(kind: .label, x: "8.5", y: String(y), text: highlight, color: "second", anchor: "trailing"))
            }
            y -= 0.65
        }
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
    }

    private func compileStatsChart(title: String) -> Illustration? {
        let kind = params["kind"]?.string ?? "histogram"
        if kind == "boxplot", let stats = params["stats"]?.asObject {
            guard let min = stats["min"]?.number, let q1 = stats["q1"]?.number,
                  let median = stats["median"]?.number, let q3 = stats["q3"]?.number, let max = stats["max"]?.number,
                  max > min else { return nil }
            let scale = 7.0 / (max - min)
            func x(_ v: Double) -> String { String(1.5 + (v - min) * scale) }
            return Illustration(title: title, width: 10, height: 6, parameters: [], elements: [
                .init(kind: .line, x: x(min), y: "3", x2: x(max), y2: "3", color: "muted"),
                .init(kind: .rect, x: x(q1), y: "2.6", w: String((q3 - q1) * scale), h: "0.8", color: "white"),
                .init(kind: .line, x: x(median), y: "2.5", x2: x(median), y2: "3.5", color: "accent"),
            ])
        }
        guard let bins = params["bins"]?.asArray, !bins.isEmpty else { return nil }
        let values = bins.compactMap(\.number)
        guard values.count == bins.count else { return nil }
        let peak = values.max() ?? 1
        var elements: [Illustration.Element] = []
        let barW = min(0.9, 8.0 / Double(values.count))
        for (index, value) in values.enumerated() {
            let h = max(0.15, 3.0 * value / peak)
            let x = 1.2 + Double(index) * (barW + 0.15)
            elements.append(.init(kind: .rect, x: String(x), y: String(3.2 - h), w: String(barW), h: String(h), color: "accent"))
        }
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
    }
}
