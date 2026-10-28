import Foundation
import Testing
@testable import LearnLayer

/// The council's fixes: marks on the figure, no invented geometry, plots only for functions
/// the steps use, multiple choice explained against every option, calm numbers, "crusta".
@Suite
struct MascotCouncilFixTests {
    private var system: String { VoiceTutorPrompt.system(language: "Portuguese") }

    @Test func versionIsTwenty() {
        #expect(VoiceTutorPrompt.version == "23")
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
        #expect(system.contains("name EACH wrong option separately"))
        #expect(ProblemPrompt.system(language: "Portuguese").contains("why every other option is wrong"))
        #expect(ProblemPrompt.version == "30")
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
        #expect(ExplanationPrompt.version == "13")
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

    // MARK: Live-test v19 follow-ups

    @Test func eachWrongOptionIsNamedAndCircledSeparately() {
        #expect(system.contains("name EACH wrong option separately, never \"A and C\" together"))
        #expect(system.contains("circle that option while"))
    }

    @Test func collinearityAndDiameterNeedSupport() {
        let steps = "Os pontos B, C e D estão na circunferência."
        #expect(VoiceTutorGuard.unsupportedRelations(spoken: "B, O e D estão alinhados e O está entre eles", sources: steps) == ["collinear"])
        #expect(VoiceTutorGuard.unsupportedRelations(spoken: "Os pontos são colineares", sources: steps) == ["collinear"])
        #expect(VoiceTutorGuard.unsupportedRelations(spoken: "BD é um diâmetro", sources: steps) == ["diameter"])
        #expect(VoiceTutorGuard.unsupportedRelations(spoken: "B, O e D estão alinhados", sources: "B, O e D são pontos alinhados") == [])
        #expect(VoiceTutorGuard.unsupportedRelations(spoken: "BD é um diâmetro", sources: "BD é um diâmetro da circunferência") == [])
    }

    @Test func stepExpansionSaysWhatEachSymbolStandsFor() {
        let note = VoiceTutorDirective.stepDetail(number: 2, total: 3, text: "v = a t", hasFigure: false)
        #expect(note.contains("what each symbol in it stands for"))
        #expect(note.contains("tiny numeric example only if it helps"))
    }

    @Test func arrowsOnlyShowStatedRelations() {
        #expect(system.contains("Never draw an arrow between two separate objects the step does not relate"))
        #expect(system.contains("to just point at something, circle it"))
    }

    @Test func aMarkWithNoMarkerIsDroppedButMarkedAndFormulaMarksStay() throws {
        let json = """
        {"opening": null, "spoken": "Primeiro olha para o [[0]]a. Depois olha para o b.",
         "drawing": [
          {"op":"circle","term":"a","from":null,"to":null,"latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null,"segment":null,"anchor":null,"point":null,"label":null},
          {"op":"circle","term":"b","from":null,"to":null,"latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null,"segment":1,"anchor":"b","point":null,"label":null},
          {"op":"arrow","term":null,"from":"H+","to":"SO4","latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null,"segment":null,"anchor":null,"point":null,"label":null},
          {"op":"formula","term":null,"from":null,"to":null,"latex":"F = ma","expression":null,"variable":null,"xMin":null,"xMax":null,"segment":null,"anchor":null,"point":null,"label":null}
         ]}
        """
        let reply = try VoiceTutorReply.decode(from: json).droppingUnlitMarks()
        #expect(reply.drawing.count == 2)
        #expect(reply.drawing[0].term == "a" && reply.drawing[0].mentionUTF16 != nil)
        if case .formula = reply.drawing[1].kind {} else { Issue.record("formula should stay") }
    }

    @Test func promptSaysEveryItemNeedsAMarker() {
        #expect(system.contains("Every item in \"drawing\" must be triggered by a [[n]]"))
    }
}
