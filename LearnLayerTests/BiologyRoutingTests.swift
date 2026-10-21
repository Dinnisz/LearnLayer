import Foundation
import Testing
@testable import LearnLayer

/// Biology and Geology reading questions go to the fast model; calculations stay strong.
@Suite @MainActor
struct BiologyRoutingTests {

    private func classification(_ kind: String, needsStrong: Bool = false, reason: String = "") -> RouteDecision.Classification {
        RouteDecision.Classification(kind: kind, needsStrong: needsStrong, reason: reason)
    }

    @Test func aReadingQuestionInBiologyAndGeologyGoesToTheFastModel() {
        for subject in ["Biologia e Geologia", "Biology and Geology", "Geologia", "Biologia"] {
            let route = RouteDecision.decide(classification: classification("reading", reason: "commentary on a text"), subject: subject)
            #expect(route.needsStrongModel == false, "\(subject)")
            #expect(route.kind == "reading", "\(subject)")
            #expect(route.reason != "quantitative subject", "\(subject)")
        }
    }

    @Test func otherBiologyAndGeologyQuestionsStayStrong() {
        let subject = "Biologia e Geologia"
        #expect(RouteDecision.decide(classification: classification("calculation", needsStrong: true, reason: "numeric"), subject: subject).needsStrongModel)
        #expect(RouteDecision.decide(classification: classification("figure_data", needsStrong: true), subject: subject).needsStrongModel)
        #expect(RouteDecision.decide(classification: nil, subject: subject).needsStrongModel)
        // Maths and sciences with calculations are still strong whatever the classifier says.
        #expect(RouteDecision.decide(classification: classification("reading"), subject: "Física e Química A").reason == "quantitative subject")
    }
}
