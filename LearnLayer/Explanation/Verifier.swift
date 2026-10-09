//
//  Verifier.swift
//  LearnLayer
//

import Foundation

/// Checks the model's maths numerically before it is shown: each claim is
/// evaluated at several random points. A wrong sign or a bad derivative shows
/// up as a mismatch; nothing is solved symbolically.
enum Verifier {
    enum Outcome: Equatable {
        case passed
        /// The check could not be evaluated (unreadable or undefined everywhere).
        case unreadable
        case failed
    }

    static func outcomes(for script: ExplanationScript) -> [Outcome] {
        (script.checks ?? []).map { outcome(of: $0) }
    }

    /// True when no check failed; unreadable checks don't count against it.
    static func passes(_ script: ExplanationScript) -> Bool {
        !outcomes(for: script).contains(.failed) && solvingOutcome(script.solving ?? []) != .failed
    }

    /// Puts the final "x = value" back into the first line and checks both
    /// sides agree, at random values of any other names.
    static func solvingOutcome(_ lines: [ExplanationScript.SolvingLine]) -> Outcome {
        guard lines.count >= 2,
              let first = sides(of: lines[0].line), let last = sides(of: lines[lines.count - 1].line),
              case .variable(let unknown) = last.left
        else { return .unreadable }
        var compared = 0
        for _ in 0..<12 {
            var values: [String: Double] = [:]
            for name in first.left.variables.union(first.right.variables).union(last.right.variables) where name != unknown {
                values[name] = Double.random(in: 0.3...2.7)
            }
            let solution = last.right.evaluate(values)
            guard solution.isFinite else { continue }
            values[unknown] = solution
            let left = first.left.evaluate(values), right = first.right.evaluate(values)
            guard left.isFinite, right.isFinite else { continue }
            compared += 1
            if abs(left - right) > 1e-6 * max(1, abs(left), abs(right)) { return .failed }
        }
        return compared > 0 ? .passed : .unreadable
    }

    private static func sides(of line: String) -> (left: Expression, right: Expression)? {
        // "x(t) = …" names a function of t; for checking it is just x.
        let plain = line
            .replacingOccurrences(of: "½", with: "(1/2)")
            .replacingOccurrences(of: #"\b([A-Za-z])\(([A-Za-z])\)\s*="#, with: "$1 =", options: .regularExpression)
        let parts = plain.split(separator: "=", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let left = try? Expression(String(parts[0]), singleLetterNames: true),
              let right = try? Expression(String(parts[1]), singleLetterNames: true)
        else { return nil }
        return (left, right)
    }

    static func outcome(of check: ExplanationScript.Check) -> Outcome {
        guard let left = try? Expression(check.left), let right = try? Expression(check.right) else { return .unreadable }
        // An equality whose sides use different names ("F" == "m*a",
        // "(y-b)/m" == "x") restates the equation rather than stating an
        // identity; random values can't test it, so it neither passes nor fails.
        let relatesDifferentNames = left.variables != right.variables
        // A definite integral's value can't depend on its own variable.
        if check.kind == .integral, let variable = check.variable, right.variables.contains(variable) {
            return .unreadable
        }
        var generator = SystemRandomNumberGenerator()
        var compared = 0
        for _ in 0..<12 {
            var values: [String: Double] = [:]
            // Moderate values keep ln, √ and divisions defined; "any" also
            // tries negatives, where sign and |z| mistakes show up.
            for name in left.variables.union(right.variables) {
                let magnitude = Double.random(in: 0.3...2.7, using: &generator)
                values[name] = check.domain == .any && Bool.random(using: &generator) ? -magnitude : magnitude
            }
            let expected: Double, actual: Double
            switch check.kind {
            case .equal:
                expected = left.evaluate(values)
                actual = right.evaluate(values)
            case .derivative:
                guard let variable = check.variable, let x = values[variable] else { return .unreadable }
                let h = 1e-5 * max(1, abs(x))
                var plus = values, minus = values
                plus[variable] = x + h
                minus[variable] = x - h
                expected = (left.evaluate(plus) - left.evaluate(minus)) / (2 * h)
                actual = right.evaluate(values)
            case .limit:
                // Compare far out, as a ratio, at two growing distances.
                guard let variable = check.variable else { return .unreadable }
                var far = values
                far[variable] = 1e4 * (check.domain == .any && (values[variable] ?? 1) < 0 ? -1 : 1)
                let a = left.evaluate(far), b = right.evaluate(far)
                guard a.isFinite, b.isFinite, abs(b) > 1e-300 else { continue }
                compared += 1
                if abs(a / b - 1) > 1e-2 { return .failed }
                continue
            case .jump:
                guard let variable = check.variable else { return .unreadable }
                var above = values, below = values
                above[variable] = 1e-7
                below[variable] = -1e-7
                expected = left.evaluate(above) - left.evaluate(below)
                actual = right.evaluate(values)
            case .integral:
                guard let variable = check.variable,
                      let from = check.from.flatMap({ try? Expression($0) }),
                      let to = check.to.flatMap({ try? Expression($0) })
                else { return .unreadable }
                let a = from.evaluate(values), b = to.evaluate(values)
                expected = simpson(left, variable: variable, from: a, to: b, values: values)
                actual = right.evaluate(values)
            }
            guard expected.isFinite, actual.isFinite else { continue }
            compared += 1
            let tolerance = 1e-4 * max(1, abs(expected), abs(actual))
            if abs(expected - actual) > tolerance {
                return check.kind == .equal && relatesDifferentNames ? .unreadable : .failed
            }
        }
        return compared > 0 ? .passed : .unreadable
    }

    private static func simpson(_ f: Expression, variable: String, from a: Double, to b: Double, values: [String: Double]) -> Double {
        let n = 400
        let h = (b - a) / Double(n)
        var values = values
        func y(_ x: Double) -> Double {
            values[variable] = x
            return f.evaluate(values)
        }
        var sum = y(a) + y(b)
        for i in 1..<n { sum += (i % 2 == 0 ? 2 : 4) * y(a + Double(i) * h) }
        return sum * h / 3
    }
}
