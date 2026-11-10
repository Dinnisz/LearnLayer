//
//  SolutionSet.swift
//  LearnLayer
//

import Foundation

/// An answer made of several values ("x = −2 ∨ x = 2", "-2,2", "{-2, 2}"), read and
/// compared as a set, so "Let me try" can say a solution is missing or one is wrong.
nonisolated struct SolutionSet: Equatable, Sendable {
    /// One value, with the text the student wrote for it ("4", "-sqrt(2)").
    struct Value: Equatable, Sendable {
        var number: Double
        var written: String
    }

    var values: [Value]
    /// The name before "=" when the student wrote one ("x"), for the reply.
    var name: String?

    var numbers: [Double] { values.map(\.number) }

    enum Comparison: Equatable, Sendable {
        case matches
        /// Every value given is right, but `count` are missing.
        case missing(count: Int)
        /// `written` is not a solution ("x = 4").
        case wrong(written: String)
    }

    // MARK: Reading

    /// Words and symbols that separate solutions.
    private static let separators = [
        "∨", "\\vee", "\\lor", "\\text{ ou }", "\\text{ or }", "\\text{ e }", "\\text{ and }", "\\quad",
        " ou ", " or ", " e ", " and ", ";", "|", "\\\\",
    ]

    /// Reads a list of solutions. `expectsMany`: a bare comma between digits ("-2,2")
    /// separates values; otherwise it is a decimal comma ("2,5"). A comma followed by a
    /// space always separates.
    static func parse(_ raw: String, expectsMany: Bool = true) -> SolutionSet? {
        var text = normalized(raw)
        guard !text.isEmpty else { return nil }
        // Separators other than the comma make a comma between digits a decimal comma.
        var hasOtherSeparator = false
        for separator in separators where text.contains(separator) {
            hasOtherSeparator = true
            text = text.replacingOccurrences(of: separator, with: "\u{1F}")
        }
        // ", " always separates; a comma between digits is a decimal comma unless it is the list.
        text = text.replacingOccurrences(of: ", ", with: "\u{1F}")
        let commaIsDecimal = hasOtherSeparator || !expectsMany
        if commaIsDecimal {
            text = text.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: ",", with: "\u{1F}")
        var values: [Value] = []
        var name: String?
        for piece in text.split(separator: "\u{1F}") {
            var item = piece.trimmingCharacters(in: .whitespaces)
            // "x = 2": keep the name, read the value after the last "=".
            if let equals = item.lastIndex(of: "=") {
                let left = item[..<equals].trimmingCharacters(in: .whitespaces)
                if left.range(of: #"^[A-Za-zα-ωθ][A-Za-z0-9_₀-₉]*$"#, options: .regularExpression) != nil {
                    name = name ?? left
                } else if !left.isEmpty {
                    return nil
                }
                item = String(item[item.index(after: equals)...]).trimmingCharacters(in: .whitespaces)
            }
            guard !item.isEmpty else { continue }
            // "±2" gives both signs.
            if item.hasPrefix("±") || item.hasPrefix("+-") {
                let body = String(item.drop(while: { $0 == "±" || $0 == "+" || $0 == "-" }))
                guard let value = number(body) else { return nil }
                values.append(Value(number: value, written: body))
                values.append(Value(number: -value, written: "-" + body))
                continue
            }
            guard let value = number(item) else { return nil }
            values.append(Value(number: value, written: item))
        }
        guard !values.isEmpty else { return nil }
        return SolutionSet(values: values, name: name)
    }

    /// The expected set from a solution's answer: its expression, its LaTeX or its text.
    static func expected(expression: String?, latex: String?, text: String?) -> SolutionSet? {
        if let expression, let set = parse(expression) { return set }
        if let latex, let set = parse(latex) { return set }
        if let text, let set = fromSentence(text) { return set }
        return nil
    }

    /// "Os zeros de g são x = −2 e x = 2." → {−2, 2}: every "name = value" in a sentence.
    static func fromSentence(_ raw: String) -> SolutionSet? {
        let text = normalized(raw)
        let pattern = #"\b([A-Za-z])\s*=\s*(±?\s*-?\s*[0-9][0-9.,/]*(?:\s*\*?\s*(?:pi|π|sqrt\([^)]*\)))?|±?\s*-?\s*(?:pi|π|sqrt\([^)]*\))(?:\s*/\s*[0-9]+)?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        var pieces: [String] = []
        var name: String?
        for match in regex.matches(in: text, range: range) {
            guard let nameRange = Range(match.range(at: 1), in: text), let valueRange = Range(match.range(at: 2), in: text) else { continue }
            name = name ?? String(text[nameRange])
            var value = String(text[valueRange]).trimmingCharacters(in: CharacterSet(charactersIn: " .,"))
            value = value.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
            pieces.append(value)
        }
        guard !pieces.isEmpty else { return nil }
        var set = parse(pieces.joined(separator: "; "))
        set?.name = name
        return set
    }

    /// Unicode minus, LaTeX fractions and roots, braces and set notation made plain.
    static func normalized(_ raw: String) -> String {
        var text = raw
        let replacements: [(String, String)] = [
            ("−", "-"), ("–", "-"), ("\\pm", "±"), ("\\left", ""), ("\\right", ""), ("\\{", ""), ("\\}", ""),
            ("{", ""), ("}", ""), ("\\pi", "pi"), ("\\,", ""), ("\\ ", " "), ("$", ""), ("\\cdot", "*"), ("×", "*"),
            ("√", "sqrt"), ("S =", ""), ("S=", ""),
        ]
        // \frac{a}{b} and \sqrt{a} before the braces go.
        text = text.replacingOccurrences(of: #"\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}"#, with: "($1)/($2)", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\sqrt\{([^{}]*)\}"#, with: "sqrt($1)", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\\(?:text|mathrm)\{([^{}]*)\}"#, with: "$1", options: .regularExpression)
        for (from, to) in replacements { text = text.replacingOccurrences(of: from, with: to) }
        text = text.replacingOccurrences(of: #"sqrt\s*([0-9]+)"#, with: "sqrt($1)", options: .regularExpression)
        // "x ∈ " or "x in" before a set.
        text = text.replacingOccurrences(of: #"^[A-Za-z]\s*(∈|\\in)\s*"#, with: "", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
    }

    private static func number(_ text: String) -> Double? {
        guard let expression = try? Expression(text), expression.variables.isEmpty else { return nil }
        let value = expression.evaluate([:])
        return value.isFinite ? value : nil
    }

    // MARK: Comparing

    /// Compares `given` with `self` (the expected set), ignoring order and repeats.
    func compare(_ given: SolutionSet) -> Comparison {
        func contains(_ list: [Double], _ value: Double) -> Bool {
            list.contains { abs($0 - value) <= 1e-6 * max(1, abs(value)) }
        }
        let expected = numbers
        if let wrong = given.values.first(where: { !contains(expected, $0.number) }) {
            return .wrong(written: wrong.written)
        }
        let missing = expected.reduce(into: [Double]()) { unique, value in
            if !contains(unique, value) { unique.append(value) }
        }.filter { !contains(given.numbers, $0) }.count
        return missing == 0 ? .matches : .missing(count: missing)
    }
}
