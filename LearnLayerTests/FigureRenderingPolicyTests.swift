import Foundation
import Testing
@testable import LearnLayer

@Suite struct FigureRenderingPolicyTests {
    private let functionPremade = PremadeFigure(
        type: "functionGraph",
        params: ["f": .string("x^2"), "xMin": .number(-2), "xMax": .number(2)]
    )

    @Test func premadeIsChosenWhenAvailable() {
        let reply = Illustration(
            title: "Graph", width: 10, height: 6, parameters: [], elements: [.init(kind: .point, x: "9", y: "9")],
            premade: functionPremade
        )
        let result = FigureRenderingPolicy.prepare(
            reply, language: "English", userRequestedFigure: false, modelNeedsFigure: false
        )
        #expect(result.outcome == .premade)
        #expect(CompiledIllustration(result.illustration).isDrawable)
        #expect(result.illustration.elements.contains { $0.kind == .curve || $0.kind == .line })
    }

    @Test func freeFormOnlyWhenRequestedOrNeeded() {
        let circuit = Illustration(
            title: "Circuit", width: 10, height: 6, parameters: [], elements: [
                .init(kind: .component, x: "1", y: "3", x2: "3", y2: "3", component: "resistor"),
            ]
        )
        let withheld = FigureRenderingPolicy.prepare(
            circuit, language: "English", userRequestedFigure: false, modelNeedsFigure: false
        )
        #expect(withheld.outcome == .withheld)
        #expect(withheld.illustration.elements.isEmpty)

        let allowed = FigureRenderingPolicy.prepare(
            circuit, language: "English", userRequestedFigure: true, modelNeedsFigure: false
        )
        #expect(allowed.outcome == .freeForm)
        #expect(!allowed.illustration.elements.isEmpty)

        var needs = circuit
        needs.needsFigure = true
        let fromModel = FigureRenderingPolicy.prepare(
            needs, language: "English", userRequestedFigure: false, modelNeedsFigure: false
        )
        #expect(fromModel.outcome == .freeForm)
    }

    @Test func disallowedFreeFormIsWithheldEvenWhenRequested() {
        let stray = Illustration(
            title: "Bad", width: 10, height: 6, parameters: [], elements: [.init(kind: .point, x: "1", y: "1")]
        )
        let result = FigureRenderingPolicy.prepare(
            stray, language: "English", userRequestedFigure: true, modelNeedsFigure: true
        )
        #expect(result.outcome == .withheld)
        #expect(result.illustration.rejected == true)
    }

    @Test func explanationStudyMenuBuildsLocalPremade() {
        let parsed = ParsedStandaloneMath.parse("f(x) = x^2 - 1")!
        let premade = ExplanationFigure.localPremade(action: .graph, parsed: parsed, script: nil)
        #expect(premade?.type == "functionGraph")
        let compiled = ExplanationFigure.compiled(
            script: nil, studyAction: .graph, equationText: parsed.raw, language: "English", userRequestedFigure: true
        )
        #expect(compiled?.isDrawable == true)
    }
}
