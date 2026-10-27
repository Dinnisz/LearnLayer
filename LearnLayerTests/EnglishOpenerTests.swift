import Foundation
import Testing
@testable import LearnLayer

/// English openers: Kokoro "af_heart" clips, chosen from English words, the English subject or an English app.
@Suite @MainActor
struct EnglishOpenerTests {
    private func en(_ words: String, _ exercise: String = "Find the acceleration of the block on the incline.") -> String? {
        VoiceTutorOpener.line(for: words, questionText: exercise, language: .en)
    }

    @Test func englishIntentsMapToTheirLines() {
        #expect(en("explain") == "Let's take a look.")
        #expect(en("can you explain this to me") == "Let's take a look.")
        #expect(en("explain point 3") == "Let's go to point 3.")
        #expect(en("explain step two") == "Let's go to point 2.")
        #expect(en("explain the last step") == "Let's go to the last point.")
        #expect(en("give me a hint") == "Here's just a hint.")
        #expect(en("explain it better") == "Let me explain it another way.")
        #expect(en("I don't understand") == "Let me explain it another way.")
        #expect(en("why is the acceleration negative?") == "Good question, let's see.")
        #expect(en("what is the block doing", "Find the acceleration of the block.") == "Good question, let's see.")
    }

    @Test func englishSmallTalkGetsNoOpener() {
        for words in ["what's your name?", "hello", "how are you?", "thanks", "who are you?", "what time is it?", "are you a robot?"] {
            #expect(en(words) == nil, "\(words)")
        }
    }

    @Test func settingsDecideTheLanguageAndFollowTheMacWhenUnset() {
        #expect(TutorLanguage.resolve(setting: "en", preferred: ["pt-PT"]) == .en)
        #expect(TutorLanguage.resolve(setting: "pt-PT", preferred: ["en-GB"]) == .pt)
        #expect(TutorLanguage.resolve(setting: "", preferred: ["en-GB", "pt-PT"]) == .en)
        #expect(TutorLanguage.resolve(setting: nil, preferred: ["pt-PT", "en-GB"]) == .pt)
        #expect(TutorLanguage.resolve(setting: nil, preferred: ["fr-FR"]) == .pt)
        #expect(TutorLanguage.resolve(setting: nil, preferred: []) == .pt)
        #expect(TutorLanguage.settingKey == AppPreferences.languageKey)
        #expect(TutorLanguage.en.locale == "en-US" && TutorLanguage.pt.locale == "pt-PT")
        #expect(VoiceTutorOpener.Language.self == TutorLanguage.self)
    }

    @Test func everyEnglishLineShipsAsAKokoroClip() throws {
        let lines = VoiceTutorOpener.recordedLines(language: .en)
        #expect(lines.count == 39)
        for line in lines {
            let clip = try #require(OpenerClips.englishClip(for: line), "\(line)")
            #expect(clip.count > 2_000, "\(line)")
        }
        #expect(VoiceTutorOpener.clipName(for: "Let's take a look.", language: .en) == "opener-en-let-s-take-a-look")
        #expect(VoiceTutorOpener.clipName(for: "Vamos lá ver isto.", language: .pt) == "opener-vamos-la-ver-isto")
        let names = VoiceTutorOpener.recordedLines(language: .en).map { VoiceTutorOpener.clipName(for: $0, language: .en) }
        #expect(Set(names).count == names.count)
    }

    @Test func portugueseOpenersAreUnchanged() {
        #expect(VoiceTutorOpener.line(for: "explica-me") == "Vamos lá ver isto.")
        #expect(VoiceTutorOpener.line(for: .explain, language: .en) == "Let's take a look.")
        #expect(VoiceTutorOpener.Language.en.locale == "en-US")
    }
}
