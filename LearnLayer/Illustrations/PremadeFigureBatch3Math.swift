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
        canvas.axes(frame, ticks: false)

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
        canvas.axisTicks(frame)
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
        canvas.axes(frame, ticks: false)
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
        canvas.axisTicks(frame)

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
            let points: [Int] = [1_000_000, 1_000_001, 1_000_000_000, 1_000_000_001, 1_000_000_000_000, 1_000_000_000_001]
            let far: [Double] = points.map { (n: Int) -> Double in term(n) }
            guard far.allSatisfy({ (value: Double) -> Bool in value.isFinite }) else { return .oscillates }
            // |a − b| < tolerance · max(1, |scale|)
            func close(_ a: Double, _ b: Double, _ tolerance: Double, scale: Double) -> Bool {
                let gap: Double = abs(a - b)
                let bound: Double = tolerance * max(1, abs(scale))
                return gap < bound
            }
            let agrees: Bool = close(far[5], far[4], 1e-3, scale: far[5]) && close(far[3], far[2], 1e-2, scale: far[3])
            if agrees, close(far[4], far[2], 1e-3, scale: far[4]), close(far[2], far[0], 1e-2, scale: far[2]) {
                return .converges(far[4])
            }
            let anchor: Double = far[0]
            let sameSign: Bool = far.allSatisfy { (value: Double) -> Bool in value * anchor > 0 }
            // Growing in one direction, and every decade adds at least as much as the one before (ln n, √n, n², …).
            let first: Double = abs(far[2]) - abs(far[0])
            let second: Double = abs(far[4]) - abs(far[2])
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
        if count % 4 > 1 { boundaries.append(dotsStart + dotGap * Double(count - 1) + 0.1) }
        boundaries.append(dotsEnd + 0.5)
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
        // The arcs are known before the labels are placed, so that the labels keep clear of them.
        func reserveArc(radius: Double, degrees: Double) {
            canvas.reserveStrokes(along: (0...40).map { index in
                let angle = degrees * Double.pi / 180 * Double(index) / 40
                return Point2D(x: origin.x + radius * cos(angle), y: origin.y + radius * sin(angle))
            })
        }
        func arc(radius: Double, degrees: Double, step: Int, color: String) {
            let start = Teach.start(step)
            canvas.curve(x: "\(Anim.n(origin.x)) + \(Anim.n(radius))*cos(s)", y: "\(Anim.n(origin.y)) + \(Anim.n(radius))*sin(s)",
                         from: "0", to: "\(Anim.lit(degrees * Double.pi / 180))*\(Anim.ramp(start, start + 0.8))", color: color)
        }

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
        canvas.axes(frame, xName: "Re", yName: "Im", ticks: false, titles: false)
        if operation == "polar" {
            reserveArc(radius: 0.55, degrees: z.argumentDegrees)
        } else if operation == "multiply" {
            reserveArc(radius: 0.45, degrees: z.argumentDegrees)
            reserveArc(radius: 0.7, degrees: w.argumentDegrees)
            reserveArc(radius: 0.95, degrees: result.argumentDegrees)
        }
        growing(origin, world(z), step: 0, color: "accent")
        canvas.labelBeside("z", world(z).x, world(z).y, color: "accent", visible: Anim.after(Teach.start(0) + 0.8))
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
            for reach in [0.85, 1.15, 1.45] {
                if canvas.label("θ", origin.x + reach * cos(half), origin.y + reach * sin(half), anchor: "center", color: "second",
                                visible: Anim.after(Teach.start(3) + 0.4), avoidStrokes: true) { break }
            }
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
                for reach in [0.3, 0.6, 0.9, 1.2] {
                    if canvas.label(name, origin.x + (radius + reach) * cos(half), origin.y + (radius + reach) * sin(half), anchor: "center",
                                    color: color, visible: Anim.after(Teach.start(3) + 0.5), avoidStrokes: true) { break }
                }
            }
        }
        canvas.axisTitles(frame, xName: "Re", yName: "Im")
        canvas.axisTicks(frame)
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

// MARK: - Vectors and planes in space

/// Cabinet projection as Portuguese exams draw it: Ox towards the viewer (down and to the left,
/// foreshortened), Oy to the right, Oz up.
enum CabinetProjection {
    static let depth = 0.35

    static func project(_ v: Vector3) -> Point2D { Point2D(x: v.y - depth * v.x, y: v.z - depth * v.x) }
}

/// Space points laid out in a box of the 10 × 6 world, with equal units on both screen axes.
struct SpaceStage {
    let scale: Double
    private let offset: Point2D

    init(points: [Vector3], minX: Double = 0.9, maxX: Double = 9.1, minY: Double = 1.0, maxY: Double = 5.0) {
        let projected = points.map { CabinetProjection.project($0) }
        let xs = projected.map(\.x), ys = projected.map(\.y)
        let low = Point2D(x: xs.min() ?? 0, y: ys.min() ?? 0), high = Point2D(x: xs.max() ?? 1, y: ys.max() ?? 1)
        let spanX = max(high.x - low.x, 1e-6), spanY = max(high.y - low.y, 1e-6)
        scale = min((maxX - minX) / spanX, (maxY - minY) / spanY)
        offset = Point2D(x: (minX + maxX) / 2 - scale * (low.x + high.x) / 2, y: (minY + maxY) / 2 - scale * (low.y + high.y) / 2)
    }

    func map(_ v: Vector3) -> Point2D {
        let p = CabinetProjection.project(v)
        return Point2D(x: offset.x + scale * p.x, y: offset.y + scale * p.y)
    }

    /// A direction (no origin) as a screen vector.
    func direction(_ v: Vector3) -> Point2D {
        let p = CabinetProjection.project(v)
        return Point2D(x: scale * p.x, y: scale * p.y)
    }
}

extension PremadeFigure {
    /// A vector given as `u: [x, y, z]` or as `ux`, `uy`, `uz` (the sliders write the flat form).
    func vector3Param(_ name: String) -> Vector3? {
        let flat = ["x", "y", "z"].map { numberParam(name + $0) }
        if flat.allSatisfy({ $0 != nil }) { return Vector3(flat.compactMap { $0 }) }
        if let values = numbersParam(name), let vector = Vector3(values) {
            // A slider moves one component: the others stay as the array has them.
            return Vector3(flat[0] ?? vector.x, flat[1] ?? vector.y, flat[2] ?? vector.z)
        }
        return nil
    }

    /// The equation ax + by + cz = d, written the way an exam does.
    static func planeEquation(a: Double, b: Double, c: Double, d: Double, number: (Double) -> String) -> String {
        var text = ""
        for (coefficient, name) in [(a, "x"), (b, "y"), (c, "z")] where abs(coefficient) > 1e-12 {
            let size = abs(abs(coefficient) - 1) < 1e-12 ? "" : number(abs(coefficient))
            if text.isEmpty {
                text = (coefficient < 0 ? "−" : "") + size + name
            } else {
                text += (coefficient < 0 ? " − " : " + ") + size + name
            }
        }
        return text + " = " + number(d)
    }

    func compileSpace3D(title: String, language: String) -> Illustration? {
        switch textParam("mode") ?? "vectors" {
        case "vectors": return compileSpaceVectors(title: title, language: language)
        case "plane": return compileSpacePlane(title: title, language: language)
        default: return nil
        }
    }

    /// The three axes with their names, from a short stub behind the origin to `extent`.
    private func drawSpaceAxes(_ canvas: inout FigureCanvas, _ stage: SpaceStage, extent: Double) {
        let origin = stage.map(Vector3(0, 0, 0))
        for (direction, name) in [(Vector3(1, 0, 0), "x"), (Vector3(0, 1, 0), "y"), (Vector3(0, 0, 1), "z")] {
            let tail = stage.map(direction * (-0.25 * extent)), tip = stage.map(direction * extent)
            canvas.line(tail.x, tail.y, origin.x, origin.y, color: "muted")
            canvas.arrow(origin.x, origin.y, tip.x, tip.y, color: "muted")
            canvas.label(name, tip.x + 0.18, tip.y + 0.08, anchor: "leading", color: "white")
        }
    }

    private func vectorText(_ v: Vector3, _ canvas: FigureCanvas) -> String {
        "(" + canvas.list([v.x, v.y, v.z].map { canvas.number($0) }) + ")"
    }

    private func compileSpaceVectors(title: String, language: String) -> Illustration? {
        let operation = textParam("operation") ?? "cross"
        guard ["sum", "cross", "dot"].contains(operation), let u = vector3Param("u"), let v = vector3Param("v"),
              [u, v].allSatisfy({ $0.length > 1e-9 && max(abs($0.x), abs($0.y), abs($0.z)) <= 1e3 }) else { return nil }
        let cross = u.cross(v), sum = u + v
        let parallel = cross.length < 1e-9 * max(1, u.length * v.length)
        var points = [u, v, sum, Vector3(0, 0, 0)]
        if operation == "cross", !parallel { points.append(cross) }
        let extent = max(points.map { max(abs($0.x), abs($0.y), abs($0.z)) }.max() ?? 1, 1) * 1.15
        points += [Vector3(extent, 0, 0), Vector3(0, extent, 0), Vector3(0, 0, extent),
                   Vector3(-0.25 * extent, 0, 0), Vector3(0, -0.25 * extent, 0), Vector3(0, 0, -0.25 * extent)]
        let stage = SpaceStage(points: points)
        var canvas = FigureCanvas(language: language)
        let origin = stage.map(Vector3(0, 0, 0))

        // Words first, so that nothing else takes their place.
        let steps = 4
        let uName = "u", vName = "v"
        switch operation {
        case "sum":
            canvas.caption("u + v = \(vectorText(u, canvas)) + \(vectorText(v, canvas)) = \(vectorText(sum, canvas))",
                           row: 0, color: "white", visible: Anim.after(Teach.start(3)))
            canvas.caption(canvas.say("Soma de vetores: regra do paralelogramo, componente a componente",
                                      "Vector sum: parallelogram rule, component by component"), row: 1, color: "white", visible: Anim.after(Teach.start(3)))
        case "cross":
            canvas.caption("u × v = \(vectorText(cross, canvas))", row: 0, color: "white", visible: Anim.after(Teach.start(3)))
            let area = canvas.number(cross.length)
            let note = parallel
                ? canvas.say("u ∥ v: o produto vetorial é o vetor nulo", "u ∥ v: the cross product is the zero vector")
                : canvas.say("u × v ⊥ u e v · |u × v| = |u||v| sin θ = área do paralelogramo = \(area)",
                             "u × v ⊥ u and v · |u × v| = |u||v| sin θ = parallelogram area = \(area)")
            canvas.caption(note, row: 1, color: "white", visible: Anim.after(Teach.start(3)))
        default:
            let product = u.dot(v)
            canvas.caption("u · v = \(canvas.number(u.x))·\(canvas.number(v.x)) + \(canvas.number(u.y))·\(canvas.number(v.y)) + \(canvas.number(u.z))·\(canvas.number(v.z)) = \(canvas.number(product))",
                           row: 0, color: "white", visible: Anim.after(Teach.start(3)))
            let angle = acos(max(-1, min(1, product / (u.length * v.length)))) * 180 / Double.pi
            canvas.caption("cos θ = u·v / (|u||v|) = \(canvas.number(product / (u.length * v.length), digits: 3))  ⇒  θ = \(canvas.number(angle, digits: 4))°",
                           row: 1, color: "accent", visible: Anim.after(Teach.start(3)))
        }
        drawSpaceAxes(&canvas, stage, extent: extent)

        // Steps 1 and 2: the two vectors, each with the shadow it casts on the xy plane.
        for (index, (vector, name, color)) in [(u, uName, "accent"), (v, vName, "second")].enumerated() {
            let start = Teach.start(index)
            let tip = stage.map(vector), foot = stage.map(Vector3(vector.x, vector.y, 0))
            canvas.growingArrow(origin, tip, start: start, color: color)
            if abs(vector.z) > 1e-9 || abs(vector.x) + abs(vector.y) > 1e-9 {
                canvas.line(tip.x, tip.y, foot.x, foot.y, color: "muted", dashed: true, visible: Anim.after(start + 0.8))
                canvas.line(foot.x, foot.y, origin.x, origin.y, color: "muted", dashed: true, visible: Anim.after(start + 0.8))
            }
            canvas.labelBeside(name, tip.x, tip.y, color: color, visible: Anim.after(start + 0.8))
        }

        // Step 3: the result.
        let start = Teach.start(2)
        let uTip = stage.map(u), vTip = stage.map(v), sumTip = stage.map(sum)
        switch operation {
        case "sum":
            canvas.growingLine(vTip, sumTip, start: start, end: start + 0.8, color: "accent", dashed: true)
            canvas.growingLine(uTip, sumTip, start: start, end: start + 0.8, color: "second", dashed: true)
            canvas.growingArrow(origin, sumTip, start: Teach.start(3), color: "white")
            canvas.labelBeside("u + v", sumTip.x, sumTip.y, color: "white", visible: Anim.after(Teach.start(3) + 0.8))
        case "cross":
            canvas.growingLine(vTip, sumTip, start: start, end: start + 0.8, color: "muted", dashed: true)
            canvas.growingLine(uTip, sumTip, start: start, end: start + 0.8, color: "muted", dashed: true)
            if !parallel {
                let tip = stage.map(cross)
                canvas.growingArrow(origin, tip, start: Teach.start(3), color: "white")
                canvas.labelBeside("u × v", tip.x, tip.y, color: "white", visible: Anim.after(Teach.start(3) + 0.8))
            }
        default:
            // The angle between u and v is drawn in the plane they span.
            let uHat = u * (1 / u.length)
            let across = v - uHat * v.dot(uHat)
            let radius = 0.35 * min(u.length, v.length)
            let theta = acos(max(-1, min(1, u.dot(v) / (u.length * v.length))))
            if across.length > 1e-9 {
                let wHat = across * (1 / across.length)
                let a = stage.direction(uHat * radius), b = stage.direction(wHat * radius)
                canvas.curve(x: "\(Anim.n(origin.x)) + \(Anim.lit(a.x))*cos(s) + \(Anim.lit(b.x))*sin(s)",
                             y: "\(Anim.n(origin.y)) + \(Anim.lit(a.y))*cos(s) + \(Anim.lit(b.y))*sin(s)",
                             from: "0", to: "\(Anim.n(theta))*\(Anim.ramp(Teach.start(3), Teach.start(3) + 0.8))", color: "white")
                canvas.reserveStrokes(along: (0...40).map { step in
                    let angle = theta * Double(step) / 40
                    return Point2D(x: origin.x + a.x * cos(angle) + b.x * sin(angle), y: origin.y + a.y * cos(angle) + b.y * sin(angle))
                })
                // Out along the bisector, as far as it takes to clear the arc.
                for reach in [1.5, 2.0, 2.6, 3.3, 4.2] {
                    let half = stage.direction((uHat * cos(theta / 2) + wHat * sin(theta / 2)) * (radius * reach))
                    if canvas.label("θ", origin.x + half.x, origin.y + half.y, anchor: "center", color: "white",
                                    visible: Anim.after(Teach.start(3) + 0.5), avoidStrokes: true) { break }
                }
            }
            canvas.growingLine(uTip, vTip, start: start, end: start + 0.8, color: "muted", dashed: true)
        }
        canvas.recordSteps(Teach.boundaries(steps: steps))
        let names = ["ux", "uy", "uz", "vx", "vy", "vz"]
        let values = [u.x, u.y, u.z, v.x, v.y, v.z]
        let labels = ["uₓ", "u_y", "u_z", "vₓ", "v_y", "v_z"]
        let parameters = zip(zip(names, labels), values).map { pair, value in
            Self.slider(pair.0, label: pair.1, value: value, min: min(-4, value), max: max(4, value))
        }
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 0.6), parameters: parameters)
    }

    private func compileSpacePlane(title: String, language: String) -> Illustration? {
        guard let a = numberParam("a"), let b = numberParam("b"), let c = numberParam("c"), let d = numberParam("d") else { return nil }
        let normal = Vector3(a, b, c)
        guard normal.length > 1e-9, max(abs(a), abs(b), abs(c), abs(d)) <= 1e3 else { return nil }
        let unit = normal * (1 / normal.length)
        let foot = unit * (d / normal.length)                       // the point of the plane nearest the origin
        let distance = abs(d) / normal.length
        // Two perpendicular directions inside the plane.
        let helper = abs(unit.x) < 0.9 ? Vector3(1, 0, 0) : Vector3(0, 1, 0)
        let e1 = unit.cross(helper) * (1 / unit.cross(helper).length)
        let e2 = unit.cross(e1)
        let extent = max(3, 1.5 * distance + 1.5)
        let half = 0.5 * extent
        let corners = [foot + e1 * half + e2 * half, foot + e1 * half - e2 * half, foot - e1 * half - e2 * half, foot - e1 * half + e2 * half]
        let arrowTip = foot + unit * 1.3
        var points = corners + [foot, arrowTip, Vector3(0, 0, 0)]
        points += [Vector3(extent, 0, 0), Vector3(0, extent, 0), Vector3(0, 0, extent),
                   Vector3(-0.25 * extent, 0, 0), Vector3(0, -0.25 * extent, 0), Vector3(0, 0, -0.25 * extent)]
        let stage = SpaceStage(points: points)
        var canvas = FigureCanvas(language: language)
        let origin = stage.map(Vector3(0, 0, 0))
        // Where the plane cuts the axes inside the picture (a plane through the origin cuts them only there).
        var cuts: [Vector3] = []
        for (coefficient, direction) in [(a, Vector3(1, 0, 0)), (b, Vector3(0, 1, 0)), (c, Vector3(0, 0, 1))] where abs(coefficient) > 1e-9 {
            let cut = d / coefficient
            if abs(cut) <= extent, abs(cut) > 1e-9 { cuts.append(direction * cut) }
        }
        let steps = cuts.isEmpty ? 3 : 4

        // Words first.
        let equation = Self.planeEquation(a: a, b: b, c: c, d: d, number: { canvas.number($0) })
        let normalText = "n = (" + canvas.list([a, b, c].map { canvas.number($0) }) + ")"
        canvas.caption("π: \(equation)  ·  \(normalText) ⊥ π", row: 0, color: "white", visible: Anim.after(Teach.start(0)))
        let distanceText = distance < 1e-9
            ? canvas.say("O ∈ π: o plano passa pela origem, d(O, π) = 0", "O ∈ π: the plane passes through the origin, d(O, π) = 0")
            : "d(O, π) = |d|/|n| = \(canvas.number(abs(d)))/\(canvas.number(normal.length)) = \(canvas.number(distance))"
        canvas.caption(distanceText, row: 1, color: "accent", visible: Anim.after(Teach.start(2)))
        drawSpaceAxes(&canvas, stage, extent: extent)

        // Step 1: the plane, as a patch round the point nearest the origin, with a grid.
        let patch = Teach.start(0)
        let mapped = corners.map(stage.map)
        for index in 0..<4 {
            canvas.growingLine(mapped[index], mapped[(index + 1) % 4], start: patch, end: patch + 0.8, color: "white")
        }
        for fraction in [-0.5, 0.0, 0.5] {
            canvas.growingLine(stage.map(foot + e1 * (half * fraction) + e2 * half), stage.map(foot + e1 * (half * fraction) - e2 * half),
                               start: patch + 0.3, end: patch + 0.9, color: "muted", dashed: true)
            canvas.growingLine(stage.map(foot + e2 * (half * fraction) + e1 * half), stage.map(foot + e2 * (half * fraction) - e1 * half),
                               start: patch + 0.3, end: patch + 0.9, color: "muted", dashed: true)
        }
        // Step 2: the normal vector, perpendicular to every direction in the plane.
        let footPoint = stage.map(foot)
        canvas.growingArrow(footPoint, stage.map(arrowTip), start: Teach.start(1), color: "second")
        canvas.labelBeside("n", stage.map(arrowTip).x, stage.map(arrowTip).y, color: "second", visible: Anim.after(Teach.start(1) + 0.8))
        // Step 3: the distance from the origin, along the normal.
        if distance > 1e-9 {
            canvas.growingLine(origin, footPoint, start: Teach.start(2), end: Teach.start(2) + 0.8, color: "accent", dashed: true)
            canvas.dot(footPoint.x, footPoint.y, color: "accent", visible: Anim.after(Teach.start(2) + 0.8))
        } else {
            canvas.ring(origin.x, origin.y, radius: 0.12, color: "accent", visible: Anim.after(Teach.start(2)))
        }
        // Step 4: where the plane cuts the axes.
        for cut in cuts {
            let spot = stage.map(cut)
            canvas.dot(spot.x, spot.y, color: "white", visible: Anim.after(Teach.start(3)))
        }
        canvas.recordSteps(Teach.boundaries(steps: steps))
        func range(_ value: Double) -> (Double, Double) {
            if value > 0 { return (min(0.5, value), max(3, value)) }
            if value < 0 { return (min(-3, value), max(-0.5, value)) }
            return (-3, 3)
        }
        var parameters: [Illustration.Parameter] = []
        for (name, value) in [("a", a), ("b", b), ("c", c)] {
            let limits = range(value)
            parameters.append(Self.slider(name, label: name, value: value, min: limits.0, max: limits.1))
        }
        parameters.append(Self.slider("d", label: "d", value: d, min: min(-6, d), max: max(6, d)))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 0.6), parameters: parameters)
    }
}

// MARK: - Solids

extension PremadeFigure {
    struct SolidMeasures: Equatable {
        var volume: Double
        var total: Double
        var lateral: Double?
        /// The slant height of a pyramid or the generatrix of a cone.
        var slant: Double?
    }

    /// Volume and surface areas of the solids an exam asks for. Nil when a measure is missing or not positive.
    static func solidMeasures(kind: String, a: Double?, b: Double?, h: Double?, r: Double?) -> SolidMeasures? {
        func ok(_ value: Double?) -> Double? {
            guard let value, value.isFinite, value > 0, value <= 1e3 else { return nil }
            return value
        }
        switch kind {
        case "prism":
            guard let a = ok(a), let b = ok(b), let h = ok(h) else { return nil }
            return SolidMeasures(volume: a * b * h, total: 2 * (a * b + a * h + b * h), lateral: 2 * h * (a + b), slant: nil)
        case "pyramid":
            guard let a = ok(a), let h = ok(h) else { return nil }
            let slant = (h * h + a * a / 4).squareRoot()
            return SolidMeasures(volume: a * a * h / 3, total: a * a + 2 * a * slant, lateral: 2 * a * slant, slant: slant)
        case "cylinder":
            guard let r = ok(r), let h = ok(h) else { return nil }
            return SolidMeasures(volume: Double.pi * r * r * h, total: 2 * Double.pi * r * (r + h), lateral: 2 * Double.pi * r * h, slant: nil)
        case "cone":
            guard let r = ok(r), let h = ok(h) else { return nil }
            let slant = (r * r + h * h).squareRoot()
            return SolidMeasures(volume: Double.pi * r * r * h / 3, total: Double.pi * r * (r + slant), lateral: Double.pi * r * slant, slant: slant)
        case "sphere":
            guard let r = ok(r) else { return nil }
            return SolidMeasures(volume: 4 * Double.pi * r * r * r / 3, total: 4 * Double.pi * r * r, lateral: nil, slant: nil)
        default:
            return nil
        }
    }

    /// Where a point of a sketch lands in the picture: one scale for both directions.
    private struct SketchFrame {
        let scale: Double
        let offset: Point2D

        init(points: [Point2D], minX: Double = 1.3, maxX: Double = 8.7, minY: Double = 1.55, maxY: Double = 4.85) {
            let xs = points.map(\.x), ys = points.map(\.y)
            let low = Point2D(x: xs.min() ?? 0, y: ys.min() ?? 0), high = Point2D(x: xs.max() ?? 1, y: ys.max() ?? 1)
            scale = min((maxX - minX) / max(high.x - low.x, 1e-6), (maxY - minY) / max(high.y - low.y, 1e-6))
            offset = Point2D(x: (minX + maxX) / 2 - scale * (low.x + high.x) / 2, y: (minY + maxY) / 2 - scale * (low.y + high.y) / 2)
        }

        func callAsFunction(_ p: Point2D) -> Point2D { Point2D(x: offset.x + scale * p.x, y: offset.y + scale * p.y) }
    }

    /// The oblique view of a box: width to the right, height up, depth going up and to the right.
    private static func oblique(_ x: Double, _ y: Double, _ z: Double) -> Point2D { Point2D(x: x + 0.45 * y, y: z + 0.3 * y) }

    func compileSolids(title: String, language: String) -> Illustration? {
        let kind = textParam("kind") ?? "prism"
        let a = numberParam("a"), b = numberParam("b") ?? (kind == "prism" ? numberParam("a") : nil), h = numberParam("h"), r = numberParam("r")
        guard let measures = Self.solidMeasures(kind: kind, a: a, b: b, h: h, r: r) else { return nil }
        var canvas = FigureCanvas(language: language)
        let steps = 4
        let number = { (value: Double) in canvas.number(value, digits: 4) }

        // Words first.
        var volumeText = "", areaText = ""
        let areaName = canvas.say("Área total: ", "Total area: ")
        switch kind {
        case "prism":
            volumeText = "Volume V = a·b·h = \(number(a ?? 0))·\(number(b ?? 0))·\(number(h ?? 0)) = \(number(measures.volume))"
            areaText = areaName + "Aₜ = 2(ab + ah + bh) = \(number(measures.total))"
        case "pyramid":
            volumeText = "Volume V = a²·h/3 = \(number(a ?? 0))²·\(number(h ?? 0))/3 = \(number(measures.volume))"
            areaText = "s = √(h² + (a/2)²) = \(number(measures.slant ?? 0)) ⇒ " + areaName + "a² + 2as = \(number(measures.total))"
        case "cylinder":
            volumeText = "Volume V = π·r²·h = π·\(number(r ?? 0))²·\(number(h ?? 0)) = \(number(measures.volume))"
            areaText = areaName + "Aₜ = 2πr(r + h) = \(number(measures.total))"
        case "cone":
            volumeText = "Volume V = π·r²·h/3 = \(number(measures.volume))"
            areaText = "g = √(r² + h²) = \(number(measures.slant ?? 0)) ⇒ " + areaName + "πr(r + g) = \(number(measures.total))"
        default:
            volumeText = "Volume V = 4πr³/3 = 4π·\(number(r ?? 0))³/3 = \(number(measures.volume))"
            areaText = canvas.say("Área da superfície: ", "Surface area: ") + "A = 4πr² = \(number(measures.total))"
        }
        canvas.caption(volumeText, row: 0, color: "white", visible: Anim.after(Teach.start(2)))
        canvas.caption(areaText, row: 1, color: "accent", visible: Anim.after(Teach.start(3)))

        let shape = Teach.start(0), shapeEnd = shape + 0.9
        let measured = Anim.after(Teach.start(1))
        func edge(_ p: Point2D, _ q: Point2D, hidden: Bool = false) {
            canvas.growingLine(p, q, start: shape, end: shapeEnd, color: hidden ? "muted" : "white", dashed: hidden)
        }
        func helper(_ p: Point2D, _ q: Point2D, color: String = "second") {
            canvas.line(p.x, p.y, q.x, q.y, color: color, dashed: true, visible: measured)
        }
        func arcCurve(centre: Point2D, rx: Double, ry: Double, from: Double, to: Double, hidden: Bool, start: Double) {
            let sweep = Anim.ramp(start, start + 0.9)
            canvas.reserveStrokes(along: (0...60).map { step in
                let angle = from + (to - from) * Double(step) / 60
                return Point2D(x: centre.x + rx * cos(angle), y: centre.y + ry * sin(angle))
            })
            canvas.curve(x: "\(Anim.n(centre.x)) + \(Anim.n(rx))*cos(s)", y: "\(Anim.n(centre.y)) + \(Anim.n(ry))*sin(s)",
                         from: Anim.n(from), to: "\(Anim.n(from)) + \(Anim.lit(to - from))*\(sweep)",
                         color: hidden ? "muted" : "white", dashed: hidden)
        }
        // At the chosen spot when no drawn stroke is there, else beside it.
        func name(_ text: String, _ p: Point2D, color: String = "second", instead: [Point2D] = []) {
            for spot in [p] + instead where canvas.label(text, spot.x, spot.y, anchor: "center", color: color, visible: measured, avoidStrokes: true) { return }
            canvas.labelBeside(text, p.x, p.y, color: color, visible: measured)
        }
        let pi = Double.pi

        switch kind {
        case "prism", "pyramid":
            let width = a ?? 1, depth = kind == "prism" ? (b ?? 1) : (a ?? 1), height = h ?? 1
            func o(_ x: Double, _ y: Double, _ z: Double) -> Point2D { Self.oblique(x, y, z) }
            var corners: [Point2D] = [
                o(0, 0, 0), o(width, 0, 0), o(width, 0, height), o(0, 0, height),
                o(0, depth, 0), o(width, depth, 0), o(width, depth, height), o(0, depth, height),
            ]
            let apex = o(width / 2, depth / 2, height)
            if kind == "pyramid" { corners.append(apex) }
            let frame = SketchFrame(points: corners)
            let v = corners.map { frame($0) }
            if kind == "prism" {
                for (from, to) in [(0, 1), (1, 2), (2, 3), (3, 0), (3, 7), (2, 6), (7, 6), (1, 5), (5, 6)] { edge(v[from], v[to]) }
                for (from, to) in [(0, 4), (4, 5), (4, 7)] { edge(v[from], v[to], hidden: true) }
                name("a", Point2D(x: (v[0].x + v[1].x) / 2, y: v[0].y - 0.3), color: "accent")
                name("h", Point2D(x: v[0].x - 0.25, y: (v[0].y + v[3].y) / 2), color: "accent")
                name("b", Point2D(x: (v[1].x + v[5].x) / 2 + 0.25, y: (v[1].y + v[5].y) / 2 - 0.12), color: "accent")
            } else {
                let top = frame(apex)
                for (from, to) in [(0, 1), (1, 5)] { edge(v[from], v[to]) }
                for (from, to) in [(0, 4), (4, 5)] { edge(v[from], v[to], hidden: true) }
                for index in [0, 1, 5] { edge(v[index], top) }
                edge(v[4], top, hidden: true)
                // The height drops from the apex to the centre of the base; the slant height to the middle of a base edge.
                let centre = frame(o(width / 2, depth / 2, 0)), middle = frame(o(width / 2, 0, 0))
                helper(top, centre)
                helper(top, middle, color: "accent")
                canvas.dot(centre.x, centre.y, color: "second", visible: measured)
                name("h", Point2D(x: top.x + 0.2, y: (top.y + centre.y) / 2 + 0.15))
                name("s", Point2D(x: (top.x + middle.x) / 2 - 0.22, y: (top.y + middle.y) / 2 - 0.05), color: "accent")
                name("a", Point2D(x: (v[0].x + v[1].x) / 2, y: v[0].y - 0.3), color: "accent")
            }
        case "cylinder", "cone":
            let radius = r ?? 1, height = h ?? 1
            let squash = 0.3
            let apex = Point2D(x: 0, y: height)
            var key: [Point2D] = [Point2D(x: -radius, y: -squash * radius), Point2D(x: radius, y: squash * radius + (kind == "cylinder" ? height : 0))]
            key += [Point2D(x: radius, y: -squash * radius), Point2D(x: -radius, y: (kind == "cylinder" ? height : 0) + squash * radius), apex]
            let frame = SketchFrame(points: key)
            let scale = frame.scale
            let bottom = frame(Point2D(x: 0, y: 0)), up = frame(apex)
            let rx = scale * radius, ry = scale * squash * radius
            // Base: its front half is seen, its back half is hidden.
            arcCurve(centre: bottom, rx: rx, ry: ry, from: pi, to: 2 * pi, hidden: false, start: shape)
            arcCurve(centre: bottom, rx: rx, ry: ry, from: 0, to: pi, hidden: true, start: shape)
            if kind == "cylinder" {
                arcCurve(centre: up, rx: rx, ry: ry, from: 0, to: 2 * pi, hidden: false, start: shape)
                edge(Point2D(x: bottom.x - rx, y: bottom.y), Point2D(x: up.x - rx, y: up.y))
                edge(Point2D(x: bottom.x + rx, y: bottom.y), Point2D(x: up.x + rx, y: up.y))
                helper(up, Point2D(x: up.x + rx, y: up.y))
                helper(up, bottom, color: "accent")
                name("r", Point2D(x: up.x + rx / 2, y: up.y + 0.32),
                     instead: [Point2D(x: up.x + rx + 0.25, y: up.y)])
                name("h", Point2D(x: bottom.x - 0.25, y: (bottom.y + up.y) / 2), color: "accent")
                canvas.dot(up.x, up.y, color: "second", visible: measured)
            } else {
                edge(Point2D(x: bottom.x - rx, y: bottom.y), up)
                edge(Point2D(x: bottom.x + rx, y: bottom.y), up)
                helper(up, bottom, color: "accent")
                helper(bottom, Point2D(x: bottom.x + rx, y: bottom.y))
                canvas.dot(bottom.x, bottom.y, color: "second", visible: measured)
                name("h", Point2D(x: bottom.x - 0.25, y: (bottom.y + up.y) / 2), color: "accent")
                name("r", Point2D(x: bottom.x + rx / 2, y: bottom.y - 0.32),
                     instead: [Point2D(x: bottom.x + rx + 0.25, y: bottom.y)])
                name("g", Point2D(x: (bottom.x + rx + up.x) / 2 + 0.25, y: (bottom.y + up.y) / 2 + 0.05), color: "white")
            }
        default:
            let radius = r ?? 1
            let frame = SketchFrame(points: [Point2D(x: -radius, y: -radius), Point2D(x: radius, y: radius)], minX: 3.2, maxX: 6.8)
            let centre = frame(Point2D(x: 0, y: 0)), size = frame.scale * radius
            arcCurve(centre: centre, rx: size, ry: size, from: 0, to: 2 * pi, hidden: false, start: shape)
            arcCurve(centre: centre, rx: size, ry: 0.3 * size, from: pi, to: 2 * pi, hidden: false, start: shape)
            arcCurve(centre: centre, rx: size, ry: 0.3 * size, from: 0, to: pi, hidden: true, start: shape)
            helper(centre, Point2D(x: centre.x + size, y: centre.y))
            canvas.dot(centre.x, centre.y, color: "second", visible: measured)
            name("r", Point2D(x: centre.x + size / 2, y: centre.y + 0.32))
        }
        canvas.recordSteps(Teach.boundaries(steps: steps))
        var parameters: [Illustration.Parameter] = []
        func add(_ name: String, _ value: Double?) {
            guard let value else { return }
            parameters.append(Self.slider(name, label: name, value: value, min: min(1, value), max: max(6, value)))
        }
        switch kind {
        case "prism": add("a", a); add("b", b); add("h", h)
        case "pyramid": add("a", a); add("h", h)
        case "cylinder", "cone": add("r", r); add("h", h)
        default: add("r", r)
        }
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 0.6), parameters: parameters)
    }
}

// MARK: - Probability tree

extension PremadeFigure {
    /// The probability of every end of a two-stage tree, first stage by first stage: p(i)·p(j | i).
    static func treeLeaves(first: [Double], second: [[Double]]) -> [Double] {
        var leaves: [Double] = []
        for (index, p) in first.enumerated() {
            for q in second[index] { leaves.append(p * q) }
        }
        return leaves
    }

    private static func isDistribution(_ values: [Double]) -> Bool {
        values.allSatisfy { $0 >= 0 && $0 <= 1 } && abs(values.reduce(0, +) - 1) < 1e-6
    }

    func compileProbabilityTree(title: String, language: String) -> Illustration? {
        guard let names1 = stringsParam("events1"), let names2 = stringsParam("events2"), let first = numbersParam("p1"),
              (2...3).contains(names1.count), (2...3).contains(names2.count),
              Set(names1).count == names1.count, Set(names2).count == names2.count,
              (names1 + names2).allSatisfy({ $0.count <= 3 }), first.count == names1.count,
              let second = matrixParam("p2", rows: names1.count, columns: names2.count),
              Self.isDistribution(first), second.allSatisfy({ Self.isDistribution($0) }) else { return nil }
        var marked: [(Int, Int)] = []
        if let highlight = stringsParam("highlight") {
            for entry in highlight {
                let pair = entry.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                guard pair.count == 2, let i = names1.firstIndex(of: pair[0]), let j = names2.firstIndex(of: pair[1]),
                      !marked.contains(where: { $0 == (i, j) }) else { return nil }
                marked.append((i, j))
            }
        } else if params["highlight"] != nil {
            return nil
        }
        let leaves = Self.treeLeaves(first: first, second: second)
        var canvas = FigureCanvas(language: language)
        let n1 = names1.count, n2 = names2.count
        let steps = marked.isEmpty ? 3 : 4
        func p(_ value: Double) -> String { canvas.number(value, digits: 3) }

        // Words first.
        canvas.caption(canvas.say("Probabilidade de um ramo = produto das probabilidades ao longo dele",
                                  "Probability of a branch = product of the probabilities along it"),
                       row: 0, color: "white", visible: Anim.after(Teach.start(2)))
        if marked.isEmpty {
            canvas.caption(canvas.say("A soma dos ramos finais é 1", "The end branches add up to 1"), row: 1, color: "accent",
                           visible: Anim.after(Teach.start(2) + 0.6))
        } else {
            let terms = marked.map { leaves[$0.0 * n2 + $0.1] }
            let names = marked.map { "P(\(names1[$0.0])∩\(names2[$0.1]))" }
            let sum = terms.reduce(0, +)
            let line = names.joined(separator: " + ") + " = " + terms.map(p).joined(separator: " + ") + " = " + p(sum)
            canvas.caption(line, row: 1, color: "accent", visible: Anim.after(Teach.start(3)))
        }

        // Layout: the root on the left, the first stage in the middle, the ends on the right.
        let rootX = 0.9, firstX = 2.9, leafX = 5.1
        let leafCount = n1 * n2
        let gap = min(1.25, 3.7 / Double(max(leafCount - 1, 1)))
        let top = 3.0 + gap * Double(leafCount - 1) / 2
        func leafY(_ i: Int, _ j: Int) -> Double { top - gap * Double(i * n2 + j) }
        func nodeY(_ i: Int) -> Double { (leafY(i, 0) + leafY(i, n2 - 1)) / 2 }
        let rootY = 3.0
        canvas.dot(rootX, rootY, color: "white")

        // Step 1: the first stage and its probabilities.
        let shown1 = Anim.after(Teach.start(0) + 0.6)
        for i in 0..<n1 {
            canvas.growingLine(Point2D(x: rootX, y: rootY), Point2D(x: firstX - 0.3, y: nodeY(i)), start: Teach.start(0), end: Teach.start(0) + 0.6, color: "white")
            canvas.ring(firstX, nodeY(i), radius: 0.3, text: names1[i], color: "accent", visible: shown1)
            let above = nodeY(i) >= rootY
            canvas.label(p(first[i]), (rootX + firstX) / 2 - 0.2, (rootY + nodeY(i)) / 2 + (above ? 0.25 : -0.25), anchor: "center",
                         color: "muted", visible: shown1)
        }
        // Step 2: the second stage, with probabilities given the first outcome.
        let shown2 = Anim.after(Teach.start(1) + 0.6)
        for i in 0..<n1 {
            for j in 0..<n2 {
                let color = marked.contains(where: { $0 == (i, j) }) ? "accent" : "white"
                canvas.growingLine(Point2D(x: firstX + 0.3, y: nodeY(i)), Point2D(x: leafX - 0.3, y: leafY(i, j)),
                                   start: Teach.start(1), end: Teach.start(1) + 0.6, color: color)
                let above = leafY(i, j) >= nodeY(i)
                canvas.label(p(second[i][j]), (firstX + leafX) / 2, (nodeY(i) + leafY(i, j)) / 2 + (above ? 0.25 : -0.25), anchor: "center",
                             color: "muted", visible: shown2)
                canvas.ring(leafX, leafY(i, j), radius: 0.3, text: names2[j], color: color, visible: shown2)
            }
        }
        // Step 3: the probability of every end branch, as a product.
        let shown3 = Anim.after(Teach.start(2))
        for i in 0..<n1 {
            for j in 0..<n2 {
                let color = marked.contains(where: { $0 == (i, j) }) ? "accent" : "white"
                let text = "\(names1[i])∩\(names2[j]): \(p(first[i]))·\(p(second[i][j])) = \(p(first[i] * second[i][j]))"
                canvas.label(text, leafX + 0.45, leafY(i, j), anchor: "leading", color: color, visible: shown3)
            }
        }
        canvas.recordSteps(Teach.boundaries(steps: steps))
        var parameters: [Illustration.Parameter] = []
        if n1 == 2 { parameters.append(Self.slider("p", label: "P(\(names1[0]))", value: first[0], min: 0.05, max: 0.95)) }
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps) + 0.6), parameters: parameters)
    }
}

// MARK: - Venn diagram

extension PremadeFigure {
    /// The value in every region of a Venn diagram of two or three sets. Keys are masks:
    /// bit 0 is A, bit 1 is B, bit 2 is C; 0 is outside all of them (present only when the universe is known).
    /// Nil when some region would be negative: the numbers cannot belong to sets.
    static func vennRegions(sets: Int, a: Double, b: Double, c: Double = 0, ab: Double, ac: Double = 0, bc: Double = 0,
                            abc: Double = 0, universe: Double?) -> [Int: Double]? {
        var regions: [Int: Double] = [:]
        if sets == 2 {
            regions = [1: a - ab, 2: b - ab, 3: ab]
        } else if sets == 3 {
            regions = [7: abc, 3: ab - abc, 5: ac - abc, 6: bc - abc,
                       1: a - ab - ac + abc, 2: b - ab - bc + abc, 4: c - ac - bc + abc]
        } else {
            return nil
        }
        guard regions.values.allSatisfy({ $0 >= -1e-9 && $0.isFinite }) else { return nil }
        regions = regions.mapValues { max($0, 0) }
        if let universe {
            let inside = regions.values.reduce(0, +)
            guard universe - inside >= -1e-9 else { return nil }
            regions[0] = max(universe - inside, 0)
        }
        return regions
    }

    struct VennCircle {
        var x: Double
        var y: Double
        var r: Double

        func contains(_ px: Double, _ py: Double) -> Bool { hypot(px - x, py - y) <= r }
    }

    static func vennCircles(sets: Int) -> [VennCircle] {
        sets == 2
            ? [VennCircle(x: 3.9, y: 3.0, r: 1.5), VennCircle(x: 6.1, y: 3.0, r: 1.5)]
            : [VennCircle(x: 4.25, y: 3.5, r: 1.25), VennCircle(x: 5.75, y: 3.5, r: 1.25), VennCircle(x: 5.0, y: 2.25, r: 1.25)]
    }

    static func vennMask(_ circles: [VennCircle], _ x: Double, _ y: Double) -> Int {
        circles.enumerated().reduce(0) { $0 | (circles[$1.offset].contains(x, y) ? 1 << $1.offset : 0) }
    }

    /// A point inside each region, near its centre of mass, by sampling the universe.
    static func vennLabelSpots(_ circles: [VennCircle], universe: PictureBox) -> [Int: Point2D] {
        var sums: [Int: (x: Double, y: Double, n: Double)] = [:]
        var samples: [Int: [Point2D]] = [:]
        let step = 0.04
        var y = universe.minY + step / 2
        while y < universe.maxY {
            var x = universe.minX + step / 2
            while x < universe.maxX {
                let mask = vennMask(circles, x, y)
                var entry = sums[mask] ?? (0, 0, 0)
                entry.x += x; entry.y += y; entry.n += 1
                sums[mask] = entry
                samples[mask, default: []].append(Point2D(x: x, y: y))
                x += step
            }
            y += step
        }
        var spots: [Int: Point2D] = [:]
        for (mask, entry) in sums where entry.n > 0 {
            let centre = Point2D(x: entry.x / entry.n, y: entry.y / entry.n)
            if mask != 0, let inside = samples[mask] {
                // Inside a circle, away from every outline: the number must not touch one. Up to 0.45 clear counts the same,
                // and among those the point nearest the centre of mass wins.
                func score(_ point: Point2D) -> Double {
                    let clear = circles.map { abs(hypot(point.x - $0.x, point.y - $0.y) - $0.r) }.min() ?? 0.45
                    return min(clear, 0.45) - 0.01 * point.distance(to: centre)
                }
                spots[mask] = inside.max { score($0) < score($1) }
            } else if vennMask(circles, centre.x, centre.y) == mask {
                // Outside every circle: the centre of mass.
                spots[mask] = centre
            } else if let nearest = samples[mask]?.min(by: { $0.distance(to: centre) < $1.distance(to: centre) }) {
                spots[mask] = nearest
            }
        }
        return spots
    }

    func compileVennDiagram(title: String, language: String) -> Illustration? {
        let sets = Int(numberParam("sets") ?? (params["C"] != nil ? 3 : 2))
        guard sets == 2 || sets == 3, let a = numberParam("A"), let b = numberParam("B"), let ab = numberParam("AB") else { return nil }
        let probability = (textParam("measure") ?? "count") == "probability"
        guard ["count", "probability"].contains(textParam("measure") ?? "count") else { return nil }
        let c = sets == 3 ? numberParam("C") : 0, ac = sets == 3 ? numberParam("AC") : 0
        let bc = sets == 3 ? numberParam("BC") : 0, abc = sets == 3 ? numberParam("ABC") : 0
        guard let c, let ac, let bc, let abc else { return nil }
        let universe = numberParam("U")
        if probability, let universe, abs(universe - 1) > 1e-9 { return nil }
        guard [a, b, c, ab, ac, bc, abc].allSatisfy({ $0 >= 0 && $0 <= 1e6 }),
              let regions = Self.vennRegions(sets: sets, a: a, b: b, c: c, ab: ab, ac: ac, bc: bc, abc: abc,
                                             universe: probability ? (universe ?? 1) : universe) else { return nil }
        let circles = Self.vennCircles(sets: sets)
        let room: PictureBox = (0.6, 9.4, 0.95, 5.05)
        let spots = Self.vennLabelSpots(circles, universe: room)
        var canvas = FigureCanvas(language: language)
        let steps = 3
        let names = ["A", "B", "C"]
        func value(_ x: Double) -> String { canvas.number(x, digits: 3) }
        func size(_ name: String) -> String { probability ? "P(\(name))" : "|\(name)|" }

        // Words first.
        let union = a + b + c - ab - ac - bc + abc
        let symbolic: String, numeric: String
        if sets == 2 {
            symbolic = "\(size("A∪B")) = \(size("A")) + \(size("B")) − \(size("A∩B"))"
            numeric = "= \(value(a)) + \(value(b)) − \(value(ab)) = \(value(union))"
        } else {
            symbolic = "\(size("A∪B∪C")) = \(size("A")) + \(size("B")) + \(size("C")) − \(size("A∩B")) − \(size("A∩C")) − \(size("B∩C")) + \(size("A∩B∩C"))"
            numeric = "= \(value(a)) + \(value(b)) + \(value(c)) − \(value(ab)) − \(value(ac)) − \(value(bc)) + \(value(abc)) = \(value(union))"
        }
        var outside = ""
        if let rest = regions[0], let total = probability ? 1.0 : universe {
            outside = canvas.say("  ·  fora: \(value(total)) − \(value(union)) = \(value(rest))", "  ·  outside: \(value(total)) − \(value(union)) = \(value(rest))")
        }
        canvas.caption(symbolic, row: 0, color: "white", visible: Anim.after(Teach.start(2)))
        canvas.caption(numeric + outside, row: 1, color: "accent", visible: Anim.after(Teach.start(2)))

        // Step 1: the universe and the sets.
        canvas.box(room.minX, room.minY, width: room.maxX - room.minX, height: room.maxY - room.minY, color: "muted", visible: Anim.after(0.2))
        canvas.label(canvas.say("U", "U"), room.minX + 0.25, room.maxY - 0.25, anchor: "center", color: "muted", visible: Anim.after(0.2))
        let colors = ["accent", "second", "white"]
        for (index, circle) in circles.enumerated() {
            let start = Teach.start(0) + 0.4 * Double(index)
            canvas.curve(x: "\(Anim.n(circle.x)) + \(Anim.n(circle.r))*cos(s)", y: "\(Anim.n(circle.y)) + \(Anim.n(circle.r))*sin(s)",
                         from: "0", to: "\(Anim.n(2 * Double.pi))*\(Anim.ramp(start, start + 0.8))", color: colors[index])
            let spotX = sets == 2 ? circle.x + (index == 0 ? -1.1 : 1.1) : (index == 2 ? circle.x + 1.5 : circle.x + (index == 0 ? -1.0 : 1.0))
            let spotY = index == 2 ? circle.y - circle.r + 0.1 : circle.y + circle.r + 0.2
            canvas.label(names[index], spotX, spotY, anchor: "center", color: colors[index], visible: Anim.after(start + 0.4))
        }
        // Step 2: the number in each region.
        for (rank, mask) in regions.keys.sorted().enumerated() {
            guard let spot = spots[mask] else { continue }
            let shown = Anim.after(Teach.start(1) + 0.15 * Double(rank))
            let text = mask == 0 ? canvas.say("fora: ", "outside: ") + value(regions[mask] ?? 0) : value(regions[mask] ?? 0)
            let color = mask == 0 ? "muted" : (mask.nonzeroBitCount >= 2 ? "accent" : "white")
            if mask == 0 {
                canvas.label(text, room.maxX - 0.2, room.minY + 0.35, anchor: "trailing", color: color, visible: shown)
            } else {
                canvas.label(text, spot.x, spot.y, anchor: "center", color: color, visible: shown)
            }
        }
        canvas.recordSteps(Teach.boundaries(steps: steps, grow: 1.1))
        var parameters: [Illustration.Parameter] = []
        let upper = sets == 2 ? min(a, b) : min(ab, ac, bc)
        let name = sets == 2 ? "AB" : "ABC"
        let current = sets == 2 ? ab : abc
        parameters.append(Self.slider(name, label: probability ? "P(\(sets == 2 ? "A∩B" : "A∩B∩C"))" : "|\(sets == 2 ? "A∩B" : "A∩B∩C")|",
                                      value: current, min: 0, max: max(upper, current)))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: Teach.finish(steps: steps, grow: 1.1) + 0.8), parameters: parameters)
    }
}
