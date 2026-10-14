//
//  PremadeFigureBatch3Math.swift
//  LearnLayer
//

import Foundation

// MARK: - Numerics shared by the maths figures and their tests

extension PremadeFigure {
    /// Sorted values with the near-duplicates removed.
    static func uniqueSorted(_ values: [Double], tolerance: Double = 1e-6) -> [Double] {
        var unique: [Double] = []
        for value in values.sorted() where unique.last.map({ abs($0 - value) > tolerance }) ?? true { unique.append(value) }
        return unique
    }

    /// Where f(x) = level inside [a, b]: sign changes found by sampling, then bisected;
    /// a point where the graph only touches the level (a double root) is found as a minimum of |f − level|.
    static func solutions(of function: PlottedFunction, equals level: Double, from a: Double, to b: Double, samples: Int = 1200) -> [Double] {
        guard b > a else { return [] }
        var found: [Double] = []
        let step = (b - a) / Double(samples)
        let xs = (0...samples).map { $0 == samples ? b : a + step * Double($0) }
        let gs = xs.map { function.value($0) - level }
        let scale = max(1, abs(level), gs.filter(\.isFinite).map(abs).max() ?? 1)
        for index in 0...samples where gs[index] == 0 { found.append(xs[index]) }
        for index in 1...samples {
            let low = gs[index - 1], high = gs[index]
            guard low.isFinite, high.isFinite, low * high < 0 else { continue }
            var lowX = xs[index - 1], highX = xs[index], lowValue = low
            for _ in 0..<60 {
                let middle = (lowX + highX) / 2
                let middleValue = function.value(middle) - level
                if lowValue * middleValue <= 0 { highX = middle } else { lowX = middle; lowValue = middleValue }
            }
            found.append((lowX + highX) / 2)
        }
        // A touch: |g| has a local minimum that is zero although g keeps its sign.
        if samples >= 2 {
            for index in 1..<samples {
                let before = gs[index - 1], here = gs[index], after = gs[index + 1]
                guard before.isFinite, here.isFinite, after.isFinite, before * here > 0, here * after > 0,
                      abs(here) <= abs(before), abs(here) < abs(after) else { continue }
                var lowX = xs[index - 1], highX = xs[index + 1]
                for _ in 0..<100 {
                    let first = lowX + (highX - lowX) / 3, second = highX - (highX - lowX) / 3
                    if abs(function.value(first) - level) < abs(function.value(second) - level) { highX = second } else { lowX = first }
                }
                let x = (lowX + highX) / 2
                if abs(function.value(x) - level) < 1e-7 * scale { found.append(x) }
            }
        }
        return uniqueSorted(found, tolerance: 1e-4)
    }

    /// The solutions of |f(x)| = k: f(x) = k or f(x) = −k. None when k < 0.
    static func modulusSolutions(_ function: PlottedFunction, k: Double, from a: Double, to b: Double) -> [Double] {
        guard k >= 0 else { return [] }
        var all = solutions(of: function, equals: k, from: a, to: b)
        if k > 0 { all += solutions(of: function, equals: -k, from: a, to: b) }
        return uniqueSorted(all)
    }

    // MARK: Modulus

    func compileModulus(title: String, language: String) -> Illustration? {
        guard let fText = textParam("f"), let function = PlottedFunction(fText),
              let absolute = PlottedFunction("abs(\(fText))") else { return nil }
        let xLow = numberParam("xMin") ?? -5, xHigh = numberParam("xMax") ?? 5
        guard xLow < xHigh, xHigh - xLow <= 200 else { return nil }
        let k = numberParam("k")
        if let k, abs(k) > 1e4 { return nil }
        let values = (0...240).map { function.value(xLow + (xHigh - xLow) * Double($0) / 240) }
        guard values.allSatisfy(\.isFinite), let maxAbs = values.map(abs).max(), let lowest = values.min(),
              maxAbs > 1e-9, maxAbs < 1e6 else { return nil }
        let top = max(maxAbs, k ?? 0)
        let frame = PremadeFrame(xLow: xLow, xHigh: xHigh, yLow: min(lowest, 0) - 0.12 * top, yHigh: top * 1.12)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)

        // Step 1: the graph of f. Step 2: |f|, the negative part reflected in the x axis.
        let fName = "f(x) = " + Self.prettyExpression(fText, decimalComma: canvas.words.decimalComma)
        canvas.label(fName, 1.5, 5.5, anchor: "leading", color: "muted", visible: Anim.after(0.4))
        let absoluteX = 1.5 + Double(fName.count) * LabelBoard.charWidth + 0.5
        canvas.label("y = |f(x)|", absoluteX, 5.5, anchor: "leading", color: "white", visible: Anim.after(1.9))
        canvas.plot(function, in: frame, from: xLow, to: xHigh, color: "muted", dashed: true, start: 0.4, end: 1.6)
        let zeros = Self.solutions(of: function, equals: 0, from: xLow, to: xHigh)
        let breaks = [xLow] + zeros.filter { $0 > xLow + 1e-9 && $0 < xHigh - 1e-9 } + [xHigh]
        let span = xHigh - xLow
        for index in 1..<breaks.count where breaks[index] - breaks[index - 1] > 1e-9 {
            let p = breaks[index - 1], q = breaks[index]
            let color = function.value((p + q) / 2) >= 0 ? "white" : "accent"
            canvas.plot(absolute, in: frame, from: p, to: q, color: color,
                        start: 1.9 + 1.4 * (p - xLow) / span, end: 1.9 + 1.4 * (q - xLow) / span)
        }
        for zero in zeros where frame.contains(x: zero) {
            canvas.dot(frame.x(zero), frame.axisY, color: "white", visible: Anim.after(3.4))
        }
        var boundaries: [Double] = [0, 1.7, 3.5]
        var end = 3.5
        let note = canvas.say("Onde f(x) < 0, o gráfico reflete-se no eixo Ox: |f(x)| ≥ 0",
                              "Where f(x) < 0 the graph is reflected in the x axis: |f(x)| ≥ 0")

        // Step 3 (when k is given): the line y = k and the points where it meets |f|.
        var parameters: [Illustration.Parameter] = []
        if let k {
            let found = Self.modulusSolutions(function, k: k, from: xLow, to: xHigh)
            let lineStart = 4.4, firstDot = 5.0
            canvas.caption(note, row: 1, color: "white", visible: Anim.window(1.9, lineStart))
            canvas.line(frame.left, frame.y(k), frame.right, frame.y(k), color: "second", dashed: true, visible: Anim.after(lineStart))
            canvas.labelBeside("y = \(canvas.number(k))", frame.right - 0.1, frame.y(k), color: "second", visible: Anim.after(lineStart))
            for (index, x) in found.enumerated() {
                let shown = Anim.after(firstDot + 0.3 * Double(index))
                canvas.line(frame.x(x), frame.axisY, frame.x(x), frame.y(k), color: "second", dashed: true, visible: shown)
                canvas.dot(frame.x(x), frame.y(k), color: "second", visible: shown)
            }
            end = firstDot + 0.3 * Double(found.count) + 0.2
            let result: String
            if found.isEmpty {
                result = canvas.say("|f(x)| = \(canvas.number(k)) não tem soluções", "|f(x)| = \(canvas.number(k)) has no solution")
            } else {
                result = "|f(x)| = \(canvas.number(k))  ⇒  " + canvas.list(found.map { "x = \(canvas.number($0))" })
            }
            canvas.caption(result, row: 1, color: "second", visible: Anim.after(firstDot), claim: false)
            boundaries += [lineStart + 0.1, end]
            parameters = [Self.slider("k", label: "k", value: k, min: min(0, k), max: top)]
        } else {
            canvas.caption(note, row: 1, color: "white", visible: Anim.after(1.9))
        }
        canvas.recordSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6), parameters: parameters)
    }
}
