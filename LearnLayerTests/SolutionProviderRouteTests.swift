import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct SolutionProviderRouteTests {
    @Test func decisionTable() {
        #expect(SolutionProvider.route(dependsOnFigure: true, sendsMaterial: false, isMultipleChoiceWithPages: false) == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: true, isMultipleChoiceWithPages: false) == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: true) == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false) == .fast)
        #expect(SolutionProvider.route(dependsOnFigure: true, sendsMaterial: true, isMultipleChoiceWithPages: true) == .strong)
    }
}
