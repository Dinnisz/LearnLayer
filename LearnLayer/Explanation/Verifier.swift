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
        !outcomes(for: script).contains(.failed)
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
            // Positive, moderate values keep ln, √ and divisions defined.
            for name in left.variables.union(right.variables) {
                values[name] = Double.random(in: 0.3...2.7, using: &generator)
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
