import Foundation
import Testing
@testable import LearnLayer

/// English chosen in Settings: the voice tutor, the readout and a step's expansion speak
/// English (Kokoro Heart on this Mac); the pt-PT rules stay in the Portuguese prompt only.
@Suite @MainActor
struct EnglishTutorTests {
    private let english = VoiceTutorPrompt.system(language: VoiceLocale.promptLanguage(identifier: "en-US"))
    private let portuguese = VoiceTutorPrompt.system(language: VoiceLocale.promptLanguage(identifier: "pt-PT"))

    @Test func theEnglishPromptAsksForEnglishWithNoPortugueseRules() {
        #expect(english.contains("Always write and speak English only"))
        #expect(english.contains("Never reply in Portuguese."))
        #expect(english.contains("natural conversational speech in English only"))
        #expect(english.contains("\"x equals x zero plus v zero times t\""))
        #expect(english.contains("ask in one short English sentence"))
        for portugueseOnly in ["pt-PT", "crusta", "crosta", "igual a", "Never reply in English", "dezanove", "olha para", "aliás"] {
            #expect(!english.contains(portugueseOnly), "\(portugueseOnly)")
        }
        // Every swap found its text: the Portuguese prompt still holds each one.
        for (pt, _) in VoiceTutorPrompt.englishSwaps {
            #expect(portuguese.contains(pt), "\(pt.prefix(50))")
        }
    }

    @Test func thePortuguesePromptKeepsItsRules() {
        #expect(portuguese == VoiceTutorPrompt.system(language: "Portuguese"))
        #expect(portuguese.contains("Always write and speak European Portuguese (pt-PT) only"))
        #expect(portuguese.contains("write \"crusta\" (never \"crosta\")"))
        // Same structure in both: the key order, the marks, the step rules.
        for shared in ["\"opening\", then \"drawing\", then \"spoken\"", "Step to expand", "Never correct yourself mid-answer", "At most eight marks"] {
            #expect(english.contains(shared) && portuguese.contains(shared), "\(shared)")
        }
    }

    @Test func aCutReplyContinuesInTheSameLanguage() {
        #expect(VoiceTutorPrompt.continuationUser(partialJSON: "{", language: .en).contains("Continue in English"))
        #expect(!VoiceTutorPrompt.continuationUser(partialJSON: "{", language: .en).contains("pt-PT"))
        #expect(VoiceTutorPrompt.continuationUser(partialJSON: "{").contains("Continue in pt-PT"))
    }

    @Test func theReadoutCuesAndThePointingNoteFollowTheLanguage() {
        #expect(MascotGuide.narration(step: "Isolate t.", quotes: [], hasFigure: true, pointer: true, language: .en)
            == "Look at the figure. Isolate t.")
        #expect(MascotGuide.narration(step: "Isolate t.", quotes: ["v₀", "t"], hasFigure: false, pointer: false, language: .en)
            == "Notice “v₀” and “t”. Isolate t.")
        #expect(MascotGuide.narration(step: "Isola t.", quotes: [], hasFigure: true, pointer: true) == "Olha para a figura. Isola t.")
        var plan = ExplanationPlanner.plan(PlannerInput(question: "q", kind: .exercise, adaptationsEnabled: false))
        plan.pointer = true
        #expect(VoiceTutorDirective.pointing(plan, hasFigure: true, language: .en)?.contains("\"look at the graph\"") == true)
        #expect(VoiceTutorDirective.pointing(plan, hasFigure: true, language: .en)?.contains("olha") == false)
        #expect(VoiceTutorDirective.pointing(plan, hasFigure: true)?.contains("\"olha para o gráfico\"") == true)
    }

    @Test func writtenExplanationsFollowSettings() {
        #expect(SolutionProvider.language(of: "Calcula a velocidade do bloco.") == TutorLanguage.current.promptName)
        #expect(AISettings.studentLanguage == TutorLanguage.current.promptName)
        #expect(TutorLanguage.en.promptName == "English")
        #expect(TutorLanguage.pt.promptName == "Portuguese (Portugal)")
    }

    @Test func kokoroNeedsTheWholeInstallAndNeverRunsUnderTests() {
        let root = "/k"
        let all: Set<String> = ["/k/.venv/bin/python", "/k/models/kokoro-v1.0.onnx", "/k/models/voices-v1.0.bin"]
        #expect(KokoroSpeech.install(root: root) { all.contains($0) }?.python == "/k/.venv/bin/python")
        #expect(KokoroSpeech.install(root: root) { all.subtracting(["/k/models/voices-v1.0.bin"]).contains($0) } == nil)
        #expect(!KokoroSpeech.available)
        #expect(Bundle.main.path(forResource: "kokoro_speak", ofType: "py") != nil)
    }
}
