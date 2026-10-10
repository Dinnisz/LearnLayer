//
//  ProblemVariant.swift
//  LearnLayer
//

import Foundation

/// The same exam question with new numbers, to practise after solving it.
/// The model only writes the statement and picks the values; the app works
/// out the answer itself from the original question's (checked) formula, so
/// a variant can't come with a wrong answer.
struct ProblemVariant: Decodable {
    /// The question, self-contained, with the new givens.
    var statement: String
    var values: [Value]
    /// The SI unit the answer comes out in ("V/m"); empty when it has none.
    var unit: String
    var hint: String

    struct Value: Decodable {
        var name: String
        /// In SI units.
        var value: Double
    }

    /// The answer, from the original formula with these values; nil when the
    /// values don't cover the formula or the maths is undefined there.
    func answer(using formula: Expression) -> Double? {
        let given = Dictionary(values.map { ($0.name, $0.value) }, uniquingKeysWith: { first, _ in first })
        guard formula.variables.isSubset(of: Set(given.keys)) else { return nil }
        let result = formula.evaluate(given)
        return result.isFinite ? result : nil
    }

    /// A typed answer agrees within 2% (rounding, g = 9.8 or 9.81).
    static func agrees(_ typed: Double, with expected: Double) -> Bool {
        if expected == 0 { return abs(typed) < 1e-9 }
        return abs(typed - expected) <= 0.02 * abs(expected)
    }

    static func format(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude != 0, magnitude < 1e-3 || magnitude >= 1e5 {
            return String(format: "%.3e", value).replacingOccurrences(of: "e", with: " × 10^")
        }
        return String(format: "%.4g", value)
    }
}

enum VariantPrompt {
    static func system(language: String) -> String {
        """
        You write practice variants of exam questions, in \\(language), keeping the \\
        exam's notation. Given a question part and the formula of its answer, write \\
        the same question with new, realistic numbers: same physics or maths, same \\
        method, different values. Rules:
        - "values": one entry for every name in the formula, each "value" in SI \\
        units (metres, not centimetres), including constants such as eps0 or g \\
        with their usual values. Names exactly as in the formula.
        - "statement": the full question, self-contained (include what the \\
        original group's text set up), giving each value in a natural unit, and \\
        asking for one number. Plain text with Unicode maths (σ, ε₀, ², √), never LaTeX.
        - "unit": the SI unit of the answer the formula gives ("V/m", "J"), or "" \\
        if it has none.
        - "hint": one hint that does not give the answer away.
        - Never give the answer, its formula or any step of the method: the \\
        student must work it out. Ask in the exam's own words.
        Reply with JSON only.
        """
    }

    static func user(groupText: String, label: String, asks: String, formula: String) -> String {
        """
        The exam's text:
        \(groupText)

        The part to vary: \(label), which asks: \(asks)
        Formula of its answer (ASCII): \(formula)
        """
    }

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["statement", "values", "unit", "hint"],
        "properties": [
            "statement": ["type": "string"],
            "values": [
                "type": "array",
                "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["name", "value"],
                    "properties": ["name": ["type": "string"], "value": ["type": "number"]],
                ],
            ],
            "unit": ["type": "string"],
            "hint": ["type": "string"],
        ],
    ]
}
