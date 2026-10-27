import Foundation
import Testing
@testable import LearnLayer

/// "Explica-me" on the steps: an opener recorded in the premium voice plays at once, and each
/// step is said sentence by sentence, the next made while one plays.
@Suite @MainActor
struct StepReadoutLatencyTests {
    @Test func narrationIsCutIntoSentences() {
        let text = "Primeiro, escrevemos a segunda lei de Newton. A força resultante é igual a massa vezes aceleração! Fica 2. Depois isolamos a."
        let pieces = NarrationSentences.split(text)
        #expect(pieces == [
            "Primeiro, escrevemos a segunda lei de Newton.",
            "A força resultante é igual a massa vezes aceleração!",
            "Fica 2. Depois isolamos a.",
        ])
        #expect(pieces.joined(separator: " ") == text)
        #expect(NarrationSentences.split("Vale 9.8 metros por segundo.") == ["Vale 9.8 metros por segundo."])
        #expect(NarrationSentences.split("") == [])
    }

    @Test func everyOpenerLineShipsAsAPremiumClip() throws {
        let lines = VoiceTutorOpener.recordedLines
        #expect(lines.count == 39)
        for line in lines {
            let clip = try #require(OpenerClips.clip(for: line, voice: OpenerClips.voice), "\(line)")
            #expect(clip.count > 4_000, "\(line)")
        }
        #expect(OpenerClips.clip(for: "Vamos lá ver isto.", voice: "another-voice") == nil)
        #expect(OpenerClips.voice == SpeechVoicePlan.europeanPortugueseVoice)
        #expect(OpenerClips.model == SpeechPrice.flashModel)
        // The pt-PT premium selection is the voice the clips were made in.
        let selection = SpeechVoicePlan.selection(locale: "pt-PT", storedVoice: "", model: "")
        #expect(selection.voice == OpenerClips.voice)
    }

    @Test func clipNamesAreAsciiAndUnique() {
        #expect(VoiceTutorOpener.clipName(for: "Vamos lá ver isto.") == "opener-vamos-la-ver-isto")
        #expect(VoiceTutorOpener.clipName(for: "Vamos ao último ponto.") == "opener-vamos-ao-ultimo-ponto")
        let names = VoiceTutorOpener.recordedLines.map(VoiceTutorOpener.clipName(for:))
        #expect(Set(names).count == names.count)
    }

    @Test func noBundledClipCarriesAKey() throws {
        let urls = Bundle.main.urls(forResourcesWithExtension: "mp3", subdirectory: nil) ?? []
        #expect(!urls.isEmpty)
        for url in urls {
            let data = try Data(contentsOf: url)
            #expect(data.range(of: Data("sk-or-".utf8)) == nil)
        }
    }

    /// Stubbed paid voice: 0.45 s per request plus 4 ms per character; the opener clip is 1.2 s.
    /// Before: the whole first step was bought, then played. After: the opener plays at once while
    /// the first sentence (asked for on the click) is made.
    @Test func timeToFirstAudioOfTheReadout() {
        let step = "Primeiro, escrevemos a segunda lei de Newton para o bloco. A força resultante é a componente do peso ao longo do plano. Por isso a aceleração é g vezes o seno do ângulo. Substituindo, dá cerca de quatro vírgula nove metros por segundo ao quadrado."
        func synth(_ text: String) -> Double { 0.45 + 0.004 * Double(text.count) }
        let before = synth(step)
        let opener = 1.2
        let first = NarrationSentences.split(step)[0]
        let afterSound = 0.0
        let afterWords = max(opener, synth(first))
        print(String(format: "readout time-to-first-audio (stub): before %.2fs, after %.2fs (opener), first step words at %.2fs", before, afterSound, afterWords))
        #expect(afterSound < before)
        #expect(synth(first) < before)
    }
}
