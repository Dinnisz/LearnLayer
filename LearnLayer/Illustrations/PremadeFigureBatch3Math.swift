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

// MARK: - Bolzano's theorem

extension PremadeFigure {
    struct BisectionStep: Equatable {
        var mid: Double
        var valueAtMid: Double
        var low: Double
        var high: Double
    }

    /// Halves [a, b] `count` times, keeping the half where f changes sign. Nil unless f(a) and f(b) have opposite signs.
    static func bisection(_ function: PlottedFunction, a: Double, b: Double, count: Int) -> [BisectionStep]? {
        guard a < b, count >= 1 else { return nil }
        var low = a, high = b
        let fa = function.value(a), fb = function.value(b)
        guard fa.isFinite, fb.isFinite, fa * fb < 0 else { return nil }
        var lowValue = fa
        var steps: [BisectionStep] = []
        for _ in 0..<count {
            let mid = (low + high) / 2
            let value = function.value(mid)
            guard value.isFinite else { return nil }
            if value == 0 {
                low = mid; high = mid
            } else if lowValue * value < 0 {
                high = mid
            } else {
                low = mid; lowValue = value
            }
            steps.append(BisectionStep(mid: mid, valueAtMid: value, low: low, high: high))
            if value == 0 { break }
        }
        return steps
    }

    func compileBolzano(title: String, language: String) -> Illustration? {
        guard let function = PlottedFunction(textParam("f")), let a = numberParam("a"), let b = numberParam("b"), a < b,
              b - a <= 1e4 else { return nil }
        let iterations = Int(numberParam("n") ?? 4)
        guard (1...6).contains(iterations) else { return nil }
        let samples = (0...240).map { function.value(a + (b - a) * Double($0) / 240) }
        guard samples.allSatisfy(\.isFinite), let high = samples.max(), let low = samples.min(), high - low > 1e-9 else { return nil }
        // A continuous function does not jump: a pole between the ends is not Bolzano's case.
        var biggestJump = 0.0
        for index in 1..<samples.count { biggestJump = max(biggestJump, abs(samples[index] - samples[index - 1])) }
        guard biggestJump < 0.6 * (high - low) else { return nil }
        let fa = samples[0], fb = samples[240]
        guard fa * fb < 0, let steps = Self.bisection(function, a: a, b: b, count: iterations),
              let last = steps.last else { return nil }

        let pad = 0.12 * (b - a), margin = 0.1 * (high - low)
        let frame = PremadeFrame(xLow: a - pad, xHigh: b + pad, yLow: min(low, 0) - margin, yHigh: max(high, 0) + margin,
                                 bottom: 2.1, top: 5.0)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        // Step 3: the theorem. Written first so that nothing else takes its place.
        let separator = canvas.words.decimalComma ? "; " : ", "
        let interval = "[\(canvas.number(a))\(separator)\(canvas.number(b))]"
        canvas.caption(canvas.say("f contínua em \(interval), f(a)·f(b) < 0 ⇒ ∃ c ∈ ]a, b[: f(c) = 0",
                                  "f continuous on \(interval), f(a)·f(b) < 0 ⇒ ∃ c ∈ ]a, b[: f(c) = 0"),
                       row: 0, color: "white", visible: Anim.after(3.1))
        let first = 3.9, gap = 0.9
        let finalStart = first + gap * Double(steps.count)
        canvas.caption(canvas.say("Após \(steps.count) bisseções: c ∈ [\(canvas.number(last.low, digits: 5))\(separator)\(canvas.number(last.high, digits: 5))]",
                                  "After \(steps.count) halvings: c ∈ [\(canvas.number(last.low, digits: 5))\(separator)\(canvas.number(last.high, digits: 5))]"),
                       row: 1, color: "accent", visible: Anim.after(finalStart))
        canvas.plot(function, in: frame, from: a - pad, to: b + pad, color: "white", start: 0.4, end: 1.6)

        // Step 2: the signs at both ends.
        let shownEnds = Anim.after(1.9)
        for (x, value) in [(a, fa), (b, fb)] {
            let color = value < 0 ? "second" : "accent"
            canvas.line(frame.x(x), frame.axisY, frame.x(x), frame.y(value), color: color, dashed: true, visible: shownEnds)
            canvas.dot(frame.x(x), frame.y(value), color: color, visible: shownEnds)
        }
        canvas.labelBeside("f(a) = \(canvas.number(fa))", frame.x(a), frame.y(fa), color: fa < 0 ? "second" : "accent", visible: shownEnds)
        canvas.labelBeside("f(b) = \(canvas.number(fb))", frame.x(b), frame.y(fb), color: fb < 0 ? "second" : "accent", visible: shownEnds)
        // The interval [a, b] is the first row under the picture; every halving adds a row.
        let rowTop = 1.8, rowGap = 0.18
        func bracket(_ from: Double, _ to: Double, row: Int, color: String, visible: String) {
            let y = rowTop - rowGap * Double(row)
            canvas.line(frame.x(from), y, frame.x(to), y, color: color, visible: visible)
            canvas.line(frame.x(from), y - 0.06, frame.x(from), y + 0.06, color: color, visible: visible)
            canvas.line(frame.x(to), y - 0.06, frame.x(to), y + 0.06, color: color, visible: visible)
        }
        bracket(a, b, row: 0, color: "white", visible: shownEnds)
        canvas.label("a", frame.x(a) - 0.12, rowTop, anchor: "trailing", color: "white", visible: shownEnds)
        canvas.label("b", frame.x(b) + 0.12, rowTop, anchor: "leading", color: "white", visible: shownEnds)

        // Steps 4…: the interval is halved; the half where the sign changes is kept.
        var boundaries: [Double] = [0, 1.7, 2.0, 3.2]
        for (index, step) in steps.enumerated() {
            let shown = Anim.after(first + gap * Double(index))
            let color = step.valueAtMid < 0 ? "second" : "accent"
            canvas.line(frame.x(step.mid), frame.axisY, frame.x(step.mid), frame.y(step.valueAtMid), color: color, dashed: true, visible: shown)
            canvas.dot(frame.x(step.mid), frame.y(step.valueAtMid), color: color, visible: shown)
            bracket(step.low, step.high, row: index + 1, color: "accent", visible: shown)
            boundaries.append(first + gap * Double(index) + 0.1)
        }
        let zero = (last.low + last.high) / 2
        canvas.ring(frame.x(zero), frame.axisY, radius: 0.09, color: "white", visible: Anim.after(finalStart))
        canvas.labelBeside("c", frame.x(zero), frame.axisY, color: "white", visible: Anim.after(finalStart))
        boundaries.append(finalStart + 0.2)
        canvas.recordSteps(boundaries)
        let parameters = [Self.slider("n", label: "n", value: Double(iterations), min: 1, max: 6)]
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: finalStart + 0.8), parameters: parameters)
    }
}

// MARK: - Sequence terms

/// A sequence uₙ the figure draws term by term: arithmetic, geometric, or a formula in n.
struct SequenceSpec {
    enum Kind {
        case arithmetic(first: Double, difference: Double)
        case geometric(first: Double, ratio: Double)
        case general(expression: Expression, text: String)
    }

    enum Behaviour: Equatable {
        case converges(Double)
        /// Grows without bound towards +∞ (1) or −∞ (−1).
        case diverges(Double)
        /// Neither settles nor heads for ±∞ (alternates, or swings).
        case oscillates
    }

    var kind: Kind

    /// uₙ for n = 1, 2, 3…
    func term(_ n: Int) -> Double {
        let index = Double(n)
        switch kind {
        case .arithmetic(let first, let difference): return first + (index - 1) * difference
        case .geometric(let first, let ratio): return first * pow(ratio, index - 1)
        case .general(let expression, _): return expression.evaluate(["n": index])
        }
    }

    var behaviour: Behaviour {
        switch kind {
        case .arithmetic(let first, let difference):
            return difference == 0 ? .converges(first) : .diverges(difference > 0 ? 1 : -1)
        case .geometric(let first, let ratio):
            if first == 0 || abs(ratio) < 1 { return .converges(0) }
            if ratio == 1 { return .converges(first) }
            if ratio > 1 { return .diverges(first > 0 ? 1 : -1) }
            return .oscillates
        case .general:
            // Far out, decade by decade, each with its neighbour: so (−1)ⁿ cannot pass for a limit or for ∞.
            let far = [1e6, 1e6 + 1, 1e9, 1e9 + 1, 1e12, 1e12 + 1].map { term(Int($0)) }
            guard far.allSatisfy(\.isFinite) else { return .oscillates }
            let agrees = abs(far[5] - far[4]) < 1e-3 * max(1, abs(far[5])) && abs(far[3] - far[2]) < 1e-2 * max(1, abs(far[3]))
            if agrees, abs(far[4] - far[2]) < 1e-3 * max(1, abs(far[4])), abs(far[2] - far[0]) < 1e-2 * max(1, abs(far[2])) {
                return .converges(far[4])
            }
            let sameSign = far.allSatisfy { $0 * far[0] > 0 }
            // Growing in one direction, and every decade adds at least as much as the one before (ln n, √n, n², …).
            let first = abs(far[2]) - abs(far[0]), second = abs(far[4]) - abs(far[2])
            if sameSign, first > 0, second >= 0.9 * first { return .diverges(far[4] > 0 ? 1 : -1) }
            return .oscillates
        }
    }

    /// The first `count` terms.
    func terms(_ count: Int) -> [Double] { (1...max(count, 1)).map { term($0) } }
}

extension PremadeFigure {
    func sequenceSpec() -> SequenceSpec? {
        let kind = textParam("kind") ?? (params["u"] != nil ? "general" : "arithmetic")
        switch kind {
        case "arithmetic":
            guard let first = numberParam("u1"), let difference = numberParam("d") else { return nil }
            return SequenceSpec(kind: .arithmetic(first: first, difference: difference))
        case "geometric":
            guard let first = numberParam("u1"), let ratio = numberParam("r") else { return nil }
            return SequenceSpec(kind: .geometric(first: first, ratio: ratio))
        case "general":
            guard let text = textParam("u"), let parsed = try? Expression(text), parsed.variables.isSubset(of: ["n"]) else { return nil }
            return SequenceSpec(kind: .general(expression: parsed, text: text))
        default:
            return nil
        }
    }

    func compileSequenceTerms(title: String, language: String) -> Illustration? {
        guard let spec = sequenceSpec() else { return nil }
        let count = Int(numberParam("count") ?? 10)
        guard (4...16).contains(count) else { return nil }
        let terms = spec.terms(count)
        guard terms.allSatisfy({ $0.isFinite && abs($0) < 1e9 }) else { return nil }
        let behaviour = spec.behaviour
        var limit: Double?
        if case .converges(let value) = behaviour { limit = value }
        let low = min(0, terms.min() ?? 0, limit ?? 0), high = max(0, terms.max() ?? 0, limit ?? 0)
        let span = max(high - low, 1e-9)
        let pad = high - low < 1e-9 ? 1 : 0.14 * span
        let frame = PremadeFrame(xLow: 0, xHigh: Double(count) + 1, yLow: low - pad, yHigh: high + pad, left: 1.6, right: 9.2)
        var canvas = FigureCanvas(language: language)

        // Words first, so that nothing else takes their place.
        let formula: String
        switch spec.kind {
        case .arithmetic(let first, let difference):
            let step = difference < 0 ? "(\(canvas.number(difference)))" : canvas.number(difference)
            formula = "uₙ = \(canvas.number(first)) + (n − 1)·\(step)"
        case .geometric(let first, let ratio):
            let base = ratio < 0 ? "(\(canvas.number(ratio)))" : canvas.number(ratio)
            formula = "uₙ = \(canvas.number(first))·\(base)ⁿ⁻¹"
        case .general(_, let text):
            formula = "uₙ = " + Self.prettyExpression(text, decimalComma: canvas.words.decimalComma)
        }
        canvas.caption(formula, row: 0, color: "white", visible: Anim.after(0.4))
        let firstTerms = (1...4).map { "u\(Self.subscripted($0)) = \(canvas.number(terms[$0 - 1]))" }
        let listed = canvas.list(firstTerms) + (canvas.words.decimalComma ? "; …" : ", …")
        let verdict: String
        switch (spec.kind, behaviour) {
        case (.arithmetic(_, let difference), .diverges):
            verdict = canvas.say("Progressão aritmética de razão \(canvas.number(difference)): \(difference > 0 ? "crescente, uₙ → +∞" : "decrescente, uₙ → −∞")",
                                 "Arithmetic sequence, difference \(canvas.number(difference)): \(difference > 0 ? "increasing, uₙ → +∞" : "decreasing, uₙ → −∞")")
        case (.arithmetic, _):
            verdict = canvas.say("Progressão constante: converge", "Constant sequence: it converges")
        case (.geometric(_, let ratio), .converges(let value)):
            verdict = canvas.say("Progressão geométrica de razão \(canvas.number(ratio)): converge para \(canvas.number(value))",
                                 "Geometric sequence, ratio \(canvas.number(ratio)): converges to \(canvas.number(value))")
        case (.geometric(_, let ratio), .diverges(let direction)):
            verdict = canvas.say("Progressão geométrica de razão \(canvas.number(ratio)): diverge (uₙ → \(direction > 0 ? "+∞" : "−∞"))",
                                 "Geometric sequence, ratio \(canvas.number(ratio)): diverges (uₙ → \(direction > 0 ? "+∞" : "−∞"))")
        case (.geometric(_, let ratio), _):
            verdict = canvas.say("Progressão geométrica de razão \(canvas.number(ratio)) ≤ −1: não tem limite",
                                 "Geometric sequence, ratio \(canvas.number(ratio)) ≤ −1: no limit")
        case (_, .converges(let value)):
            verdict = canvas.say("Converge: lim uₙ ≈ \(canvas.number(value, digits: 4))", "Converges: lim uₙ ≈ \(canvas.number(value, digits: 4))")
        case (_, .diverges(let direction)):
            verdict = canvas.say("Diverge: uₙ → \(direction > 0 ? "+∞" : "−∞")", "Diverges: uₙ → \(direction > 0 ? "+∞" : "−∞")")
        default:
            verdict = canvas.say("Não converge: uₙ não tem limite", "Does not converge: uₙ has no limit")
        }
        let dotsStart = 1.4, dotGap = 0.28
        let dotsEnd = dotsStart + dotGap * Double(count)
        canvas.caption(listed, row: 1, color: "muted", visible: Anim.window(0.4, dotsEnd + 0.2))
        canvas.caption(verdict, row: 1, color: "accent", visible: Anim.after(dotsEnd + 0.2), claim: false)

        canvas.axes(frame, xName: "n", yName: "uₙ")
        for (index, value) in terms.enumerated() {
            let shown = Anim.after(dotsStart + dotGap * Double(index))
            canvas.line(frame.x(Double(index + 1)), frame.axisY, frame.x(Double(index + 1)), frame.y(value), color: "muted", dashed: true, visible: shown)
            canvas.dot(frame.x(Double(index + 1)), frame.y(value), color: "white", visible: shown)
        }
        if let limit {
            let shown = Anim.after(dotsEnd + 0.2)
            canvas.line(frame.left, frame.y(limit), frame.right, frame.y(limit), color: "second", dashed: true, visible: shown)
            canvas.labelBeside("L = \(canvas.number(limit, digits: 4))", frame.right - 0.1, frame.y(limit), color: "second", visible: shown)
        }
        var boundaries: [Double] = [0, 0.5]
        for group in stride(from: 4, through: count, by: 4) { boundaries.append(dotsStart + dotGap * Double(group - 1) + 0.1) }
        if count % 4 != 0 { boundaries.append(dotsStart + dotGap * Double(count - 1) + 0.1) }
        boundaries.append(dotsEnd + 0.3)
        canvas.recordSteps(boundaries)
        var parameters: [Illustration.Parameter] = []
        switch spec.kind {
        case .arithmetic(_, let difference):
            parameters.append(Self.slider("d", label: "d", value: difference, min: min(-5, difference), max: max(5, difference)))
        case .geometric(_, let ratio):
            parameters.append(Self.slider("r", label: "r", value: ratio, min: min(-1.5, ratio), max: max(1.5, ratio)))
        case .general:
            break
        }
        parameters.append(Self.slider("count", label: "n", value: Double(count), min: 4, max: 16))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: dotsEnd + 1.0), parameters: parameters)
    }
}

// MARK: - Argand plane

extension PremadeFigure {
    struct Complex: Equatable {
        var re: Double
        var im: Double

        var modulus: Double { hypot(re, im) }
        /// The principal argument in degrees, in (−180, 180].
        var argumentDegrees: Double { atan2(im, re) * 180 / Double.pi }
        var conjugate: Complex { Complex(re: re, im: -im) }

        static func + (a: Complex, b: Complex) -> Complex { Complex(re: a.re + b.re, im: a.im + b.im) }
        static func * (a: Complex, b: Complex) -> Complex { Complex(re: a.re * b.re - a.im * b.im, im: a.re * b.im + a.im * b.re) }
    }

    func compileArgandPlane(title: String, language: String) -> Illustration? {
        let operation = textParam("operation") ?? "polar"
        guard ["polar", "add", "multiply"].contains(operation),
              let re = numberParam("re"), let im = numberParam("im") else { return nil }
        let z = Complex(re: re, im: im)
        var w = Complex(re: 0, im: 0)
        if operation != "polar" {
            guard let re2 = numberParam("re2"), let im2 = numberParam("im2") else { return nil }
            w = Complex(re: re2, im: im2)
        }
        guard [z.re, z.im, w.re, w.im].allSatisfy({ abs($0) <= 1e3 }), z.modulus > 1e-9,
              operation == "polar" || w.modulus > 1e-9 else { return nil }
        let result: Complex = operation == "add" ? z + w : z * w
        var shown: [Complex] = [Complex(re: 0, im: 0), z]
        if operation == "polar" { shown.append(z.conjugate) } else { shown += [w, result] }
        let xs = shown.map(\.re), ys = shown.map(\.im)
        let spanX = (xs.max() ?? 1) - (xs.min() ?? 0), spanY = (ys.max() ?? 1) - (ys.min() ?? 0)
        let padX = 0.12 * max(spanX, 1), padY = 0.12 * max(spanY, 1)
        let frame = PremadeFrame.equalScale(minX: (xs.min() ?? 0) - padX, maxX: (xs.max() ?? 1) + padX,
                                            minY: (ys.min() ?? 0) - padY, maxY: (ys.max() ?? 1) + padY)
        var canvas = FigureCanvas(language: language)
        let origin = Point2D(x: frame.x(0), y: frame.y(0))
        func world(_ c: Complex) -> Point2D { Point2D(x: frame.x(c.re), y: frame.y(c.im)) }
        func text(_ c: Complex) -> String { Self.complexText(c.re, c.im, number: { canvas.number($0) }) }
        func growing(_ from: Point2D, _ to: Point2D, step: Int, color: String, dashed: Bool = false) {
            let start = Teach.start(step), grow = Anim.ramp(start, start + 0.8)
            if dashed {
                canvas.line(from.x, from.y, "\(Anim.n(from.x)) + \(Anim.lit(to.x - from.x))*\(grow)", "\(Anim.n(from.y)) + \(Anim.lit(to.y - from.y))*\(grow)",
                            color: color, dashed: true)
            } else {
                canvas.arrow(from.x, from.y, "\(Anim.n(from.x)) + \(Anim.lit(to.x - from.x))*\(grow)", "\(Anim.n(from.y)) + \(Anim.lit(to.y - from.y))*\(grow)", color: color)
            }
        }
        func arc(radius: Double, degrees: Double, step: Int, color: String) {
            let start = Teach.start(step)
            canvas.curve(x: "\(Anim.n(origin.x)) + \(Anim.n(radius))*cos(s)", y: "\(Anim.n(origin.y)) + \(Anim.n(radius))*sin(s)",
                         from: "0", to: "\(Anim.lit(degrees * Double.pi / 180))*\(Anim.ramp(start, start + 0.8))", color: color)
        }
        let separator = canvas.words.decimalComma ? "; " : ", "
        _ = separator

        // Words first, so that nothing else takes their place.
        let degreesText = { (value: Double) in canvas.number(value, digits: 4) + "°" }
        var steps = 0
        switch operation {
        case "polar":
            let a = canvas.number(z.re), b = canvas.number(abs(z.im))
            canvas.caption("z = a + bi = \(text(z))", row: 0, color: "white", visible: Anim.after(Teach.start(0)))
            let modulusLine = "|z| = √(a² + b²) = √(\(a)² + \(b)²) = \(canvas.number(z.modulus))"
            let angleLine = canvas.say("arg z = θ = \(degreesText(z.argumentDegrees))  (tan θ = b/a)", "arg z = θ = \(degreesText(z.argumentDegrees))  (tan θ = b/a)")
            let conjugateLine = canvas.say("z̄ = \(text(z.conjugate)): reflexão de z no eixo real", "z̄ = \(text(z.conjugate)): z reflected in the real axis")
            canvas.caption(modulusLine, row: 1, color: "white", visible: Anim.window(Teach.start(2), Teach.start(3)))
            canvas.caption(angleLine, row: 1, color: "accent", visible: Anim.window(Teach.start(3), Teach.start(4)), claim: false)
            canvas.caption(conjugateLine, row: 1, color: "second", visible: Anim.after(Teach.start(4)), claim: false)
            steps = abs(z.im) > 1e-9 ? 5 : 4
        case "add":
            canvas.caption(canvas.say("Soma: os vetores somam-se (regra do paralelogramo)", "Sum: the vectors add (parallelogram rule)"),
                           row: 0, color: "white", visible: Anim.after(Teach.start(2)))
            canvas.caption("z + w = (\(text(z))) + (\(text(w))) = \(text(result))", row: 1, color: "white", visible: Anim.after(Teach.start(3)))
            steps = 4
        default:
            canvas.caption(canvas.say("Produto: multiplicam-se os módulos e somam-se os argumentos", "Product: the moduli multiply and the arguments add"),
                           row: 0, color: "white", visible: Anim.after(Teach.start(2)))
            let modulusLine = "|z·w| = |z|·|w| = \(canvas.number(z.modulus)) × \(canvas.number(w.modulus)) = \(canvas.number(result.modulus))"
            let sum = z.argumentDegrees + w.argumentDegrees
            let principal = result.argumentDegrees
            let wrapped = abs(sum - principal) > 1e-6
            let anglesLine = "arg(z·w) = θ₁ + θ₂ = \(degreesText(sum))" + (wrapped ? " ≡ \(degreesText(principal))" : "")
            canvas.caption(modulusLine, row: 1, color: "white", visible: Anim.window(Teach.start(2), Teach.start(3)))
            canvas.caption(anglesLine, row: 1, color: "accent", visible: Anim.after(Teach.start(3)), claim: false)
            steps = 4
        }
        canvas.axes(frame, xName: "Re", yName: "Im")
        growing(origin, world(z), step: 0, color: "accent")
        canvas.labelBeside(operation == "polar" ? "z" : "z", world(z).x, world(z).y, color: "accent", visible: Anim.after(Teach.start(0) + 0.8))
        switch operation {
        case "polar":
            let tip = world(z)
            canvas.line(tip.x, tip.y, tip.x, origin.y, color: "muted", dashed: true, visible: Anim.after(Teach.start(1)))
            canvas.line(tip.x, tip.y, origin.x, tip.y, color: "muted", dashed: true, visible: Anim.after(Teach.start(1)))
            canvas.dot(tip.x, origin.y, color: "accent", visible: Anim.after(Teach.start(1)))
            canvas.dot(origin.x, tip.y, color: "accent", visible: Anim.after(Teach.start(1)))
            // |z| written along the arrow; the angle between the real axis and z.
            let mid = Point2D(x: (origin.x + tip.x) / 2, y: (origin.y + tip.y) / 2)
            canvas.labelBeside("|z|", mid.x, mid.y, color: "white", visible: Anim.after(Teach.start(2)))
            arc(radius: 0.55, degrees: z.argumentDegrees, step: 3, color: "second")
            let half = z.argumentDegrees / 2 * Double.pi / 180
            canvas.label("θ", origin.x + 0.85 * cos(half), origin.y + 0.85 * sin(half), anchor: "center", color: "second",
                         visible: Anim.after(Teach.start(3) + 0.4), avoidStrokes: true)
            if steps == 5 {
                let mirror = world(z.conjugate)
                growing(origin, mirror, step: 4, color: "second")
                canvas.line(tip.x, tip.y, mirror.x, mirror.y, color: "muted", dashed: true, visible: Anim.after(Teach.start(4)))
                canvas.labelBeside("z̄", mirror.x, mirror.y, color: "second", visible: Anim.after(Teach.start(4) + 0.8))
            }
        case "add":
            growing(origin, world(w), step: 1, color: "second")
            canvas.labelBeside("w", world(w).x, world(w).y, color: "second", visible: Anim.after(Teach.start(1) + 0.8))
            let zTip = world(z), wTip = world(w), sum = world(result)
            growing(zTip, sum, step: 2, color: "second", dashed: true)
            growing(wTip, sum, step: 2, color: "accent", dashed: true)
            growing(origin, sum, step: 3, color: "white")
            canvas.labelBeside("z + w", sum.x, sum.y, color: "white", visible: Anim.after(Teach.start(3) + 0.8))
        default:
            growing(origin, world(w), step: 1, color: "second")
            canvas.labelBeside("w", world(w).x, world(w).y, color: "second", visible: Anim.after(Teach.start(1) + 0.8))
            let product = world(result)
            growing(origin, product, step: 2, color: "white")
            canvas.labelBeside("z·w", product.x, product.y, color: "white", visible: Anim.after(Teach.start(2) + 0.8))
            arc(radius: 0.45, degrees: z.argumentDegrees, step: 3, color: "accent")
            arc(radius: 0.7, degrees: w.argumentDegrees, step: 3, color: "second")
            arc(radius: 0.95, degrees: result.argumentDegrees, step: 3, color: "white")
            for (name, radius, degrees, color) in [("θ₁", 0.45, z.argumentDegrees, "accent"), ("θ₂", 0.7, w.argumentDegrees, "second"),
                                                   ("θ₁+θ₂", 0.95, result.argumentDegrees, "white")] {
                let half = degrees / 2 * Double.pi / 180
                canvas.label(name, origin.x + (radius + 0.3) * cos(half), origin.y + (radius + 0.3) * sin(half), anchor: "center",
                             color: color, visible: Anim.after(Teach.start(3) + 0.5))
            }
        }
        canvas.recordSteps(Teach.boundaries(steps: steps))
        var parameters = [
            Self.slider("re", label: "Re z", value: re, min: min(-6, re), max: max(6, re)),
            Self.slider("im", label: "Im z", value: im, min: min(-6, im), max: max(6, im)),
        ]
        if operation != "polar" {
            parameters += [
                Self.slider("re2", label: "Re w", value: w.re, min: min(-6, w.re), max: max(6, w.re)),
                Self.slider("im2", label: "Im w", value: w.im, min: min(-6, w.im), max: max(6, w.im)),
            ]
        }
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 0.6), parameters: parameters)
    }
}
