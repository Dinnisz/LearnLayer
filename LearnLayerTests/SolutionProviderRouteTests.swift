import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct SolutionProviderRouteTests {
    #if DEBUG
    private final class CallCount: @unchecked Sendable { var value = 0 }
    #endif
    private func reading(_ reason: String = "commentary") -> RouteDecision.Classification {
        RouteDecision.Classification(kind: "reading", needsStrong: false, reason: reason)
    }

    @Test func fastOnlyWhenTheClassifierSaysReading() {
        let essay = "Explica o impacto da revolução de 1820, a partir do documento n.º 2."
        let fast = RouteDecision.decide(classification: reading("commentary on a text"), subject: "História A")
        #expect(fast.needsStrongModel == false)
        #expect(fast.kind == "reading")
        #expect(fast.reason == "commentary on a text")

        #expect(RouteDecision.decide(classification: reading(), subject: "Filosofia").needsStrongModel == false)
        #expect(RouteDecision.decide(classification: nil, subject: "História A").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: nil, subject: "História A").reason == "classifier failed")

        let calculation = RouteDecision.Classification(kind: "calculation", needsStrong: true, reason: "a numeric result")
        #expect(RouteDecision.decide(classification: calculation, subject: "História A").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: calculation, subject: "História A").kind == "calculation")

        let figure = RouteDecision.Classification(kind: "figure_data", needsStrong: true, reason: "read the graph")
        #expect(RouteDecision.decide(classification: figure).kind == "figure_data")
        let mixed = RouteDecision.Classification(kind: "mixed", needsStrong: false, reason: "both")
        #expect(RouteDecision.decide(classification: mixed).needsStrongModel == true)
        let flagged = RouteDecision.Classification(kind: "reading", needsStrong: true, reason: "unsure")
        #expect(RouteDecision.decide(classification: flagged, subject: "Filosofia").needsStrongModel == true)

        #expect(RouteDecision.hardOverride(groupText: essay) == nil)
        #expect(RouteDecision.decide(classification: reading(), subject: nil).needsStrongModel == false)
        _ = essay
    }

    @Test func anEquationOrAUnitSkipsTheClassifierAndIsStrong() {
        #expect(RouteDecision.hardOverride(groupText: "Resolve 2x + 5 = 11.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "计算 \\int_0^1 x^2 \\, dx")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Simplifica x² + 1.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Explain how plants use CO₂.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "On donne P(A) = 0,3.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Determine a distância, 5 km.")?.reason == "unit")
        #expect(RouteDecision.hardOverride(groupText: "Calcule a energia libertada, em kJ.")?.reason == "unit")
        #expect(RouteDecision.hardOverride(groupText: "A temperatura é 20 °C.")?.reason == "unit")
        let history = "Decreto-Lei n.º 55/2018. Prova 623/1.ª Fase. Linhas 23 a 27. O valor da moeda em 1820."
        #expect(RouteDecision.hardOverride(groupText: history) == nil)
    }

    @Test func aSubjectCanForceStrongAndNeverFast() {
        let commentary = reading()
        #expect(RouteDecision.decide(classification: commentary, subject: "Mathematics").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: commentary, subject: "Matemática A").reason == "quantitative subject")
        #expect(RouteDecision.decide(classification: commentary, subject: "数学").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: commentary, subject: "Física").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: commentary, subject: "História A").needsStrongModel == false)
        #expect(RouteDecision.decide(classification: commentary, subject: "Filosofia").needsStrongModel == false)
        #expect(RouteDecision.decide(classification: nil, subject: "History A").needsStrongModel == true)
    }

    @Test func theClassifierJsonIsStrict() {
        let parsed = QuestionClassifier.parse(#"{"kind":"reading","needs_strong":false,"reason":"commentary"}"#)
        #expect(parsed == RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary"))
        #expect(QuestionClassifier.parse("not json") == nil)
        #expect(QuestionClassifier.parse(#"{"kind":"essay","needs_strong":false,"reason":"x"}"#) == nil)
        #expect(QuestionClassifier.parse(#"{"kind":"reading","reason":"x"}"#) == nil)
        #expect(QuestionClassifier.parse("```json\n{\"kind\":\"figure_data\",\"needs_strong\":true,\"reason\":\"graph\"}\n```")?.kind == "figure_data")
    }

    #if DEBUG
    @Test func aMockedClassifierChoosesTheRoute() async {
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        let history = "Explica o impacto da revolução de 1820, linhas 3-5, decreto 55/2018."
        let reading = try? await SolutionProvider.classifiedRoute(groupText: history, images: [], subject: "História A")
        #expect(reading?.needsStrongModel == false)
        #expect(reading?.kind == "reading")
        #expect(reading?.reason == "commentary on a text")

        let philosophy = try? await SolutionProvider.classifiedRoute(groupText: "Comenta a tese do autor.", images: [], subject: "Filosofia")
        #expect(philosophy?.kind == "reading")

        let calls = CallCount()
        QuestionClassifier.mock = { _ in
            calls.value += 1
            return RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary")
        }
        let equation = try? await SolutionProvider.classifiedRoute(groupText: "Resolve 2x + 5 = 11.", images: [], subject: "História A")
        #expect(equation?.reason == "equation")
        #expect(calls.value == 0)
        let science = try? await SolutionProvider.classifiedRoute(groupText: "Quem escreveu isto?", images: [], subject: "Mathematics A")
        #expect(science?.reason == "quantitative subject")
        #expect(calls.value == 0)

        QuestionClassifier.mock = { _ in nil }
        let failed = try? await SolutionProvider.classifiedRoute(groupText: "Comente o texto.", images: [], subject: "Filosofia")
        #expect(failed?.needsStrongModel == true)
        #expect(failed?.reason == "classifier failed")
    }
    #endif

    @Test func aFastAnswerThatOnlyPointsAtLinesEscalates() {
        let weak = "devem comparar-se duas sensações identificadas nas linhas 23 a 27"
        #expect(ReadingAnswerCheck.needsEscalation(answer: weak, hasOptions: false))
        let named = "Devem comparar-se o alívio de chegar a casa e a angústia do silêncio, nas linhas 23 a 27."
        #expect(!ReadingAnswerCheck.needsEscalation(answer: named, hasOptions: false))
        let quoted = "«um frio na alma» e «o calor da casa» (linhas 23 a 27)"
        #expect(!ReadingAnswerCheck.needsEscalation(answer: quoted, hasOptions: false))
        #expect(ReadingAnswerCheck.needsEscalation(answer: "Não.", hasOptions: false))
        #expect(!ReadingAnswerCheck.needsEscalation(answer: "C", hasOptions: true))
        #expect(!ReadingAnswerCheck.needsEscalation(answer: "The writer presents loneliness as a chosen exile.", hasOptions: false))
    }

    @Test func aReplyWithoutConfidenceStillDecodes() throws {
        let missing = #"{"subject":"History","parts":[{"label":"1","asks":"Who?"}]}"#
        let omitted = try JSONDecoder().decode(ProblemSolution.self, from: Data(missing.utf8))
        #expect(omitted.confidence == nil)
        #expect(omitted.parts.count == 1)

        let given = #"{"subject":"Math","confidence":0.4,"parts":[{"label":"1"}]}"#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(given.utf8))
        #expect(solution.confidence == 0.4)
    }
}
