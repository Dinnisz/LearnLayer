import Foundation
import Testing
@testable import LearnLayer

@Suite
struct VoiceTutorPromptStructureTests {
    private var system: String { VoiceTutorPrompt.system(language: "Portuguese") }

    @Test func versionIsBumpedAndDistinctFromTheOtherPrompts() {
        #expect(VoiceTutorPrompt.version == "18")
        #expect(VoiceTutorPrompt.version != IllustrationPrompt.version)
        #expect(VoiceTutorPrompt.version != ProblemPrompt.version)
        #expect(VoiceTutorPrompt.version != ExplanationPrompt.version)
    }

    @Test func speaksEuropeanPortugueseOnly() {
        #expect(system.contains("European Portuguese (pt-PT)"))
        #expect(system.contains("Never reply in English."))
    }

    @Test func teachesOneStepAtATimeWithTheReasonAndTheMeaning() {
        #expect(system.contains("How to explain, step by step:"))
        #expect(system.contains("One idea per sentence, one step at a time"))
        #expect(system.contains("Say why the step is done"))
        #expect(system.contains("Never say a symbol without its meaning"))
        #expect(system.contains("what it stands for and its unit"))
        #expect(system.contains("about twelve words or fewer"))
        #expect(system.contains("at most two to four short sentences"))
    }

    @Test func pointsAtTheFigureAndTheFormulaWhileTalking() {
        #expect(system.contains("Point at the figure or the formula while you talk"))
        #expect(system.contains("every sentence that refers to something on screen has a drawing item"))
        for example in ["a [[0]]fórmula diz", "o [[0]]a", "esse mesmo [[1]]a", "Say the name, then mark the letter"] {
            #expect(system.contains(example), "missing pointing example: \(example)")
        }
        for op in ["\"highlight\"", "\"circle\"", "\"arrow\"", "\"formula\"", "\"plot\""] {
            #expect(system.contains(op), "missing op: \(op)")
        }
    }

    @Test func explainsTheWholeSolutionByDefaultAndOnlyTheQuestionWhenSpecific() {
        #expect(system.contains("By default explain the WHOLE solution, from the first step to the final result"))
        #expect(system.contains("Only when the student asks something specific"))
        #expect(system.contains("answer just that question"))
        #expect(system.contains("do not stop after the first step"))
        #expect(system.contains("final result at the end"))
        #expect(system.contains("answer only that and nothing more"))
        #expect(system.contains("At most eight marks"))
        #expect(VoiceTutorPrompt.initialMaxTokens >= 2_000)
        #expect(OpenRouterClient.estimatedVoiceTutorCallCost(
            model: AISettings.strongModel, maxTokens: VoiceTutorPrompt.initialMaxTokens) < 0.05)
    }
}
