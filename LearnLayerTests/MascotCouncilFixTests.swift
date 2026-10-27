import Foundation
import Testing
@testable import LearnLayer

/// The council's fixes: marks on the figure, no invented geometry, plots only for functions
/// the steps use, multiple choice explained against every option, calm numbers, "crusta".
@Suite
struct MascotCouncilFixTests {
    private var system: String { VoiceTutorPrompt.system(language: "Portuguese") }

    @Test func versionIsNineteen() {
        #expect(VoiceTutorPrompt.version == "19")
    }

    @Test func marksGoOnTheFigureItself() {
        #expect(system.contains("Mark the figure itself, not only the formulas and the question text"))
        #expect(system.contains("circle a point (B, C, D), an angle (α), an option (A to D), a compartment"))
    }

    @Test func geometryIsNeverInvented() {
        #expect(system.contains("Never invent geometry."))
        #expect(system.contains("only when the solution steps or the figure description say it"))
    }

    @Test func plotsAreOnlyForFunctionsTheStepUses() {
        #expect(system.contains("Draw a \"plot\" only when the step actually uses that function."))
        #expect(VoiceTutorDirective.stepDetail(number: 1, total: 2, text: "x", hasFigure: false)
            .contains("only when the step uses that function"))
        #expect(VoiceTutorDirective.stepDetail(number: 1, total: 2, text: "x", hasFigure: true)
            .contains("only if the step uses that function"))
    }

    @Test func multipleChoiceExplainsEveryOtherOption() {
        #expect(system.contains("why every other option is wrong"))
        #expect(ProblemPrompt.system(language: "Portuguese").contains("why every other option is wrong"))
        #expect(ProblemPrompt.version == "26")
    }

    @Test func numbersAreKeptLightAndCrustIsSpelledCrusta() {
        #expect(system.contains("numeric example only when it helps"))
        #expect(system.contains("Never read long scientific notation aloud"))
        #expect(!system.contains("one tiny numeric example"))
        for text in [system, ProblemPrompt.system(language: "Portuguese"), ExplanationPrompt.system(language: "Portuguese")] {
            #expect(text.contains("\"crusta\""))
            #expect(text.contains("never \"crosta\""))
        }
        #expect(ExplanationPrompt.system(language: "Portuguese").contains("never invent geometry"))
        #expect(ExplanationPrompt.version == "12")
    }

    // MARK: Plot gating

    @Test func aPlotOfAFunctionTheStepsNeverMentionIsUnused() {
        let steps = "Step 1: a razão entre os lados é a cotangente de α"
        #expect(!VoiceTutorGuard.plotIsUsed(expression: "sin(x)", variable: "x", sources: steps))
        #expect(VoiceTutorGuard.plotIsUsed(expression: "cos(x)/sin(x)", variable: "x", sources: steps + " seno e coseno"))
        #expect(!VoiceTutorGuard.plotIsUsed(expression: "20^x", variable: "x", sources: "a bactéria duplica a cada hora"))
        #expect(VoiceTutorGuard.plotIsUsed(expression: "2^x", variable: "x", sources: "f(x) = 2^x"))
        #expect(!VoiceTutorGuard.plotIsUsed(expression: "20*x", variable: "x", sources: "o solo tem várias camadas"))
        #expect(VoiceTutorGuard.plotIsUsed(expression: "20*x", variable: "x", sources: "v = 20x"))
        #expect(VoiceTutorGuard.plotIsUsed(expression: "sin(x)", variable: "x", sources: ""))
    }

    @Test func droppingAnUnusedPlotKeepsTheOtherMarks() {
        let reply = VoiceTutorReply(spoken: "Olha o ponto B.", drawing: [
            .circle(term: "B", segment: 0),
            .plot(expression: "tan(x)", variable: "x", xMin: -1, xMax: 1, segment: 0, anchor: nil, point: nil),
        ])
        let kept = VoiceTutorGuard.droppingUnusedPlots(reply, sources: "triângulo ABC com o ângulo α em B")
        #expect(kept.drawing == [.circle(term: "B", segment: 0)])
        #expect(VoiceTutorGuard.droppingUnusedPlots(reply, sources: "tangente de x").drawing.count == 2)
    }

    @Test func completedAppliesThePlotGate() {
        let reply = VoiceTutorReply(spoken: "Olha.", drawing: [
            .plot(expression: "ln(x)", variable: "x", xMin: 0.1, xMax: 5, segment: 0, anchor: nil, point: nil),
        ])
        var context = VoiceTutorContext(transcript: "explica", questionText: "Que bandas de polaridade tem a molécula?", pageText: "", subject: nil)
        context.workContext = "Step 1: a molécula é polar"
        #expect(VoiceTutorProvider.completed(reply, for: context).drawing.isEmpty)
    }

    // MARK: Invented geometry

    @Test func aRelationNotInTheStepsIsFlagged() {
        let steps = "Step 1: o ângulo α está em B. Step 2: AB = BC."
        #expect(VoiceTutorGuard.unsupportedRelations(spoken: "D é simétrico de B.", sources: steps) == ["symmetric"])
        #expect(VoiceTutorGuard.unsupportedRelations(spoken: "O ângulo α está em B.", sources: steps).isEmpty)
        #expect(VoiceTutorGuard.unsupportedRelations(spoken: "D é simétrico de B.", sources: steps + " D é o simétrico de B").isEmpty)
        #expect(VoiceTutorGuard.unsupportedRelations(spoken: "As retas são paralelas.", sources: "").isEmpty)
    }
}
