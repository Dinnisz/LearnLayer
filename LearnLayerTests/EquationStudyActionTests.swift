import Foundation
import Testing
@testable import LearnLayer

@Suite
struct EquationStudyActionTests {
    @Test func parsesFunctionDefinition() {
        let parsed = ParsedStandaloneMath.parse("f(x) = x^2 - 4*x + 1")
        #expect(parsed?.functionName == "f")
        #expect(parsed?.variable == "x")
        #expect(parsed?.expression.contains("x^2") == true)
        #expect(parsed?.isEquation == false)
    }

    @Test func parseFailsOnProse() {
        #expect(ParsedStandaloneMath.parse("Determine o valor de x.") == nil)
    }

    @Test func menuIncludesResolverForEquations() {
        let equation = ParsedStandaloneMath(
            functionName: "2*x+1", variable: "x", expression: "2*x+1=0", isEquation: true, raw: "2*x+1=0"
        )
        let options = EquationStudyAction.menuOptions(parsed: equation)
        #expect(options.contains(.solveEquation))
    }

    @Test func menuOmitsResolverForPureFunctions() {
        let function = ParsedStandaloneMath.parse("g(t) = 3*t + 2")!
        let options = EquationStudyAction.menuOptions(parsed: function)
        #expect(!options.contains(.solveEquation))
    }

    @Test func mapsStudyActionsToTemplatesAndPremades() {
        #expect(EquationStudyAction.monotonicity.explanationTemplate == .derivativeMonotonicity)
        #expect(EquationStudyAction.integral.explanationTemplate == .integral)
        #expect(EquationStudyAction.solveEquation.explanationTemplate == .solveEquation)
        #expect(EquationStudyAction.graph.premadeFigure == .functionGraph)
        #expect(EquationStudyAction.integral.premadeFigure == .integralArea)
        #expect(EquationStudyAction.solveEquation.premadeFigure == .equationSteps)
    }

    @Test func promptMentionsPremadeAndTemplate() {
        let parsed = ParsedStandaloneMath.parse("f(x) = x^2")!
        let text = EquationStudyAction.zeros.promptAddendum(parsed: parsed)
        #expect(text.contains("functionGraph"))
        #expect(text.contains("f(x) = x^2") || text.contains("x^2"))
    }
}
