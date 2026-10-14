//
//  PremadeFigureAnimatedCalculus.swift
//  LearnLayer
//

import Foundation

// MARK: - Numerics the figures and their tests share

extension PremadeFigure {
    /// The limit of f at `a` from one side (−1 left, +1 right), ±∞ when it grows without bound, nil when it does not settle.
    static func lateralLimit(of function: PlottedFunction, at a: Double, side: Double, scale: Double = 1) -> Double? {
        let values = [1e-2, 1e-3, 1e-4, 1e-5, 1e-6].map { function.value(a + side * $0 * scale) }
        guard values.allSatisfy({ !$0.isNaN }) else { return nil }
        let last = values[4], previous = values[3]
        if abs(last) > 1e4, last * previous > 0, abs(last) > abs(previous) * 5 { return last > 0 ? .infinity : -.infinity }
        guard last.isFinite, previous.isFinite, abs(last - previous) <= 1e-3 * max(1, abs(last)) else { return nil }
        return (last * 1e4).rounded() / 1e4
    }

    /// f′(a) by a central difference, nil where f is not differentiable (its two one-sided slopes differ) or undefined.
    static func derivative(of function: PlottedFunction, at a: Double) -> Double? {
        let h = 1e-5 * max(1, abs(a))
        let slope = (function.value(a + h) - function.value(a - h)) / (2 * h)
        let towards = 1e-6 * max(1, abs(a))
        let value = function.value(a)
        let right = (function.value(a + towards) - value) / towards, left = (value - function.value(a - towards)) / towards
        guard slope.isFinite, right.isFinite, left.isFinite, abs(right - left) <= 1e-3 * max(1, abs(slope)) else { return nil }
        return (slope * 1e6).rounded() / 1e6
    }

    /// ∫ f over [a, b] by Simpson's rule.
    static func integral(_ function: PlottedFunction, a: Double, b: Double, intervals: Int = 400) -> Double? {
        let count = intervals - intervals % 2
        let h = (b - a) / Double(count)
        var total = function.value(a) + function.value(b)
        for index in 1..<count {
            total += function.value(a + h * Double(index)) * (index % 2 == 0 ? 2 : 4)
        }
        let result = total * h / 3
        return result.isFinite ? result : nil
    }

    /// Σ f(xᵢ)·Δx over n equal rectangles; the rule is "left", "right" or "midpoint".
    static func riemannSum(_ function: PlottedFunction, a: Double, b: Double, n: Int, rule: String) -> Double? {
        guard n > 0, b > a else { return nil }
        let dx = (b - a) / Double(n)
        var total = 0.0
        for index in 0..<n {
            let sample = rectangleSample(a: a, dx: dx, index: index, rule: rule)
            total += function.value(sample) * dx
        }
        return total.isFinite ? total : nil
    }

    static func rectangleSample(a: Double, dx: Double, index: Int, rule: String) -> Double {
        switch rule {
        case "right": return a + dx * Double(index + 1)
        case "midpoint": return a + dx * (Double(index) + 0.5)
        default: return a + dx * Double(index)
        }
    }

    /// Volume of the solid made by turning f around the x axis (discs): π ∫ f².
    static func revolutionVolume(_ function: PlottedFunction, a: Double, b: Double) -> Double? {
        guard let squares = PlottedFunction("(\(function.text(replacing: "x")))^2"),
              let area = integral(squares, a: a, b: b) else { return nil }
        return Double.pi * area
    }

    static func logBase(_ base: Double, _ x: Double) -> Double { log(x) / log(base) }

    /// The Maclaurin coefficients c₀…c_degree of a known function, nil for an unknown name.
    static func taylorCoefficients(_ name: String, degree: Int) -> [Double]? {
        guard degree >= 0 else { return nil }
        var factorial = 1.0
        var coefficients: [Double] = []
        for k in 0...degree {
            if k > 1 { factorial *= Double(k) }
            let odd = k % 2 == 1
            let sign = ((k / 2) % 2 == 0) ? 1.0 : -1.0
            switch name {
            case "exp": coefficients.append(1 / factorial)
            case "sin": coefficients.append(odd ? sign / factorial : 0)
            case "cos": coefficients.append(odd ? 0 : sign / factorial)
            case "ln1p": coefficients.append(k == 0 ? 0 : (k % 2 == 1 ? 1 : -1) / Double(k))
            case "geometric": coefficients.append(1)
            case "atan": coefficients.append(odd ? sign / Double(k) : 0)
            default: return nil
            }
        }
        return coefficients
    }

    /// Known function names, from the way the model may write them.
    static func taylorName(_ text: String) -> String? {
        let compact = text.lowercased().replacingOccurrences(of: " ", with: "")
        switch compact {
        case "exp", "exp(x)", "e^x": return "exp"
        case "sin", "sin(x)", "sen", "sen(x)": return "sin"
        case "cos", "cos(x)": return "cos"
        case "ln1p", "ln(1+x)", "log(1+x)": return "ln1p"
        case "geometric", "1/(1-x)": return "geometric"
        case "atan", "atan(x)", "arctan(x)": return "atan"
        default: return nil
        }
    }

    private static let taylorTargets: [String: (text: String, low: Double, high: Double)] = [
        "exp": ("exp(x)", -3, 3), "sin": ("sin(x)", -4.5, 4.5), "cos": ("cos(x)", -4.5, 4.5),
        "ln1p": ("ln(1+x)", -0.9, 3), "geometric": ("1/(1-x)", -1.9, 0.9), "atan": ("atan(x)", -3, 3),
    ]

    static func subscripted(_ value: Int) -> String {
        let digits = Array("₀₁₂₃₄₅₆₇₈₉")
        return String(String(value).compactMap { $0.wholeNumberValue.map { digits[$0] } })
    }

    // MARK: Limits

    func compileLimitApproach(title: String, language: String) -> Illustration? {
        guard let function = PlottedFunction(textParam("f")), let a = numberParam("a") else { return nil }
        let half = numberParam("width") ?? 2
        let side = textParam("side") ?? "both"
        guard half > 0, ["both", "left", "right"].contains(side) else { return nil }
        let xLow = numberParam("xMin") ?? a - half, xHigh = numberParam("xMax") ?? a + half
        guard xLow < a, a < xHigh else { return nil }
        let scale = min(a - xLow, xHigh - a)
        let left = side == "right" ? nil : Self.lateralLimit(of: function, at: a, side: -1, scale: scale)
        let right = side == "left" ? nil : Self.lateralLimit(of: function, at: a, side: 1, scale: scale)
        let atPoint = function.value(a)
        let frame = PremadeFrame.fitting([function], xLow: xLow, xHigh: xHigh, include: [left, right].compactMap { $0 }.filter(\.isFinite))
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        canvas.plot(function, in: frame, from: xLow, to: xHigh)

        let end = 5.0
        let progress = Anim.ramp(0.8, end)
        func approach(from direction: Double, color: String) {
            let x = "\(Anim.lit(a)) + \(Anim.lit(direction * 0.85 * scale))*(1-0.97*\(progress))"
            let worldX = frame.xText(x)
            let worldY = Anim.clamp(frame.yText(function.text(replacing: x)), frame.bottom, frame.top)
            canvas.line(worldX, worldY, worldX, frame.axisY, color: "muted", dashed: true)
            canvas.line(worldX, worldY, frame.axisX, worldY, color: "muted", dashed: true)
            canvas.dot(worldX, worldY, color: color)
        }
        if side != "right" { approach(from: -1, color: "accent") }
        if side != "left" { approach(from: 1, color: "second") }

        // The point the limit is about: open where f does not take the limit's value.
        for limit in [left, right].compactMap({ $0 }) where limit.isFinite && frame.contains(y: limit) {
            canvas.ring(frame.x(a), frame.y(limit), radius: 0.06, color: "white")
        }
        if atPoint.isFinite, frame.contains(y: atPoint) {
            canvas.dot(frame.x(a), frame.y(atPoint), color: "white")
        }
        let shown = Anim.after(end)
        let text = { (limit: Double?) -> String in
            guard let limit else { return canvas.say("não existe", "does not exist") }
            if limit.isInfinite { return limit > 0 ? "+∞" : "−∞" }
            return canvas.number(limit)
        }
        let target = canvas.number(a)
        let agree = side == "both" && left != nil && right != nil && Self.sameLimit(left, right)
        if side == "both", !agree {
            canvas.caption("lim x→\(target)⁻ f(x) = \(text(left))", row: 0, color: "accent", visible: shown)
            canvas.caption("lim x→\(target)⁺ f(x) = \(text(right))", row: 1, color: "second", visible: shown)
        } else {
            let mark = side == "left" ? "⁻" : side == "right" ? "⁺" : ""
            canvas.caption("lim x→\(target)\(mark) f(x) = \(text(left ?? right))", row: 0, color: "accent", visible: shown)
        }
        canvas.recordSteps([0, 0.8, end, end + 0.2])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1)))
    }

    static func sameLimit(_ a: Double?, _ b: Double?) -> Bool {
        guard let a, let b else { return false }
        if a.isInfinite || b.isInfinite { return a == b }
        return abs(a - b) <= 1e-3 * max(1, abs(a))
    }

    // MARK: Tangent line

    func compileTangentLine(title: String, language: String) -> Illustration? {
        guard let function = PlottedFunction(textParam("f")), let a = numberParam("a") else { return nil }
        let half = numberParam("width") ?? 2
        let xLow = numberParam("xMin") ?? a - half, xHigh = numberParam("xMax") ?? a + half
        guard half > 0, xLow < a, a < xHigh else { return nil }
        let h0 = numberParam("h") ?? (xHigh - a) * 0.8
        let fa = function.value(a), fq = function.value(a + h0)
        guard h0 != 0, a + h0 > xLow, a + h0 < xHigh, fa.isFinite, fq.isFinite,
              let slope = Self.derivative(of: function, at: a) else { return nil }
        let frame = PremadeFrame.fitting([function], xLow: xLow, xHigh: xHigh, include: [fa, fq])
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        canvas.plot(function, in: frame, from: xLow, to: xHigh)

        let end = 5.0
        let x = "\(Anim.lit(a)) + \(Anim.lit(h0))*(1-0.97*\(Anim.ramp(0.8, end)))"
        let qx = frame.xText(x), qy = frame.yText(function.text(replacing: x))
        canvas.line(frame.x(a), frame.y(fa), qx, qy, color: "second")
        canvas.dot(qx, qy, color: "second")

        // The tangent, cut where it leaves the frame.
        var low = xLow, high = xHigh
        if abs(slope) > 1e-9 {
            let atBottom = a + (frame.yLow - fa) / slope, atTop = a + (frame.yHigh - fa) / slope
            low = max(low, min(atBottom, atTop))
            high = min(high, max(atBottom, atTop))
        }
        let shown = Anim.after(end)
        canvas.line(frame.x(low), frame.y(fa + slope * (low - a)), frame.x(high), frame.y(fa + slope * (high - a)), color: "accent", visible: shown)
        canvas.dot(frame.x(a), frame.y(fa), color: "accent")
        // Clear of the axis tick numbers (a "1" beside the "P" reads as "1 P"), above the point first.
        canvas.labelBeside("P", frame.x(a), frame.y(fa), color: "accent", clearance: 0.2)
        canvas.caption(canvas.say("declive da tangente: f′(\(canvas.number(a))) = \(canvas.number(slope))",
                                  "tangent slope: f′(\(canvas.number(a))) = \(canvas.number(slope))"),
                       row: 0, color: "accent", visible: Anim.after(end + 0.3))
        let parameters = [Self.slider("a", label: "a", value: a, min: xLow + 0.05, max: xHigh - 0.05)]
        canvas.recordSteps([0, 0.8, end, end + 0.3])
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 1), parameters: parameters))
    }

    // MARK: Taylor polynomials

    func compileTaylor(title: String, language: String) -> Illustration? {
        guard let name = Self.taylorName(textParam("function") ?? textParam("f") ?? ""),
              let target = Self.taylorTargets[name] else { return nil }
        let degrees = (numbersParam("degrees") ?? [1, 3, 5]).map { Int($0) }
        guard (1...4).contains(degrees.count), degrees.allSatisfy({ (0...12).contains($0) }) else { return nil }
        let xLow = numberParam("xMin") ?? target.low, xHigh = numberParam("xMax") ?? target.high
        guard xLow < xHigh, let function = PlottedFunction(target.text) else { return nil }
        var polynomials: [(degree: Int, function: PlottedFunction)] = []
        for degree in degrees {
            guard let coefficients = Self.taylorCoefficients(name, degree: degree) else { return nil }
            let terms = coefficients.enumerated().filter { $0.element != 0 }.map { "\(Anim.lit($0.element))*x^\($0.offset)" }
            guard let polynomial = PlottedFunction(terms.isEmpty ? "0" : terms.joined(separator: "+")) else { return nil }
            polynomials.append((degree, polynomial))
        }
        let frame = PremadeFrame.fitting([function], xLow: xLow, xHigh: xHigh)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        canvas.plot(function, in: frame, from: xLow, to: xHigh, color: "white", start: 0.4, end: 1.8)
        canvas.label("f", 1.6, 5.5, anchor: "leading", color: "white", visible: Anim.after(0.4))
        let colors = ["accent", "second", "white", "muted"]
        var time = 2.0
        for (index, polynomial) in polynomials.enumerated() {
            let color = colors[index]
            canvas.plot(polynomial.function, in: frame, from: xLow, to: xHigh, color: color, dashed: index >= 2,
                        start: time, end: time + 1.3)
            canvas.label("P" + Self.subscripted(polynomial.degree), 2.3 + 0.9 * Double(index), 5.5, anchor: "leading",
                         color: color == "muted" ? "accent" : color, visible: Anim.after(time))
            time += 1.5
        }
        canvas.label(canvas.say("Polinómios de Maclaurin", "Maclaurin polynomials"), 9.6, 5.5, anchor: "trailing", color: "white", visible: Anim.after(0.4))
        var boundaries: [Double] = [0, 1.8]
        var mark = 2.0
        for _ in polynomials {
            boundaries.append(mark + 1.3)
            mark += 1.5
        }
        canvas.recordSteps(boundaries)
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: time)))
    }

    // MARK: Riemann sums

    func compileRiemann(title: String, language: String) -> Illustration? {
        guard let function = PlottedFunction(textParam("f")), let a = numberParam("a"), let b = numberParam("b"), b > a else { return nil }
        let n = Int(numberParam("n") ?? 6)
        let rule = textParam("rule") ?? "left"
        guard (1...24).contains(n), ["left", "right", "midpoint"].contains(rule),
              let sum = Self.riemannSum(function, a: a, b: b, n: n, rule: rule),
              let exact = Self.integral(function, a: a, b: b) else { return nil }
        let dx = (b - a) / Double(n)
        let heights = (0..<n).map { function.value(Self.rectangleSample(a: a, dx: dx, index: $0, rule: rule)) }
        let pad = (b - a) * 0.08
        let frame = PremadeFrame.fitting([function], xLow: a - pad, xHigh: b + pad, include: heights + [0])
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        canvas.plot(function, in: frame, from: a - pad, to: b + pad)
        let step = 3.6 / Double(n)
        for (index, height) in heights.enumerated() {
            canvas.box(frame.x(a + dx * Double(index)), frame.y(0), width: dx * frame.kx, height: height * frame.ky,
                       color: "accent", visible: Anim.after(0.6 + step * Double(index)))
        }
        let end = 0.6 + 3.6
        let ruleName = canvas.say(rule == "left" ? "esquerda" : rule == "right" ? "direita" : "ponto médio",
                                  rule == "midpoint" ? "midpoint" : rule)
        canvas.caption(canvas.say("Soma (n = \(n), \(ruleName)): \(canvas.number(sum))", "Sum (n = \(n), \(ruleName)): \(canvas.number(sum))"),
                       row: 0, color: "accent", visible: Anim.after(end))
        canvas.caption(canvas.say("Integral: \(canvas.number(exact))", "Integral: \(canvas.number(exact))"),
                       row: 1, color: "white", visible: Anim.after(end))
        var boundaries: [Double] = [0]
        for index in 0..<n { boundaries.append(0.6 + step * Double(index + 1)) }
        boundaries.append(end)
        let parameters = [Self.slider("n", label: "n", value: Double(n), min: 1, max: 24)]
        canvas.recordSteps(boundaries)
        return tagged(canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6), parameters: parameters))
    }

    // MARK: Solid of revolution

    func compileRevolution(title: String, language: String) -> Illustration? {
        guard let function = PlottedFunction(textParam("f")), let a = numberParam("a"), let b = numberParam("b"), b > a else { return nil }
        var peak = 0.0
        for index in 0...100 {
            let value = function.value(a + (b - a) * Double(index) / 100)
            guard value.isFinite, value >= -1e-9 else { return nil }
            peak = max(peak, value)
        }
        guard peak > 1e-9, let volume = Self.revolutionVolume(function, a: a, b: b) else { return nil }
        let pad = (b - a) * 0.1
        let frame = PremadeFrame(xLow: a - pad, xHigh: b + pad, yLow: -peak * 1.2, yHigh: peak * 1.2)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame, ticks: false)
        canvas.plot(function, in: frame, from: a, to: b, color: "white", start: 0.5, end: 2.0)
        if let mirror = PlottedFunction("-(\(function.text(replacing: "x")))") {
            canvas.plot(mirror, in: frame, from: a, to: b, color: "muted", start: 0.5, end: 2.0)
        }
        let discs = 8
        for index in 0..<discs {
            let x = a + (b - a) * (Double(index) + 0.5) / Double(discs)
            let radius = function.value(x) * frame.ky
            guard radius > 0.02 else { continue }
            canvas.curve(x: "\(Anim.n(frame.x(x))) + 0.14*cos(s)", y: "\(Anim.n(frame.y(0))) + \(Anim.n(radius))*sin(s)",
                         from: "0", to: Anim.n(2 * Double.pi), color: "accent", visible: Anim.after(2.2 + 0.4 * Double(index)))
        }
        let end = 2.2 + 0.4 * Double(discs)
        canvas.caption("V = π∫ f(x)² dx = \(canvas.number(volume))", row: 0, color: "accent", visible: Anim.after(end))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6))
    }

    // MARK: Exponential and logarithm

    func compileExpLog(title: String, language: String) -> Illustration? {
        let isE = textParam("base").map { $0.lowercased() == "e" } ?? (params["base"] == nil)
        let base = isE ? M_E : (numberParam("base") ?? 0)
        guard base > 0, abs(base - 1) > 1e-9 else { return nil }
        let growth = isE ? "exp(x)" : "\(Anim.lit(base))^x"
        let inverse = isE ? "ln(x)" : "ln(x)/ln(\(Anim.lit(base)))"
        guard let exponential = PlottedFunction(growth), let logarithm = PlottedFunction(inverse) else { return nil }
        // One unit is the same length on both axes, so the mirror line really is y = x.
        let frame = PremadeFrame(xLow: -2, xHigh: 3, yLow: -1.5, yHigh: 2.15, left: 2.7, right: 7.7)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        canvas.plot(exponential, in: frame, from: frame.xLow, to: frame.xHigh, color: "white", start: 0.5, end: 2.3)
        let low = max(frame.xLow, frame.yLow), high = min(frame.xHigh, frame.yHigh)
        let mirrorEnd = "\(Anim.n(frame.x(low))) + \(Anim.n(frame.x(high) - frame.x(low)))*\(Anim.ramp(2.5, 3.2))"
        let mirrorTop = "\(Anim.n(frame.y(low))) + \(Anim.n(frame.y(high) - frame.y(low)))*\(Anim.ramp(2.5, 3.2))"
        canvas.line(frame.x(low), frame.y(low), mirrorEnd, mirrorTop, color: "muted", dashed: true)
        canvas.plot(logarithm, in: frame, from: 1e-4, to: frame.xHigh, color: "accent", start: 3.4, end: 5.2)
        let marks = Anim.after(5.2)
        let separator = canvas.words.decimalComma ? "; " : ", "
        canvas.dot(frame.x(0), frame.y(1), color: "white", visible: marks)
        canvas.dot(frame.x(1), frame.y(0), color: "accent", visible: marks)
        canvas.labelBeside("(0\(separator)1)", frame.x(0), frame.y(1), color: "white", visible: marks)
        canvas.labelBeside("(1\(separator)0)", frame.x(1), frame.y(0), color: "accent", visible: marks)
        let baseText = isE ? "e" : canvas.number(base)
        let growthLabel = isE ? "eˣ" : "\(baseText)ˣ"
        let logLabel = isE ? "ln x" : (base == base.rounded() && base < 10 ? "log" + Self.subscripted(Int(base)) + " x" : "log_\(baseText) x")
        let topX = min(frame.xHigh - 0.4, Self.logBase(base, frame.yHigh * 0.9))
        let rightY = Self.logBase(base, frame.xHigh - 0.3)
        let growthAt = base > 1 ? topX : max(frame.xLow + 0.4, Self.logBase(base, frame.yHigh * 0.9))
        canvas.labelBeside(growthLabel, frame.x(growthAt), frame.y(pow(base, growthAt)), color: "white", visible: Anim.after(2.3))
        canvas.labelBeside(logLabel, frame.x(frame.xHigh - 0.3), frame.y(rightY), color: "accent", visible: Anim.after(5.2))
        canvas.caption(canvas.say("y = x é o eixo de simetria", "y = x is the mirror line"), row: 0, color: "white", visible: Anim.after(3.2))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: 5.8))
    }
}
