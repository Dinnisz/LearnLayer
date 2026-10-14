//
//  ExplanationScript.swift
//  LearnLayer
//

import Foundation

/// The JSON of steps an explanation is animated from, written by the LLM
/// (or Resources/MockExplanation.json in tests). The model only describes
/// steps and a curve; the app decides how to animate them.
struct ExplanationScript: Codable {
    /// From an earlier format; the student now picks how to be helped instead.
    enum Mode: String, Codable {
        case direct, guided
    }

    var mode: Mode?
    /// The school subject, in a word or two ("Physics", "Calculus").
    var subject: String?
    var equation: String
    var steps: [Step]
    var graph: Graph?
    var checks: [Check]?
    /// What each symbol or term means, shown when the pointer rests on it.
    var symbols: [Symbol]?
    /// The equation solved line by line, like a worked solution on paper.
    var solving: [SolvingLine]?
    /// Numeric params for a premade figure the app draws locally.
    var premade: PremadeFigure?
    /// True when a free-form picture is needed and no premade applies.
    var needsFigure: Bool?

    struct SolvingLine: Codable, Hashable {
        /// The equation at this point, in Unicode ("2x = 4").
        var line: String
        /// What was done to get here ("Subtract 3 from both sides"); empty for the first line.
        var move: String
    }

    struct Symbol: Codable, Hashable {
        /// The piece of the equation, copied exactly.
        var target: String
        /// A few words: "acceleration", "initial position".
        var meaning: String
    }

    struct Step: Codable {
        enum Kind: String, Codable {
            case question, hint, step, animation
        }

        var kind: Kind
        var text: String?
        /// For a question: the piece of the equation that answers it.
        var answer: String?
        var marks: [Mark]?
        /// Draw the graph (and the car, if it has one).
        var showsGraph: Bool?
    }

    struct Mark: Codable, Hashable {
        enum Style: String, Codable {
            case circle, underline
        }

        var style: Style
        /// The piece of the equation to mark, copied exactly, e.g. "a" or "½at²".
        var target: String
    }

    /// A curve y = f(x) the app draws and evaluates itself, from an
    /// expression the model writes (e.g. "A*sin(w*x + p)"). One parameter can
    /// be dragged, and an optional shaded area shows an integral.
    struct Graph: Codable {
        var xLabel: String
        var yLabel: String
        /// The horizontal variable in `expression`, e.g. "x" or "t".
        var variable: String
        var expression: String
        var xMin: Double
        var xMax: Double
        /// Values for every other name in the expression.
        var parameters: [Parameter]
        /// Name of the parameter the student drags, if any.
        var draggable: String?
        var area: Area?
        /// Show a car whose position follows y, for position-against-time graphs.
        var showsCar: Bool
        /// Points the solution computes: an endpoint value, or where the curve meets the asked level.
        var marks: [Mark]
        /// The 1-based step that introduces the curve. Nil shows it with every step.
        var curveStep: Int?

        /// A point on the curve, shown from `step` onward.
        struct Mark: Codable, Equatable {
            /// "value" for h(a) = …, "crossing" for where the curve meets the asked level.
            var role: String
            var x: Double
            var y: Double
            var label: String
            /// 1-based card that uses this point. Nil shows it with the curve.
            var step: Int?
        }

        struct Parameter: Codable {
            var name: String
            var value: Double
            var min: Double
            var max: Double
        }

        /// The area under the curve between two x values; `to` can be dragged.
        struct Area: Codable {
            var from: Double
            var to: Double
            var draggableBound: Bool
        }

        // MARK: Evaluating

        var parsed: Expression? { try? Expression(expression) }

        var draggableParameter: Parameter? {
            parameters.first { $0.name == draggable }
        }

        func values(overriding value: Double? = nil) -> [String: Double] {
            var values = Dictionary(
                parameters.map { (Expression.asciiSubscripts($0.name), $0.value) }, uniquingKeysWith: { first, _ in first }
            )
            if let draggable, let value { values[Expression.asciiSubscripts(draggable)] = value }
            return values
        }

        func y(at x: Double, parameter value: Double? = nil, expression parsed: Expression? = nil) -> Double {
            guard let parsed = parsed ?? self.parsed else { return .nan }
            var values = values(overriding: value)
            values[Expression.asciiSubscripts(variable)] = x
            return parsed.evaluate(values)
        }

        /// Whether the curve can be drawn: it parses and has finite values.
        var isDrawable: Bool {
            let known = Set(parameters.map { Expression.asciiSubscripts($0.name) } + [Expression.asciiSubscripts(variable)])
            guard xMax > xMin, let parsed, parsed.variables.subtracting(known).isEmpty
            else { return false }
            return (0...20).contains { y(at: xMin + (xMax - xMin) * Double($0) / 20, expression: parsed).isFinite }
        }

        /// The y range over the domain and the whole range of the draggable
        /// parameter, so the axes stay put while the student drags. Extremes
        /// that would flatten the curve the student actually sees are left
        /// outside the window: that curve keeps about a third of the height.
        var yRange: ClosedRange<Double> {
            guard let parsed else { return 0...1 }
            func samples(_ value: Double?) -> [Double] {
                (0...60).compactMap { step -> Double? in
                    let y = self.y(at: xMin + (xMax - xMin) * Double(step) / 60, parameter: value, expression: parsed)
                    return y.isFinite ? y : nil
                }
            }
            let shown = samples(draggableParameter?.value)
            var extremes: [Double] = []
            for value in draggableParameter.map({ [$0.min, $0.max] }) ?? [] {
                extremes.append(contentsOf: samples(value))
            }
            var low = 0.0, high = 0.0
            for y in shown + extremes {
                low = Swift.min(low, y)
                high = Swift.max(high, y)
            }
            if let curveLow = shown.min(), let curveHigh = shown.max() {
                let span = Swift.max(curveHigh - curveLow, 1e-6)
                if high - low > span / 0.35 {
                    let pad = span * 0.45
                    low = Swift.min(0, curveLow) - (curveLow < 0 ? pad : 0)
                    high = curveHigh + pad
                    if showsCar { low = Swift.min(low, 0) }
                }
            }
            // A spike at one end of a wide window flattens the rest into a stub.
            // Keep the central bulk, and always the marks and a crossing of 0.
            if shown.count >= 8 {
                let sorted = shown.sorted()
                let clipLow = sorted[Int(Double(sorted.count - 1) * 0.08)]
                let clipHigh = sorted[Int(Double(sorted.count - 1) * 0.92)]
                let central = Swift.max(clipHigh - clipLow, 1e-6)
                if high - low > central * 4 {
                    let markYs = marks.map(\.y).filter(\.isFinite)
                    low = Swift.min(clipLow, markYs.min() ?? clipLow)
                    high = Swift.max(clipHigh, markYs.max() ?? clipHigh)
                    if (low < 0 && high > 0) || marks.contains(where: { abs($0.y) < 1e-6 }) {
                        low = Swift.min(low, 0)
                        high = Swift.max(high, 0)
                    }
                }
            }
            if let fitted = Self.fittedWindow(samples: shown, marks: marks.map(\.y)) {
                return fitted
            }
            if high - low < 1e-9 { return low...(low + 1) }
            let margin = (high - low) * 0.05
            return (low - (low < 0 ? margin : 0))...(high + margin)
        }

        /// Endpoint marks and the crossing of zero stay on screen. A spike
        /// many times taller than those marks is left outside the window,
        /// so the sign change is not drawn flat against the axis.
        static func fittedWindow(samples: [Double], marks: [Double]) -> ClosedRange<Double>? {
            let marks = marks.filter(\.isFinite)
            guard let markLow = marks.min(), let markHigh = marks.max() else { return nil }
            let markSpan = max(markHigh - markLow, 1)
            let finite = samples.filter(\.isFinite)
            let rawLow = finite.min() ?? markLow
            let rawHigh = finite.max() ?? markHigh
            guard rawHigh - rawLow > markSpan * 4 else { return nil }
            var low = min(markLow, markHigh)
            var high = max(markLow, markHigh)
            if low < 0 || high > 0 || marks.contains(where: { abs($0) < 1e-9 }) {
                low = min(low, 0)
                high = max(high, 0)
            }
            let near = finite.filter { $0 >= low - markSpan && $0 <= high + markSpan }
            if let nearLow = near.min() { low = min(low, nearLow) }
            if let nearHigh = near.max() { high = max(high, nearHigh) }
            if high - low < 1e-6 { high = low + 1 }
            let pad = (high - low) * 0.08
            return (low - pad)...(high + pad)
        }

        /// The window the marks actually use, when the given domain is many
        /// times wider and would leave the curve as a stub in one corner.
        func fittedToMarks() -> Graph {
            var copy = withReadableCurve()
            let xs = marks.map(\.x).filter(\.isFinite)
            guard let low = xs.min(), let high = xs.max(), high > low else { return copy }
            let span = high - low
            guard copy.xMax - copy.xMin > span * 3 else { return copy }
            let pad = Swift.max(0.15, span * 0.12)
            copy.xMin = low - pad
            copy.xMax = high + pad
            return copy
        }

        /// A longer time axis when the given window keeps a position-against-time
        /// curve in a stub at the origin. Other graphs keep the domain they were given.
        func withReadableCurve() -> Graph {
            var copy = self
            let domain = readableTimeDomain()
            copy.xMin = domain.0
            copy.xMax = domain.1
            return copy
        }

        private func readableTimeDomain() -> (Double, Double) {
            guard showsCar || variable == "t", xMax > xMin, parsed != nil else { return (xMin, xMax) }
            let parameter = draggableParameter?.value
            func travel(to high: Double) -> Double {
                let start = y(at: xMin, parameter: parameter)
                var peak = 0.0
                for step in 1...30 {
                    let x = xMin + (high - xMin) * Double(step) / 30
                    let value = y(at: x, parameter: parameter)
                    if value.isFinite, start.isFinite { peak = Swift.max(peak, abs(value - start)) }
                }
                return peak
            }
            let given = travel(to: xMax)
            if xMax - xMin >= 3, given >= 1 { return (xMin, xMax) }
            var high = Swift.max(xMax, xMin + 3)
            for _ in 0..<8 {
                let moved = travel(to: high)
                if moved >= Swift.max(2, given * 3), high - xMin >= 3 { return (xMin, high) }
                let next = xMin + (high - xMin) * 1.5
                if next - xMin > 24 { return (xMin, next) }
                high = next
            }
            return (xMin, high)
        }

        /// The value of the draggable parameter that makes the curve pass
        /// closest to (x, y), found numerically.
        func parameterValue(through x: Double, y target: Double) -> Double? {
            guard let parameter = draggableParameter, let parsed else { return nil }
            func miss(_ value: Double) -> Double {
                let y = self.y(at: x, parameter: value, expression: parsed)
                return y.isFinite ? abs(y - target) : .infinity
            }
            var best = parameter.value, bestMiss = Double.infinity
            for step in 0...200 {
                let value = parameter.min + (parameter.max - parameter.min) * Double(step) / 200
                let m = miss(value)
                if m < bestMiss { (best, bestMiss) = (value, m) }
            }
            // Refine around the best sample.
            let width = (parameter.max - parameter.min) / 200
            var low = Swift.max(parameter.min, best - width), high = Swift.min(parameter.max, best + width)
            for _ in 0..<30 {
                let a = low + (high - low) / 3, b = high - (high - low) / 3
                if miss(a) < miss(b) { high = b } else { low = a }
            }
            return (low + high) / 2
        }

        /// ∫ y dx from `from` to `to`, by Simpson's rule.
        func integral(from a: Double, to b: Double, parameter value: Double? = nil) -> Double {
            guard let parsed else { return .nan }
            let n = 200
            let h = (b - a) / Double(n)
            var sum = y(at: a, parameter: value, expression: parsed) + y(at: b, parameter: value, expression: parsed)
            for i in 1..<n {
                sum += (i % 2 == 0 ? 2 : 4) * y(at: a + Double(i) * h, parameter: value, expression: parsed)
            }
            return sum * h / 3
        }

        // MARK: Older format

        private enum CodingKeys: String, CodingKey {
            case xLabel, yLabel, variable, expression, xMin, xMax, parameters, draggable, area, showsCar, marks, curveStep
            case coefficients, parameter
        }

        private struct LegacyParameter: Codable {
            var name: String
            var coefficientIndex: Int
            var scale: Double
            var value: Double
            var min: Double
            var max: Double
        }

        init(
            xLabel: String, yLabel: String, variable: String, expression: String, xMin: Double, xMax: Double,
            parameters: [Parameter], draggable: String?, area: Area?, showsCar: Bool,
            marks: [Mark] = [], curveStep: Int? = nil
        ) {
            self.xLabel = xLabel
            self.yLabel = yLabel
            self.variable = variable
            self.expression = expression
            self.xMin = xMin
            self.xMax = xMax
            self.parameters = parameters
            self.draggable = draggable
            self.area = area
            self.showsCar = showsCar
            self.marks = marks
            self.curveStep = curveStep
        }

        /// Reads both the current format and the earlier polynomial one
        /// (coefficients + one parameter), which saved review cards still use.
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            xLabel = try container.decode(String.self, forKey: .xLabel)
            yLabel = try container.decode(String.self, forKey: .yLabel)
            xMin = try container.decode(Double.self, forKey: .xMin)
            xMax = try container.decode(Double.self, forKey: .xMax)
            showsCar = try container.decodeIfPresent(Bool.self, forKey: .showsCar) ?? false
            area = try container.decodeIfPresent(Area.self, forKey: .area)
            marks = try container.decodeIfPresent([Mark].self, forKey: .marks) ?? []
            curveStep = try container.decodeIfPresent(Int.self, forKey: .curveStep)
            if let expression = try container.decodeIfPresent(String.self, forKey: .expression) {
                self.expression = expression
                variable = try container.decodeIfPresent(String.self, forKey: .variable) ?? "x"
                parameters = try container.decodeIfPresent([Parameter].self, forKey: .parameters) ?? []
                draggable = try container.decodeIfPresent(String.self, forKey: .draggable)
                return
            }
            let coefficients = try container.decode([Double].self, forKey: .coefficients)
            let legacy = try container.decodeIfPresent(LegacyParameter.self, forKey: .parameter)
            variable = "x"
            var terms: [String] = []
            for (power, coefficient) in coefficients.enumerated() {
                let factor = legacy?.coefficientIndex == power ? "\(legacy!.scale)*\(legacy!.name)" : "\(coefficient)"
                terms.append(power == 0 ? factor : "\(factor)*x^\(power)")
            }
            expression = terms.joined(separator: " + ")
            if let legacy {
                parameters = [Parameter(name: legacy.name, value: legacy.value, min: legacy.min, max: legacy.max)]
                draggable = legacy.name
            } else {
                parameters = []
                draggable = nil
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(xLabel, forKey: .xLabel)
            try container.encode(yLabel, forKey: .yLabel)
            try container.encode(variable, forKey: .variable)
            try container.encode(expression, forKey: .expression)
            try container.encode(xMin, forKey: .xMin)
            try container.encode(xMax, forKey: .xMax)
            try container.encode(parameters, forKey: .parameters)
            try container.encodeIfPresent(draggable, forKey: .draggable)
            try container.encodeIfPresent(area, forKey: .area)
            try container.encode(showsCar, forKey: .showsCar)
            if !marks.isEmpty { try container.encode(marks, forKey: .marks) }
            try container.encodeIfPresent(curveStep, forKey: .curveStep)
        }
    }

    /// A claim the app checks numerically before showing it, so it never
    /// animates wrong maths: two expressions are equal, one is the derivative
    /// of the other, or a definite integral has a value.
    struct Check: Codable {
        enum Kind: String, Codable {
            case equal, derivative, integral
            /// `left` tends to `right` as `variable` grows very large.
            case limit
            /// `left` jumps by `right` as `variable` crosses 0.
            case jump
        }

        /// Which values to try: "any" includes negatives (below a plane, σ < 0).
        enum Domain: String, Codable {
            case positive, any
        }

        var kind: Kind
        var left: String
        var right: String
        /// For derivative and integral: the variable.
        var variable: String?
        /// For integral: the bounds, as expressions.
        var from: String?
        var to: String?
        var domain: Domain?
    }

    /// A question that says α when the equation (and the answer symbol) use a.
    /// The Greek letter is rewritten to the symbol copied from the equation.
    /// Left alone when the equation itself uses the Greek letter.
    static func aligningParameterSymbol(in text: String, equation: String, symbol: String?) -> String {
        let pairs = [("α", "a"), ("β", "b"), ("γ", "g"), ("θ", "t"), ("λ", "l"), ("μ", "m"), ("ω", "w"), ("φ", "f"), ("ρ", "r"), ("δ", "d")]
        guard let symbol, !symbol.isEmpty else { return text }
        var result = text
        for (greek, latin) in pairs where symbol == latin {
            guard equation.contains(latin), !equation.contains(greek) else { continue }
            result = result.replacingOccurrences(of: greek, with: latin)
        }
        return result
    }

    static func loadMock() -> ExplanationScript? {
        guard let url = Bundle.main.url(forResource: "MockExplanation", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(ExplanationScript.self, from: data)
    }
}
