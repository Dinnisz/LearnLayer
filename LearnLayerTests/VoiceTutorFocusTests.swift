import Testing
@testable import LearnLayer

struct VoiceTutorFocusTests {
    private func user(_ focus: VoiceTutorFocus, question: String = "", page: String = "Exercício 1 e 2") -> String {
        VoiceTutorPrompt.user(
            transcript: "explica", question: question, page: page, subject: nil, focus: focus
        )
    }

    @Test func openQuestionIsTheThingToExplain() {
        let message = user(.openItem, question: "Calcula a derivada de x^2")
        #expect(message.contains("Open item: the student has the question above open"))
        #expect(message.contains("do not pick another exercise"))
        #expect(!message.contains("nothing is selected"))
    }

    @Test func selectionBeatsThePage() {
        let message = user(.selection)
        #expect(message.contains("selected the text at the start of the Page section"))
    }

    @Test func severalExercisesWithNothingSelectedAsksWhich() {
        let message = user(.page(exerciseLabels: ["1", "2", "3"]))
        #expect(message.contains("nothing is selected"))
        #expect(message.contains("3 exercises"))
        #expect(message.contains("do not recommend one"))
        #expect(message.contains("Ask which exercise"))
    }

    @Test func aSingleExercisePageIsExplainedDirectly() {
        let message = user(.page(exerciseLabels: ["1"]))
        #expect(message.contains("Open item: the visible page"))
        #expect(!message.contains("Ask which exercise"))
        #expect(user(.page(exerciseLabels: [])).contains("Open item: the visible page"))
    }

    @Test func unspecifiedFocusLeavesTheMessageAsBefore() {
        #expect(VoiceTutorFocus.unspecified.note == nil)
        #expect(!user(.unspecified).contains("Open item"))
    }

    @Test func focusTravelsThroughTheRequest() {
        let request = OpenRouterClient.voiceTutorRequest(
            transcript: "x", question: "", page: "p", subject: nil, language: "pt-PT",
            focus: .page(exerciseLabels: ["1", "2"])
        )
        #expect(request.user.contains("2 exercises"))
    }

    @Test func promptRulesForbidRecommendingAnExercise() {
        let system = VoiceTutorPrompt.system(language: "Portuguese")
        #expect(system.contains("never switch to a different or \"recommended\" exercise"))
        #expect(system.contains("ask in one short pt-PT sentence"))
        #expect(VoiceTutorPrompt.version != IllustrationPrompt.version)
    }

    @Test func contextCarriesTheFocus() {
        var context = VoiceTutorContext(transcript: "t", questionText: "", pageText: "p", subject: nil)
        #expect(context.focus == .unspecified)
        context.focus = .openItem
        #expect(context.focus == .openItem)
    }
}
