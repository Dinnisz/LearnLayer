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
        /// parameter, so the axes stay put while the student drags.
        var yRange: ClosedRange<Double> {
            guard let parsed else { return 0...1 }
            let candidates: [Double?] = draggableParameter.map { [$0.min, $0.value, $0.max] } ?? [nil]
            var low = 0.0, high = 0.0
            for value in candidates {
                for step in 0...60 {
                    let y = self.y(at: xMin + (xMax - xMin) * Double(step) / 60, parameter: value, expression: parsed)
                    guard y.isFinite else { continue }
                    low = Swift.min(low, y)
                    high = Swift.max(high, y)
                }
            }
            if high - low < 1e-9 { return low...(low + 1) }
            let margin = (high - low) * 0.05
            return (low - (low < 0 ? margin : 0))...(high + margin)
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
            case xLabel, yLabel, variable, expression, xMin, xMax, parameters, draggable, area, showsCar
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
            parameters: [Parameter], draggable: String?, area: Area?, showsCar: Bool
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

    static func loadMock() -> ExplanationScript? {
        guard let url = Bundle.main.url(forResource: "MockExplanation", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(ExplanationScript.self, from: data)
    }
}
