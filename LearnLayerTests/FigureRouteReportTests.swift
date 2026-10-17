import Foundation
import Testing
@testable import LearnLayer

/// The evaluation report names the premade figure used.
@Suite @MainActor
struct FigureRouteReportTests {

    @Test func theReportNamesThePremadeTypeUsed() {
        var scene = Illustration(title: "t", width: 10, height: 6, parameters: [], elements: [])
        #expect(PaperEvaluation.figureRoute(of: scene) == "template none")
        scene.premade = PremadeFigure.sample("truthTable", #"{"connective": "implies"}"#)
        #expect(PaperEvaluation.figureRoute(of: scene) == "premade truthTable")
        scene.premade = nil
        scene.template = IllustrationTemplate(kind: .series)
        #expect(PaperEvaluation.figureRoute(of: scene) == "template series")
    }

    @Test func aPremadeThatTheRendererChoseIsRecordedOnTheScene() {
        let reply = Illustration(
            title: "t", width: 10, height: 6, parameters: [], elements: [],
            premade: PremadeFigure.sample("truthTable", #"{"connective": "implies"}"#)
        )
        let result = FigureRenderingPolicy.prepare(reply, language: "Portuguese (Portugal)", userRequestedFigure: true, modelNeedsFigure: true)
        #expect(result.outcome == .premade)
        #expect(PaperEvaluation.figureRoute(of: result.illustration) == "premade truthTable")
    }
}
