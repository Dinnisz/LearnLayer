//
//  ExplanationScript.swift
//  LearnLayer
//

import Foundation

/// The JSON of steps an explanation is animated from, written by the LLM
/// (or Resources/MockExplanation.json in tests). The model only describes
/// steps and a curve; the app decides how to animate them.
struct ExplanationScript: Codable {
    /// "direct": a formula to understand, so it is explained straight away.
    /// "guided": something the student can work out, so it starts with a question.
    enum Mode: String, Codable {
        case direct, guided
    }

    var mode: Mode?
    /// The school subject, in a word or two ("Physics", "Calculus").
    var subject: String?
    var equation: String
    var steps: [Step]
    var graph: Graph?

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

    /// y = c₀ + c₁x + c₂x² + …, drawn for x in xMin...xMax. One coefficient can
    /// be tied to a parameter the student drags (e.g. ½a for x(t) = … + ½at²).
    struct Graph: Codable {
        var xLabel: String
        var yLabel: String
        var xMin: Double
        var xMax: Double
        var coefficients: [Double]
        var parameter: Parameter?
        /// Show a car whose position follows y, for position-against-time graphs.
        var showsCar: Bool

        struct Parameter: Codable {
            var name: String
            var coefficientIndex: Int
            var scale: Double
            var value: Double
            var min: Double
            var max: Double
        }

        func y(at x: Double, parameter value: Double? = nil) -> Double {
            var coefficients = self.coefficients
            if let parameter, coefficients.indices.contains(parameter.coefficientIndex) {
                coefficients[parameter.coefficientIndex] = parameter.scale * (value ?? parameter.value)
            }
            return coefficients.enumerated().reduce(0) { sum, term in sum + term.element * pow(x, Double(term.offset)) }
        }

        /// The y range over the whole domain and every allowed parameter value,
        /// so the axes stay put while the student drags.
        var yRange: ClosedRange<Double> {
            let values = [parameter?.min, parameter?.value, parameter?.max].compactMap { $0 }
            var low = 0.0, high = 0.0
            for value in values.isEmpty ? [Double?.none] : values.map(Optional.some) {
                for step in 0...40 {
                    let y = self.y(at: xMin + (xMax - xMin) * Double(step) / 40, parameter: value)
                    low = Swift.min(low, y)
                    high = Swift.max(high, y)
                }
            }
            return high - low < 1e-9 ? low...(low + 1) : low...high
        }

        /// Value of the parameter that makes the curve pass through (x, y).
        func parameterValue(through x: Double, y: Double) -> Double? {
            guard let parameter, coefficients.indices.contains(parameter.coefficientIndex) else { return nil }
            let power = pow(x, Double(parameter.coefficientIndex))
            guard abs(power * parameter.scale) > 1e-9 else { return nil }
            let rest = self.y(at: x, parameter: 0)
            return (y - rest) / (parameter.scale * power)
        }
    }

    static func loadMock() -> ExplanationScript? {
        guard let url = Bundle.main.url(forResource: "MockExplanation", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(ExplanationScript.self, from: data)
    }
}
