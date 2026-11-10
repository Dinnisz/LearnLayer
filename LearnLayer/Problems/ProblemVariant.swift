//
//  ProblemVariant.swift
//  LearnLayer
//

import Foundation

/// The same exam question with new numbers, to practise after solving it.
/// The model only writes the question; the app decides what is right, so a
/// variant can't come with a wrong answer:
/// - a number is worked out from the original question's (checked) formula
///   with the variant's values;
/// - a function solving a differential equation is right when it satisfies
///   the equation, tested numerically, so "a particular solution" accepts
///   every correct one.
struct ProblemVariant: Decodable {
    enum Kind: String, Decodable {
        case number, function
    }

    var kind: Kind
    /// The question, self-contained, with the new givens.
    var statement: String
    /// For a number: the values of the formula's names, in SI units.
    var values: [Value]
    /// The SI unit the answer comes out in ("V/m"); empty when it has none.
    var unit: String
    var hint: String
    /// For a function: its variable ("t"); the equation's two sides, in y,
    /// y1 = y′, y2 = y″, y3, y4 and the variable; whether y = 0 is excluded;
    /// and one solution to show.
    var variable: String?
    var left: String?
    var right: String?
    var nonZero: Bool?
    var example: String?

    struct Value: Decodable {
        var name: String
        var value: Double
        var unit: String?
    }

    /// Names that need no value in the statement (the student knows them).
    private static let constants: Set<String> = ["eps0", "mu0", "g", "k", "c", "h", "G", "e"]

    /// The statement as the student reads it: the app writes the numbers and
    /// the equation into the placeholders, so they are exactly the ones it
    /// checks against. Nil when the statement leaves out a value the formula
    /// needs, or the equation.
    func text(formula: Expression?) -> String? {
        var text = statement
        switch kind {
        case .number:
            for value in values {
                let shown = Self.format(value.value) + (value.unit.map { $0.isEmpty ? "" : " " + $0 } ?? "")
                text = text.replacingOccurrences(of: "{\(value.name)}", with: shown)
            }
            let needed = (formula?.variables ?? []).subtracting(Self.constants)
            guard needed.allSatisfy({ name in statement.contains("{\(name)}") }) else { return nil }
        case .function:
            guard let left, let right, statement.contains("{equation}") else { return nil }
            text = text.replacingOccurrences(of: "{equation}", with: Self.pretty(left) + " = " + Self.pretty(right))
        }
        // The model's ASCII names, as the exam writes them.
        for (ascii, symbol) in [("eps0", "ε₀"), ("mu0", "μ₀"), ("sigma", "σ"), ("lambda", "λ"), ("rho", "ρ"), ("omega", "ω"), ("theta", "θ")] {
            text = text.replacingOccurrences(of: "\\b\(ascii)\\b", with: symbol, options: .regularExpression)
        }
        // A placeholder left over has no value: don't show it half filled.
        return text.contains("{") ? nil : text
    }

    /// ASCII maths as a student writes it: y2 → y″, exp(t) → eᵗ-style e^(t), 4*y → 4y.
    static func pretty(_ ascii: String) -> String {
        var text = ascii
        for (name, primes) in [("y4", "y⁗"), ("y3", "y‴"), ("y2", "y″"), ("y1", "y′")] {
            text = text.replacingOccurrences(of: "\\b\(name)\\b", with: primes, options: .regularExpression)
        }
        text = text.replacingOccurrences(of: "exp(", with: "e^(")
        text = text.replacingOccurrences(of: "(\\d)\\s*\\*\\s*(?=[A-Za-z(])", with: "$1", options: .regularExpression)
        return text.replacingOccurrences(of: "*", with: "·").replacingOccurrences(of: "-", with: "−")
    }

    /// The answer, from the original formula with these values; nil when the
    /// values don't cover the formula or the maths is undefined there.
    func answer(using formula: Expression) -> Double? {
        let given = Dictionary(values.map { ($0.name, $0.value) }, uniquingKeysWith: { first, _ in first })
        guard formula.variables.isSubset(of: Set(given.keys)) else { return nil }
        let result = formula.evaluate(given)
        return result.isFinite ? result : nil
    }

    /// Whether `candidate` solves the variant's differential equation.
    func solves(_ candidate: Expression) -> Bool? {
        guard kind == .function, let variable, let left, let right else { return nil }
        return DifferentialEquation(variable: variable, left: left, right: right, nonZero: nonZero).solves(candidate)
    }

    /// A typed number agrees within 2% (rounding, g = 9.8 or 9.81).
    static func agrees(_ typed: Double, with expected: Double) -> Bool {
        if expected == 0 { return abs(typed) < 1e-9 }
        return abs(typed - expected) <= 0.02 * abs(expected)
    }

    static func format(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude != 0, magnitude < 1e-3 || magnitude >= 1e5 {
            // 3.5 × 10⁻⁶: up to 3 significant digits, the exponent raised.
            let exponent = Int(floor(log10(magnitude)))
            let mantissa = String(format: "%.3g", value / pow(10, Double(exponent)))
            let raised = String(String(exponent).map { "⁻⁰¹²³⁴⁵⁶⁷⁸⁹".map { $0 }[$0 == "-" ? 0 : Int(String($0))! + 1] })
            return mantissa + " × 10" + raised
        }
        return String(format: "%.4g", value)
    }
}

enum VariantPrompt {
    static func system(language: String) -> String {
        """
        You write practice variants of exam questions, in \(language), keeping the \
        exam's notation. Given a question part and the formula of its answer, write \
        the same question with new, realistic numbers: same maths or physics, same \
        method, different values. Rules:
        - "kind": "number" when the part asks for one number (a field, a time, an \
        integral's value); "function" when it asks for a function that solves a \
        differential equation (a general or particular solution).
        - For "number": "values" has one entry for every name in the formula, each \
        "value" in SI units (metres, not centimetres) with its SI "unit" ("m", \
        "C/m²", "" for none), including constants such as eps0 or g with their \
        usual values, names exactly as in the formula. In the statement, write \
        each value only as its placeholder, {name} ("a disc of radius {R}"): the \
        app fills in the number and unit. Every name gets a number, positions \
        and distances too (z, r, x): the student must be able to compute one \
        number, never a formula. "unit": the SI unit of the answer \
        ("V/m", "J"), or "". "variable", "left", "right", "nonZero" and \
        "example" are null.
        - For "function": change the equation's coefficients or right-hand side so \
        the method stays the same. "variable": its variable ("t"). "left" and \
        "right": the new equation's two sides in ASCII, writing y, y1 for y', y2 \
        for y'', y3 for y''' and y4 for y'''' ("y3 + 4*y2 + 13*y1", "t*exp(t) + 2"). \
        In the statement, write the equation only as the placeholder {equation}: \
        the app writes it from "left" and "right". "nonZero": true when the \
        question excludes y = 0. "example": one correct solution in ASCII \
        ("exp(-2*t)*cos(3*t)"). "values": [], "unit": "".
        - "statement": the full question, self-contained (include what the group's \
        statement set up), in plain text with Unicode maths (σ, ε₀, ², √), never \
        LaTeX. Ask in the exam's own words and notation (ε₀, never eps0), without \
        notes about units.
        - "hint": one hint that does not give the answer away.
        - Never give the answer, its formula or any step of the method in the \
        statement: the student must work it out.
        Reply with JSON only.
        """
    }

    static func user(groupText: String, label: String, asks: String, formula: String, avoiding: [String]) -> String {
        var text = """
        The exam's text:
        \(groupText)

        The part to vary: \(label), which asks: \(asks)
        Formula of its answer (ASCII): \(formula)
        """
        if !avoiding.isEmpty {
            text += "\n\nUse different numbers from these earlier variants:\n" + avoiding.map { "- " + $0 }.joined(separator: "\n")
        }
        return text
    }

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["kind", "statement", "values", "unit", "hint", "variable", "left", "right", "nonZero", "example"],
        "properties": [
            "kind": ["type": "string", "enum": ["number", "function"]],
            "statement": ["type": "string"],
            "values": [
                "type": "array",
                "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["name", "value", "unit"],
                    "properties": ["name": ["type": "string"], "value": ["type": "number"], "unit": ["type": "string"]],
                ],
            ],
            "unit": ["type": "string"],
            "hint": ["type": "string"],
            "variable": ["type": ["string", "null"]],
            "left": ["type": ["string", "null"]],
            "right": ["type": ["string", "null"]],
            "nonZero": ["type": ["boolean", "null"]],
            "example": ["type": ["string", "null"]],
        ],
    ]
}

/// A differential equation in y, y1 = y′, y2 = y″, y3, y4 and its variable.
/// An answer is right when it satisfies it, tested numerically at several
/// points, so "a particular solution" accepts every correct one, and a
/// general solution's constants (C1, C2) can take any value.
struct DifferentialEquation: Codable {
    var variable: String
    var left: String
    var right: String
    /// The question excludes y = 0.
    var nonZero: Bool?

    /// It has y or one of its derivatives (y1 … y4) in it. A model sometimes fills "equation" for
    /// an ordinary equation ("2*x^2 - 8" = "0"); that one is answered with values, not a function.
    var isDifferential: Bool {
        guard let residual = try? Expression("(\(left)) - (\(right))") else { return false }
        return !residual.variables.isDisjoint(with: ["y", "y1", "y2", "y3", "y4"])
    }

    /// Nil when the equation or the candidate can't be evaluated.
    func solves(_ candidate: Expression) -> Bool? {
        guard let residual = try? Expression("(\(left)) - (\(right))") else { return nil }
        let others = candidate.variables.subtracting([variable])
        var compared = 0
        var isZero = true
        for _ in 0..<12 {
            var values = Dictionary(uniqueKeysWithValues: others.map { ($0, Double.random(in: 0.5...2)) })
            let t = Double.random(in: 0.2...2)
            let h = 2e-3
            func y(_ x: Double) -> Double {
                values[variable] = x
                return candidate.evaluate(values)
            }
            let (m2, m1, c, p1, p2) = (y(t - 2 * h), y(t - h), y(t), y(t + h), y(t + 2 * h))
            // Central differences: y, y′, y″, y‴, y⁗.
            let derivatives = [
                c,
                (p1 - m1) / (2 * h),
                (p1 - 2 * c + m1) / (h * h),
                (p2 - 2 * p1 + 2 * m1 - m2) / (2 * h * h * h),
                (p2 - 4 * p1 + 6 * c - 4 * m1 + m2) / (h * h * h * h),
            ]
            guard derivatives.allSatisfy(\.isFinite) else { continue }
            values[variable] = t
            for (order, value) in derivatives.enumerated() { values[order == 0 ? "y" : "y\(order)"] = value }
            let result = residual.evaluate(values)
            guard result.isFinite else { continue }
            compared += 1
            if abs(c) > 1e-9 { isZero = false }
            let scale = max(1, derivatives.map(abs).max() ?? 1)
            if abs(result) > 1e-3 * scale { return false }
        }
        guard compared > 0 else { return nil }
        return nonZero == true ? !isZero : true
    }
}
