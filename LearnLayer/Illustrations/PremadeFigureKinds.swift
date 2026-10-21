//
//  PremadeFigureKinds.swift
//  LearnLayer
//

import Foundation

extension PremadeFigure {
    enum ExtendedKind: String {
        case sineCosine, integralArea, parabola, circle, unitCircle
        case projectile, wave, lens, orbitalDiagram, ruffini, equationSteps, statsChart
    }

    func compileExtended(title: String, language: String) -> Illustration? {
        guard let kind = ExtendedKind(rawValue: type) else { return compileAnimated(title: title, language: language) }
        switch kind {
        case .sineCosine: return compileSineCosine(title: title, language: language)
        case .integralArea: return compileIntegralArea(title: title, language: language)
        case .parabola: return compileParabola(title: title, language: language)
        case .circle: return compileCircle(title: title, language: language)
        case .unitCircle: return compileUnitCircle(title: title, language: language)
        case .projectile: return compileProjectile(title: title, language: language)
        case .wave: return compileWave(title: title, language: language)
        case .lens: return compileLens(title: title, language: language)
        case .orbitalDiagram: return compileOrbitalDiagram(title: title, language: language)
        case .ruffini: return compileRuffini(title: title, language: language)
        case .equationSteps: return compileEquationSteps(title: title, language: language)
        case .statsChart: return compileStatsChart(title: title, language: language)
        }
    }

    private func words(_ language: String) -> TemplateWords { TemplateWords(language: language) }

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
        guard let fText = params["f"]?.string, let a = params["a"]?.number, let b = params["b"]?.number, b > a,
              let f = try? Expression(fText) else { return nil }
        var template = IllustrationTemplate(kind: .function, f: fText, xMin: a - 0.15 * (b - a), xMax: b + 0.15 * (b - a))
        if let second = params["g"]?.string { template.g = second }
        template.marks = [
            .init(x: String(a), text: "a"),
            .init(x: String(b), text: "b"),
        ]
        guard var scene = templateScene(template, title: title, language: language) else { return nil }
        guard let curve = scene.elements.first(where: { $0.kind == .curve && $0.color == "white" }),
              let axis = scene.elements.first(where: { $0.kind == .arrow || $0.kind == .line }),
              let axisY = Double(axis.y ?? "") else { return scene }
        let compiled = CompiledIllustration(scene)
        var strips: [Illustration.Element] = []
        let steps = 40
        for index in 0..<steps {
            // Strip edges are in scene units (the curve's own x), not maths units, so they follow the window's scale.
            let edge = { (fraction: Double) in a + (b - a) * fraction / Double(steps) }
            let middle: [String: Double] = ["s": edge(Double(index) + 0.5), "revealed": 1, "t": 0]
            guard let left = compiled.value(curve.curveX, ["s": edge(Double(index)), "revealed": 1, "t": 0]),
                  let right = compiled.value(curve.curveX, ["s": edge(Double(index + 1)), "revealed": 1, "t": 0]),
                  let top = compiled.value(curve.curveY, middle),
                  left.isFinite, right.isFinite, top.isFinite, right > left else { continue }
            // Touching strips (no gaps); a curve that leaves the scene is held at its edge, and area under the axis hangs below it.
            let y = min(max(top, 0), scene.height)
            guard abs(y - axisY) > 1e-9 else { continue }
            strips.append(.init(kind: .rect, x: String(left), y: String(axisY), w: String(right - left), h: String(y - axisY), color: "accent"))
        }
        scene.elements.insert(contentsOf: strips, at: 0)
        return scene
    }

    private func compileParabola(title: String, language: String) -> Illustration? {
        let vx = params["vertexX"]?.number ?? params["vx"]?.number ?? 0
        let vy = params["vertexY"]?.number ?? params["vy"]?.number ?? 0
        let a = params["a"]?.number ?? 1
        let roots = params["roots"]?.asArray?.compactMap { $0.number ?? Double($0.string ?? "") } ?? []
        let xMin = min(vx - 3, roots.min() ?? vx - 3)
        let xMax = max(vx + 3, roots.max() ?? vx + 3)
        let f = "\(a)*(x-\(vx))^2+\(vy)"
        var template = IllustrationTemplate(kind: .function, f: f, xMin: xMin, xMax: xMax)
        var marks: [IllustrationTemplate.Mark] = [.init(x: String(vx), text: "V")]
        for root in roots { marks.append(.init(x: String(root), text: nil)) }
        template.marks = marks
        guard var scene = templateScene(template, title: title, language: language) else { return nil }
        let axisX = scene.elements.first(where: { $0.kind == .point })?.x ?? String(vx)
        let axisLabel = language.lowercased().contains("portug") ? "eixo de simetria" : "axis of symmetry"
        scene.elements.append(.init(kind: .line, x: axisX, y: "0.5", x2: axisX, y2: "5.5", color: "muted", dashed: true))
        scene.elements.append(.init(kind: .label, x: String((Double(axisX) ?? vx) + 0.2), y: "5.2", text: axisLabel, color: "muted", anchor: "leading"))
        scene.parameters = [Self.slider("a", label: "a", value: a, min: -3, max: 3)]
        return scene
    }

    private func compileCircle(title: String, language: String) -> Illustration? {
        let cx = params["cx"]?.number ?? 0
        let cy = params["cy"]?.number ?? 0
        let r = params["radius"]?.number ?? 1
        guard r > 0 else { return nil }
        var template = IllustrationTemplate(kind: .geometry, axes: params["axes"]?.bool ?? true)
        template.figurePoints = [.init(name: "C", x: String(cx), y: String(cy), answer: false)]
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
        guard let charges = params["charges"]?.asArray, charges.count >= 1 else { return nil }
        var elements: [Illustration.Element] = []
        for entry in charges {
            guard case .object(let object) = entry,
                  let x = object["x"]?.number, let y = object["y"]?.number,
                  let q = object["q"]?.number, q != 0 else { return nil }
            elements.append(.init(kind: .charge, x: String(x), y: String(y), q: String(q)))
        }
        elements.append(.init(kind: .fieldLines))
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: fitToCanvas(elements))
    }

    private func compileMagneticField(title: String, language: String) -> Illustration? {
        let kind = params["kind"]?.string ?? "wire"
        let w = words(language)
        var elements: [Illustration.Element] = []
        switch kind {
        case "wire":
            let cx = 5.0, cy = 3.0
            elements.append(.init(kind: .label, x: String(cx), y: String(cy), text: "⊙", color: "accent", anchor: "center"))
            elements.append(.init(kind: .label, x: String(cx + 0.55), y: String(cy + 0.55), text: "I", color: "accent", anchor: "leading"))
            for radius in [0.65, 1.05, 1.45, 1.85] {
                elements.append(.init(
                    kind: .curve, color: "muted", dashed: true,
                    curveX: "\(cx) + \(radius)*cos(s)", curveY: "\(cy) + \(radius)*sin(s)",
                    from: "0", to: String(2 * Double.pi)
                ))
                let angle = Double.pi / 4
                let ax = cx + radius * cos(angle), ay = cy + radius * sin(angle)
                let tx = -sin(angle), ty = cos(angle)
                elements.append(.init(kind: .arrow, x: String(ax - tx * 0.2), y: String(ay - ty * 0.2), x2: String(ax + tx * 0.35), y2: String(ay + ty * 0.35), color: "white"))
            }
        case "solenoid":
            for index in 0..<7 {
                let x = 2.2 + Double(index) * 0.85
                elements.append(.init(kind: .circle, x: String(x), y: "3", r: "0.32", color: "white", dashed: true))
                let top = index % 2 == 0
                let y1 = top ? 2.68 : 3.32, y2 = top ? 3.32 : 2.68
                elements.append(.init(kind: .arrow, x: String(x - 0.18), y: String(y1), x2: String(x + 0.18), y2: String(y2), color: "accent"))
            }
            elements.append(.init(kind: .label, x: "5", y: "1.55", text: "I", color: "accent", anchor: "center"))
            elements.append(.init(kind: .arrow, x: "2.3", y: "2.35", x2: "7.7", y2: "2.35", color: "second"))
            elements.append(.init(kind: .arrow, x: "7.7", y: "3.65", x2: "2.3", y2: "3.65", color: "second"))
            elements.append(.init(kind: .label, x: "5", y: "2.05", text: "B", color: "second", anchor: "center"))
            elements.append(.init(kind: .label, x: "2.1", y: "3.55", text: "N", color: "muted", anchor: "center"))
            elements.append(.init(kind: .label, x: "7.9", y: "3.55", text: "S", color: "muted", anchor: "center"))
        default:
            return nil
        }
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: fitToCanvas(elements))
    }

    private func compileLenzLaw(title: String, language: String) -> Illustration? {
        let into = params["into"]?.bool ?? true
        let magnetX = 2.35, coilX = 6.5, axisY = 3.0
        let elements: [Illustration.Element] = [
            .init(kind: .rect, x: "2", y: "2.4", w: "0.7", h: "1.2", color: "white"),
            .init(kind: .label, x: String(magnetX), y: "2.7", text: "N", color: "white", anchor: "center"),
            .init(kind: .label, x: String(magnetX), y: "3.3", text: "S", color: "muted", anchor: "center"),
            .init(kind: .label, x: String(magnetX), y: "2.1", text: "ímã", color: "muted", anchor: "center"),
            .init(kind: .arrow, x: into ? "3" : "3.6", y: String(axisY), x2: into ? "4.6" : "4", y2: String(axisY), color: "accent"),
            .init(kind: .label, x: "3.8", y: String(axisY + 0.45), text: "v", color: "accent", anchor: "center"),
            .init(kind: .arrow, x: String(magnetX + 0.4), y: String(axisY), x2: String(coilX - 1.05), y2: String(axisY), color: "second"),
            .init(kind: .label, x: String((magnetX + coilX) / 2), y: String(axisY + 0.42), text: "B", color: "second", anchor: "center"),
            .init(kind: .circle, x: String(coilX), y: String(axisY), r: "1", color: "muted", dashed: true),
            .init(kind: .label, x: String(coilX), y: "1.75", text: "bobina", color: "muted", anchor: "center"),
            .init(
                kind: .curve, color: "accent",
                curveX: "\(coilX) + 0.82*cos(s)", curveY: "\(axisY) + 0.82*sin(s)",
                from: String(-Double.pi / 2), to: String(1.5 * Double.pi)
            ),
            .init(kind: .arrow, x: String(coilX + 0.82), y: String(axisY), x2: String(coilX), y2: String(axisY + 0.82), color: "accent"),
            .init(kind: .label, x: String(coilX), y: "4.75", text: "corrente induzida", color: "accent", anchor: "center"),
        ]
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
    }

    static func projectileRange(v0: Double, angleDegrees: Double, g: Double) -> Double {
        let rad = angleDegrees * Double.pi / 180
        return v0 * v0 * sin(2 * rad) / g
    }

    static func projectileMaxHeight(v0: Double, angleDegrees: Double, g: Double) -> Double {
        let rad = angleDegrees * Double.pi / 180
        return v0 * v0 * sin(rad) * sin(rad) / (2 * g)
    }

    static func parabolaValue(a: Double, vertexX: Double, vertexY: Double, at x: Double) -> Double {
        a * (x - vertexX) * (x - vertexX) + vertexY
    }

    private func compileProjectile(title: String, language: String) -> Illustration? {
        let v0 = params["v0"]?.number ?? 20
        let angle = params["angle"]?.number ?? 45
        let g = params["g"]?.number ?? 9.8
        let rad = angle * Double.pi / 180
        let tan = tan(rad), cos = cos(rad)
        let range = Self.projectileRange(v0: v0, angleDegrees: angle, g: g)
        let height = Self.projectileMaxHeight(v0: v0, angleDegrees: angle, g: g)
        let f = "x*\(tan) - \(g)*x^2/(2*\(v0*v0)*\(cos)*\(cos))"
        var template = IllustrationTemplate(kind: .function, f: f, xMin: 0, xMax: max(range * 1.05, 1))
        let w = words(language)
        template.marks = [
            .init(x: "0", text: "v₀, \(w.number(angle))°"),
            .init(x: String(range / 2), text: "hₘₐₓ = \(w.number(height))"),
            .init(x: String(range), text: "alcance = \(w.number(range))"),
        ]
        guard var scene = templateScene(template, title: title, language: language) else { return nil }
        scene.parameters = [
            Self.slider("v0", label: "v₀", value: v0, min: 5, max: 40),
            Self.slider("angle", label: "θ°", value: angle, min: 10, max: 80),
        ]
        return scene
    }

    private func compileWave(title: String, language: String) -> Illustration? {
        let wavelength = params["wavelength"]?.number ?? 4
        let amplitude = params["amplitude"]?.number ?? 1
        guard wavelength > 0 else { return nil }
        let f = "\(amplitude)*sin(2*pi/\(wavelength)*x)"
        var template = IllustrationTemplate(kind: .function, f: f, xMin: 0.2, xMax: 2.2 * wavelength)
        guard var scene = templateScene(template, title: title, language: language) else { return nil }
        let w = words(language)
        let crest1 = wavelength / 4
        let crest2 = crest1 + wavelength
        scene.elements.append(.init(kind: .arrow, x: String(crest1), y: String(amplitude + 0.55), x2: String(crest2), y2: String(amplitude + 0.55), color: "accent"))
        scene.elements.append(.init(kind: .label, x: String((crest1 + crest2) / 2), y: String(amplitude + 0.85), text: "λ = \(w.number(wavelength))", color: "accent", anchor: "center"))
        let axisY = scene.elements.first(where: { $0.kind == .arrow || $0.kind == .line })?.y ?? "1"
        scene.elements.append(.init(kind: .arrow, x: String(crest1), y: axisY, x2: String(crest1), y2: String(amplitude), color: "second"))
        scene.elements.append(.init(kind: .label, x: String(crest1 + 0.35), y: String(amplitude / 2), text: "A = \(w.number(amplitude))", color: "second", anchor: "leading"))
        scene.parameters = [
            Self.slider("amplitude", label: "A", value: amplitude, min: 0.2, max: 3),
            Self.slider("wavelength", label: "λ", value: wavelength, min: 1, max: 8),
        ]
        scene.premade = self
        return scene
    }

    private func compileLens(title: String, language: String) -> Illustration? {
        let converging = params["converging"]?.bool ?? true
        let f = params["focal"]?.number ?? 2
        guard f > 0 else { return nil }
        let lensX = 5.0, axisY = 3.0
        let objectH = params["objectHeight"]?.number ?? 1.0
        let objectDistance = params["objectDistance"]?.number ?? params["do"]?.number ?? (2 * f)
        let objectX = lensX - objectDistance
        let doDist = objectDistance
        let atFocus = abs(doDist - f) < max(1e-6, 1e-4 * f)
        var elements: [Illustration.Element] = [
            .init(kind: .line, x: "1", y: String(axisY), x2: "9", y2: String(axisY), color: "muted"),
            .init(kind: .line, x: String(lensX), y: "1.2", x2: String(lensX), y2: "4.8", color: "white"),
            .init(kind: .arrow, x: String(lensX - 0.15), y: "2.2", x2: String(lensX - 0.55), y2: "2.6", color: "white"),
            .init(kind: .arrow, x: String(lensX + 0.15), y: "2.2", x2: String(lensX + 0.55), y2: "2.6", color: "white"),
            .init(kind: .arrow, x: String(lensX - 0.15), y: "3.8", x2: String(lensX - 0.55), y2: "3.4", color: "white"),
            .init(kind: .arrow, x: String(lensX + 0.15), y: "3.8", x2: String(lensX + 0.55), y2: "3.4", color: "white"),
            .init(kind: .label, x: String(lensX - f), y: String(axisY - 0.35), text: "F", color: "muted", anchor: "center"),
            .init(kind: .label, x: String(lensX + f), y: String(axisY - 0.35), text: "F′", color: "muted", anchor: "center"),
            .init(kind: .line, x: String(objectX), y: String(axisY), x2: String(objectX), y2: String(axisY + objectH), color: "accent"),
            .init(kind: .label, x: String(objectX - 0.15), y: String(axisY + objectH + 0.22), text: "objeto", color: "accent", anchor: "trailing"),
            .init(kind: .arrow, x: String(objectX), y: String(axisY + objectH), x2: String(lensX), y2: String(axisY + objectH), color: "accent"),
            .init(kind: .arrow, x: String(objectX), y: String(axisY + objectH), x2: String(lensX), y2: String(axisY), color: "accent", dashed: true),
        ]
        if converging, atFocus {
            let topY = axisY + objectH
            let exitX = 8.8
            let slope = -objectH / doDist
            let exitCentralY = axisY + (exitX - lensX) * slope
            let exitTopY = topY + (exitX - lensX) * slope
            elements.append(.init(kind: .arrow, x: String(lensX), y: String(axisY), x2: String(exitX), y2: String(exitCentralY), color: "accent"))
            elements.append(.init(kind: .arrow, x: String(lensX), y: String(topY), x2: String(exitX), y2: String(exitTopY), color: "accent"))
            elements.append(.init(kind: .label, x: "7.6", y: String(axisY - 0.55), text: "imagem no infinito", color: "second", anchor: "center"))
        } else {
            let di = converging ? 1 / (1 / f - 1 / doDist) : 1 / (1 / (-f) - 1 / doDist)
            let imageX = lensX + di
            let magnification = -di / doDist
            let imageH = objectH * magnification
            let real = converging && di > 0
            elements.append(.init(kind: .arrow, x: String(lensX), y: String(axisY + objectH), x2: String(imageX), y2: String(axisY + imageH), color: "second"))
            elements.append(.init(kind: .line, x: String(imageX), y: String(axisY), x2: String(imageX), y2: String(axisY + imageH), color: "second", dashed: real ? nil : true))
            let labelY = min(5.35, max(axisY + 0.35, axisY + imageH + (imageH >= 0 ? 0.18 : -0.28)))
            let labelX = imageX + (imageX > lensX ? 0.12 : -0.12)
            elements.append(.init(
                kind: .label, x: String(labelX), y: String(labelY), text: "imagem",
                color: "second", anchor: imageX > lensX ? "leading" : "trailing"
            ))
        }
        var scene = Illustration(title: title, width: 10, height: 6, parameters: [], elements: fitToCanvas(elements))
        scene.parameters = [Self.slider("objectDistance", label: "d₀", value: objectDistance, min: max(f * 0.55, 0.5), max: f * 4)]
        scene.premade = self
        return scene
    }

    private func compileOrbitalDiagram(title: String, language: String) -> Illustration? {
        guard let config = params["config"]?.string ?? params["electrons"]?.string else { return nil }
        let subshells = Self.parseElectronConfig(config)
        guard !subshells.isEmpty else { return nil }
        var canvas = FigureCanvas(language: language)
        let counts = subshells.map { Self.orbitalBoxCount($0.kind) }
        let layout = Self.orbitalLayout(boxCounts: counts)
        var boundaries: [Double] = [0]
        var time = 0.6
        for (position, shell) in subshells.enumerated() {
            let shown = Anim.after(time)
            let rowY = layout.rowY(layout.groups[position].row)
            for index in 0..<counts[position] {
                let x = layout.boxLeft(group: position, box: index)
                canvas.box(x, rowY, width: layout.boxWidth, height: layout.boxHeight, color: "white", visible: shown)
                canvas.label(Self.orbitalArrows(in: shell, box: index), x + layout.boxWidth / 2, rowY + layout.boxHeight / 2,
                             anchor: "center", color: "white", visible: shown)
            }
            canvas.label("\(shell.n)\(shell.kind)", layout.center(group: position, boxes: counts[position]), rowY - 0.45,
                         anchor: "center", color: "muted", visible: shown)
            boundaries.append(time + 0.35)
            time += 0.75
        }
        canvas.caption(canvas.say("Enchimento orbital (regra de Hund)", "Orbital filling (Hund's rule)"), row: 0, color: "accent", visible: Anim.after(0.2))
        canvas.recordSteps(boundaries)
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: time + 0.6)))
    }

    private func compileRuffini(title: String, language: String) -> Illustration? {
        guard let coeffs = params["coefficients"]?.asArray, coeffs.count >= 2,
              let root = params["root"]?.number else { return nil }
        let numbers = coeffs.compactMap(\.number)
        guard numbers.count == coeffs.count else { return nil }
        let division = Self.ruffiniDivide(coefficients: numbers, root: root)
        let w = words(language)
        var canvas = FigureCanvas(language: language)
        let left = 2.0, top = 5.0, row = 0.55
        // Columns narrow for a long polynomial (and widen for long numbers) so nothing runs off the right edge.
        let widest = Double((numbers + division.bottom + [division.remainder]).map { formatCoeff($0, w).count }.max() ?? 1)
        let col = min(max(0.85, widest * LabelBoard.charWidth + 0.25), 7.4 / Double(numbers.count))
        // Numbers wider than their column would be dropped one by one; let free-form drawing take over instead.
        guard widest * LabelBoard.charWidth + 0.08 <= col else { return nil }
        for (index, value) in numbers.enumerated() {
            canvas.label(formatCoeff(value, w), left + Double(index) * col, top, anchor: "center", color: "white")
        }
        canvas.label(formatCoeff(root, w), left - 0.9, top - row, anchor: "center", color: "accent")
        canvas.line(left - 1.15, top - row * 0.35, left + Double(numbers.count) * col, top - row * 0.35, color: "muted")
        let stepTime = 0.85
        var boundaries: [Double] = [0]
        for index in 1..<numbers.count {
            let begin = 0.5 + stepTime * Double(index - 1)
            let shown = Anim.after(begin)
            let product = division.bottom[index - 1] * root
            canvas.label(formatCoeff(product, w), left + Double(index) * col, top - row, anchor: "center", color: "muted", visible: shown)
            canvas.label(formatCoeff(division.bottom[index - 1], w), left + Double(index - 1) * col, top - 2 * row, anchor: "center", color: "white", visible: shown)
            boundaries.append(begin + 0.55)
        }
        let finish = 0.5 + stepTime * Double(numbers.count - 1)
        let done = Anim.after(finish)
        for (index, value) in division.bottom.enumerated() {
            canvas.label(formatCoeff(value, w), left + Double(index) * col, top - 2 * row, anchor: "center", color: "white", visible: done)
        }
        canvas.label(formatCoeff(division.remainder, w), left + Double(division.bottom.count) * col, top - 2 * row, anchor: "center", color: "accent", visible: done)
        canvas.box(left + Double(division.bottom.count) * col - 0.35, top - 2 * row - 0.35, width: 0.7, height: 0.7, color: "accent", dashed: true, visible: done)
        boundaries.append(finish + 0.55)
        canvas.caption(canvas.say("Resto = \(formatCoeff(division.remainder, w)): P(\(formatCoeff(root, w))) = \(formatCoeff(division.remainder, w))",
                                  "Remainder = \(formatCoeff(division.remainder, w)): P(\(formatCoeff(root, w))) = \(formatCoeff(division.remainder, w))"),
                       row: 1, color: "accent", visible: done)
        canvas.recordSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: finish + 1.2))
    }

    private func compileEquationSteps(title: String, language: String) -> Illustration? {
        guard let steps = params["steps"]?.asArray, !steps.isEmpty else { return nil }
        var canvas = FigureCanvas(language: language)
        var boundaries: [Double] = []
        var y = 5.2
        // Rows are 0.65 apart, tighter for a long derivation, but never closer than a label is tall.
        let pitch = min(0.65, steps.count > 1 ? 4.7 / Double(steps.count - 1) : 0.65)
        guard pitch >= LabelBoard.labelHeight + 0.02 else { return nil }
        let stepTime = 0.9
        for (index, entry) in steps.enumerated() {
            guard case .object(let object) = entry, let line = object["line"]?.string else { return nil }
            let highlight = object["highlight"]?.string.flatMap { $0.isEmpty ? nil : $0 }
            let begin = 0.35 + stepTime * Double(index)
            let shown = Anim.after(begin)
            // A note that would run into a long line goes after it instead of being dropped.
            let crowded = highlight.map { 1 + Double(line.count + $0.count) * LabelBoard.charWidth + 0.5 > 8.5 } ?? false
            canvas.label(crowded ? "\(line)   \(highlight ?? "")" : line, 1, y, anchor: "leading", color: highlight == nil ? "white" : "accent", visible: shown)
            if let highlight, !crowded {
                canvas.label(highlight, 8.5, y, anchor: "trailing", color: "second", visible: shown)
            }
            y -= pitch
            boundaries.append(begin + 0.4)
        }
        canvas.recordSteps(boundaries)
        let end = boundaries.last ?? 1
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.8))
    }

    private func compileStatsChart(title: String, language: String) -> Illustration? {
        let kind = params["kind"]?.string ?? "histogram"
        let w = words(language)
        if kind == "boxplot", let stats = params["stats"]?.asObject {
            guard let min = stats["min"]?.number, let q1 = stats["q1"]?.number,
                  let median = stats["median"]?.number, let q3 = stats["q3"]?.number, let max = stats["max"]?.number,
                  max > min else { return nil }
            let axisY = 3.0
            let scale = 7.0 / (max - min)
            func x(_ v: Double) -> String { String(1.5 + (v - min) * scale) }
            let cap = 0.22
            var elements: [Illustration.Element] = [
                .init(kind: .line, x: "1.2", y: String(axisY), x2: "9", y2: String(axisY), color: "muted"),
                .init(kind: .line, x: x(min), y: String(axisY), x2: x(q1), y2: String(axisY), color: "white"),
                .init(kind: .line, x: x(q3), y: String(axisY), x2: x(max), y2: String(axisY), color: "white"),
                .init(kind: .rect, x: x(q1), y: String(axisY - 0.4), w: String((q3 - q1) * scale), h: "0.8", color: "white"),
                .init(kind: .line, x: x(median), y: String(axisY - 0.45), x2: x(median), y2: String(axisY + 0.45), color: "accent"),
                .init(kind: .line, x: x(min), y: String(axisY - cap), x2: x(min), y2: String(axisY + cap), color: "white"),
                .init(kind: .line, x: x(max), y: String(axisY - cap), x2: x(max), y2: String(axisY + cap), color: "white"),
            ]
            for (value, name, lift) in [(min, "min", 0.52), (q1, "Q1", 0.72), (median, "med", 0.92), (q3, "Q3", 0.72), (max, "max", 0.52)] {
                elements.append(.init(kind: .label, x: x(value), y: String(axisY + lift), text: "\(name) \(w.number(value))", color: "muted", anchor: "center"))
            }
            return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
        }
        guard let bins = params["bins"]?.asArray, !bins.isEmpty else { return nil }
        let values = bins.compactMap(\.number)
        guard values.count == bins.count else { return nil }
        let peak = values.max() ?? 1
        let axisY = 1.0
        var elements: [Illustration.Element] = [
            .init(kind: .arrow, x: "1", y: String(axisY), x2: "9", y2: String(axisY), color: "muted"),
            .init(kind: .arrow, x: "1", y: String(axisY), x2: "1", y2: "5.2", color: "muted"),
        ]
        let barW = min(0.85, 7.5 / Double(values.count))
        for (index, value) in values.enumerated() {
            let h = max(0.12, 3.5 * value / peak)
            let x = 1.4 + Double(index) * (barW + 0.18)
            elements.append(.init(kind: .rect, x: String(x), y: String(axisY), w: String(barW), h: String(h), color: "accent"))
            elements.append(.init(kind: .label, x: String(x + barW / 2), y: String(axisY - 0.35), text: w.number(Double(index + 1)), color: "muted", anchor: "center"))
            elements.append(.init(kind: .label, x: String(x + barW / 2), y: String(axisY + h + 0.25), text: w.number(value), color: "white", anchor: "center"))
        }
        return Illustration(title: title, width: 10, height: 6, parameters: [], elements: elements)
    }
}

extension PremadeFigure {
    struct Subshell { var n: Int; var kind: String; var electrons: Int }

    static func parseElectronConfig(_ text: String) -> [Subshell] {
        let normalized = text.unicodeScalars.map { scalar -> Character in
            switch scalar.value {
            case 0x2070: return "0"
            case 0x00B9: return "1"
            case 0x00B2: return "2"
            case 0x00B3: return "3"
            case 0x2074: return "4"
            case 0x2075: return "5"
            case 0x2076: return "6"
            case 0x2077: return "7"
            case 0x2078: return "8"
            case 0x2079: return "9"
            default: return Character(scalar)
            }
        }
        let cleaned = String(normalized)
        let pattern = #"([1-7])\s*([spdf])\s*(\d{1,2})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(cleaned.startIndex..., in: cleaned)
        return regex.matches(in: cleaned, range: range).compactMap { match in
            guard let nR = Range(match.range(at: 1), in: cleaned), let kR = Range(match.range(at: 2), in: cleaned),
                  let eR = Range(match.range(at: 3), in: cleaned),
                  let n = Int(cleaned[nR]), let e = Int(cleaned[eR]) else { return nil }
            return Subshell(n: n, kind: String(cleaned[kR]), electrons: e)
        }
    }

    static func orbitalBoxCount(_ kind: String) -> Int { kind == "s" ? 1 : kind == "p" ? 3 : kind == "d" ? 5 : 7 }

    /// Where each subshell's boxes sit: side by side, wrapping to a new row (and shrinking a little) so a long
    /// configuration stays inside the 10-wide scene instead of running off the right edge.
    struct OrbitalLayout {
        var boxWidth: Double
        var boxHeight: Double
        var gap: Double
        var groups: [(left: Double, row: Int)]
        var rowCount: Int

        func rowY(_ row: Int) -> Double {
            switch rowCount {
            case 1: return 3.0
            case 2: return 3.85 - 1.7 * Double(row)
            default: return 4.05 - 1.55 * Double(row)
            }
        }

        func boxLeft(group: Int, box: Int) -> Double { groups[group].left + Double(box) * (boxWidth + gap) }

        /// The middle of the group's boxes, where its name goes.
        func center(group: Int, boxes: Int) -> Double {
            groups[group].left + (Double(boxes) * boxWidth + Double(boxes - 1) * gap) / 2
        }
    }

    static func orbitalLayout(boxCounts: [Int]) -> OrbitalLayout {
        let left = 1.0, right = 9.4, groupGap = 0.25
        var scale = 1.0
        while true {
            let width = 0.55 * scale, gap = 0.12 * scale
            var groups: [(left: Double, row: Int)] = []
            var x = left, row = 0
            for count in boxCounts {
                let span = Double(count) * width + Double(count - 1) * gap
                if x > left, x + span > right {
                    row += 1
                    x = left
                }
                groups.append((x, row))
                x += span + groupGap
            }
            if row < 3 || scale <= 0.5 {
                return OrbitalLayout(boxWidth: width, boxHeight: row >= 2 ? 0.8 : 0.9, gap: gap, groups: groups, rowCount: min(row + 1, 3))
            }
            scale -= 0.1
        }
    }

    static func orbitalArrows(in shell: Subshell, box: Int) -> String {
        var remaining = shell.electrons
        var boxes: [[String]] = []
        let count = orbitalBoxCount(shell.kind)
        for _ in 0..<count { boxes.append([]) }
        while remaining > 0 {
            var placed = false
            for index in boxes.indices where boxes[index].count < 1 {
                boxes[index].append("↑"); remaining -= 1; placed = true
                if remaining == 0 { break }
            }
            if remaining == 0 { break }
            for index in boxes.indices where boxes[index].count == 1 {
                boxes[index].append("↓"); remaining -= 1; placed = true
                if remaining == 0 { break }
            }
            if !placed { break }
        }
        return boxes[box].joined()
    }

    static func ruffiniDivide(coefficients: [Double], root: Double) -> (work: [Double], bottom: [Double], remainder: Double) {
        guard let first = coefficients.first else { return ([], [], 0) }
        var work: [Double] = [first]
        for index in 1..<coefficients.count {
            work.append(coefficients[index] + root * work[index - 1])
        }
        let remainder = work.removeLast()
        return (work, work, remainder)
    }

    private func formatCoeff(_ value: Double, _ words: TemplateWords) -> String {
        let text = abs(value - value.rounded()) < 1e-9 ? String(Int(value.rounded())) : words.number(value)
        return value < 0 ? "−\(text.replacingOccurrences(of: "-", with: ""))" : text
    }
}
