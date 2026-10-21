import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct ExpressionVerifierTests {
    @Test func evaluatesTheDiscFieldExpression() throws {
        let expression = try Expression("sigma/(2*eps0)*(1-abs(z)/sqrt(z^2+R^2))")
        let atAxis = expression.evaluate(["sigma": 2, "eps0": 1, "z": 0, "R": 1])
        #expect(abs(atAxis - 1) < 1e-9)
        let offAxis = expression.evaluate(["sigma": 1, "eps0": 1, "z": 3, "R": 4])
        #expect(abs(offAxis - 0.2) < 1e-9)
    }

    @Test func mockSolutionExpressionsParse() throws {
        let url = try #require(Bundle.main.url(forResource: "MockSolution", withExtension: "json"))
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(contentsOf: url))
        #expect(solution.parts.map(\.label) == ["I.1", "I.2", "I.3"])
        for part in solution.parts {
            if let text = part.answer.expression {
                let parsed = try Expression(text)
                #expect(!parsed.variables.isEmpty)
            }
        }
    }

    @Test func verifierAcceptsAnIdentityAndRejectsAWrongOne() {
        let identity = ExplanationScript.Check(
            kind: .equal, left: "2*x", right: "x+x", variable: nil, from: nil, to: nil, domain: .any
        )
        #expect(Verifier.outcome(of: identity) == .passed)

        let wrong = ExplanationScript.Check(
            kind: .equal, left: "2*x", right: "x", variable: nil, from: nil, to: nil, domain: .any
        )
        #expect(Verifier.outcome(of: wrong) == .failed)
    }
}
