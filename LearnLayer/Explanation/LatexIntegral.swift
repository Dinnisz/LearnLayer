//
//  LatexIntegral.swift
//  LearnLayer
//

import Foundation

/// A definite integral a solution step writes in LaTeX ("V = \pi\int_0^4 (\sqrt{x})^2\,dx"), read by
/// the app into its coefficient, limits and integrand, and worked out numerically. Only what the
/// safe formula reader accepts is evaluated; anything else gives nil (the step is not animated).
struct LatexIntegral: Equatable {
    var coefficient: Double
    var low: Double
    var high: Double
    var variable: String
    var integrand: SafeFormula

    /// The first integral of the step, read; nil when there is none or a part can't be read.
    init?(_ latex: String) {
        let text = Self.cleaned(latex)
        guard let start = text.range(of: "\\int") else { return nil }
        // The coefficient: the factor written just before \int in its term (π, 2π, \frac{1}{3}π…).
        var before = String(text[..<start.lowerBound])
        if let equals = before.lastIndex(where: { "=+-".contains($0) }) { before = String(before[before.index(after: equals)...]) }
        before = before.trimmingCharacters(in: .whitespaces)
        var rest = String(text[start.upperBound...])
        guard let (low, afterLow) = Self.bound(after: "_", in: rest), let (high, afterHigh) = Self.bound(after: "^", in: afterLow) else { return nil }
        rest = afterHigh
        // The integrand runs to the differential.
        guard let differential = rest.range(of: #"\s*d\s*([xyt])\b"#, options: .regularExpression) else { return nil }
        let variable = String(rest[differential].filter { "xyt".contains($0) }.suffix(1))
        let body = String(rest[..<differential.lowerBound])
        guard let lowValue = SafeFormula(Self.expression(low), variables: [])?.value([:]),
              let highValue = SafeFormula(Self.expression(high), variables: [])?.value([:]),
              lowValue.isFinite, highValue.isFinite, highValue > lowValue,
              let integrand = SafeFormula(Self.expression(body), variables: [variable]) else { return nil }
        let factor = before.isEmpty ? "1" : Self.expression(before)
        guard let coefficient = SafeFormula(factor.isEmpty ? "1" : factor, variables: [])?.value([:]), coefficient.isFinite else { return nil }
        self.coefficient = coefficient
        self.low = lowValue
        self.high = highValue
        self.variable = variable
        self.integrand = integrand
    }

    /// coefficient × ∫ integrand, by Simpson's rule; nil when undefined inside.
    var value: Double? {
        let n = 400
        let h = (high - low) / Double(n)
        var sum = 0.0
        for i in 0...n {
            let v = integrand.value([variable: low + Double(i) * h])
            guard v.isFinite else { return nil }
            sum += v * (i == 0 || i == n ? 1 : i % 2 == 1 ? 4 : 2)
        }
        return coefficient * sum * h / 3
    }

    // MARK: Reading

    private static func cleaned(_ latex: String) -> String {
        var text = latex
        for (from, to) in [("\\left", ""), ("\\right", ""), ("\\,", " "), ("\\!", ""), ("\\;", " "), ("\\displaystyle", ""),
                           ("\\limits", ""), ("\\cdot", "*"), ("\\times", "*"), ("{,}", "."), ("\\mathrm{d}", "d"), ("\\, d", " d")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        return text.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
    }

    /// The limit after "_" or "^": a braced group or a single character.
    private static func bound(after mark: Character, in text: String) -> (String, String)? {
        let trimmed = text.drop { $0 == " " }
        guard trimmed.first == mark else { return nil }
        let rest = trimmed.dropFirst().drop { $0 == " " }
        if rest.first == "{" {
            guard let (group, after) = braced(rest) else { return nil }
            return (group, after)
        }
        guard let first = rest.first else { return nil }
        // "\pi" as a bare limit.
        if first == "\\" {
            let name = rest.dropFirst().prefix { $0.isLetter }
            return ("\\" + name, String(rest.dropFirst(1 + name.count)))
        }
        return (String(first), String(rest.dropFirst()))
    }

    /// The text of a {…} group at the start of `text` and what follows it.
    private static func braced<S: StringProtocol>(_ text: S) -> (String, String)? {
        var depth = 0
        for index in text.indices {
            if text[index] == "{" { depth += 1 }
            if text[index] == "}" {
                depth -= 1
                if depth == 0 {
                    return (String(text[text.index(after: text.startIndex)..<index]), String(text[text.index(after: index)...]))
                }
            }
        }
        return nil
    }

    /// LaTeX maths → the formula reader's ASCII: \frac{a}{b}, \sqrt{x}, \sqrt[3]{x}, ^{…}, \pi, \sin…
    static func expression(_ latex: String) -> String {
        var text = latex
        // \frac and \sqrt, innermost first, until none is left.
        for _ in 0..<12 {
            var changed = false
            if let range = text.range(of: #"\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}"#, options: .regularExpression) {
                let match = String(text[range])
                let parts = match.components(separatedBy: "}{")
                let top = parts[0].components(separatedBy: "{").dropFirst().joined(separator: "{")
                let bottom = String(parts[1].dropLast())
                text.replaceSubrange(range, with: "((\(top))/(\(bottom)))")
                changed = true
            }
            if let range = text.range(of: #"\\sqrt\[([^\]]*)\]\{([^{}]*)\}"#, options: .regularExpression) {
                let match = String(text[range])
                let index = match.dropFirst(6).prefix { $0 != "]" }
                let body = match.drop { $0 != "{" }.dropFirst().dropLast()
                text.replaceSubrange(range, with: "((\(body))^(1/(\(index))))")
                changed = true
            }
            if let range = text.range(of: #"\\sqrt\{([^{}]*)\}"#, options: .regularExpression) {
                let body = text[range].dropFirst(6).dropLast()
                text.replaceSubrange(range, with: "sqrt(\(body))")
                changed = true
            }
            if let range = text.range(of: #"\^\{([^{}]*)\}"#, options: .regularExpression) {
                let body = text[range].dropFirst(2).dropLast()
                text.replaceSubrange(range, with: "^(\(body))")
                changed = true
            }
            if !changed { break }
        }
        for (from, to) in [("\\pi", "pi"), ("\\sin", "sin"), ("\\cos", "cos"), ("\\tan", "tan"), ("\\ln", "ln"), ("\\log", "log"),
                           ("\\exp", "exp"), ("{", "("), ("}", ")"), ("[", "("), ("]", ")"), ("\\", "")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        return text.trimmingCharacters(in: .whitespaces)
    }
}
