import Foundation
import Testing
@testable import LearnLayer

/// Drawn options get one line each, and the spoken turn keeps every angle at one vertex.
@Suite
struct OptionFiguresAndAngleGuardTests {
    private let figure = """
        Quatro gráficos de velocidade em função do tempo.
        (A): reta crescente a partir da origem
        (B): reta horizontal acima do eixo
        (C): reta decrescente que corta o eixo do tempo
        (D): parábola com concavidade para cima
        """

    @Test func drawnOptionsAreParsedOnePerLetter() {
        let options = OptionFigures.parse(figure)
        #expect(options.map(\.letter) == ["A", "B", "C", "D"])
        #expect(options[1].text == "reta horizontal acima do eixo")
    }

    @Test func aSingleLetterOrNoFigureIsNotAnOptionList() {
        #expect(OptionFigures.parse(nil).isEmpty)
        #expect(OptionFigures.parse("Um triângulo.\n(A): só uma").isEmpty)
        #expect(OptionFigures.contextBlock("Um triângulo ABC.") == nil)
    }

    @Test func theSpokenTurnGetsEachOptionsFeature() throws {
        let block = try #require(OptionFigures.contextBlock(figure))
        #expect(block.hasPrefix("Options as drawn (for each wrong option, name its own flaw"))
        #expect(block.contains("(C): reta decrescente que corta o eixo do tempo"))
    }

    @Test func promptsAskForOneLinePerDrawnOption() {
        #expect(OptionFigures.transcriptionRule.contains("describe EVERY option separately"))
        #expect(ProblemPrompt.system(language: "Portuguese").contains("describe EVERY option separately"))
        #expect(FigureTranscription.version == "2")
        #expect(ProblemPrompt.version == "32")
    }

    @Test func stepExpansionKeepsAnglesWhereTheStepsPutThem() {
        let note = VoiceTutorDirective.stepDetail(number: 2, total: 3, text: "x", hasFigure: true)
        #expect(note.contains("Stay consistent with the figure description and the steps"))
        #expect(note.contains("Never place it somewhere else first and then correct yourself"))
        #expect(VoiceTutorPrompt.system(language: "Portuguese").contains("Never correct yourself mid-answer"))
    }

    // The v20 MatA635 "explica o ponto 2" expansion.
    private let mat635 = """
        O ângulo alfa está em O, entre o raio OB e a vertical. Aliás, quer dizer, o ângulo entre \
        OB e a vertical não é alfa, mas o ângulo alfa aparece como ângulo alterno interno em B.
        """

    @Test func anAngleMovingBetweenVerticesIsFlagged() {
        #expect(VoiceTutorGuard.conflictingAngleLocations(spoken: mat635) == ["alfa: O, B"])
        #expect(VoiceTutorGuard.conflictingAngleLocations(spoken: "O ângulo α está em B. Em B, α vale 30°.").isEmpty)
    }

    @Test func angleLocationsTheSourcesDoNotGiveAreFlagged() {
        let sources = "Passo 2: o ângulo OBC = α, por serem alternos internos."
        #expect(VoiceTutorGuard.unsupportedAngleLocations(spoken: mat635, sources: sources) == ["alfa at O"])
        #expect(VoiceTutorGuard.unsupportedAngleLocations(spoken: "O ângulo alfa está em B.", sources: sources).isEmpty)
        #expect(VoiceTutorGuard.unsupportedAngleLocations(spoken: mat635, sources: "").isEmpty)
    }

    @Test func wordsThatOnlyLookLikeAnglesAreIgnored() {
        #expect(VoiceTutorGuard.angleLocations(in: "O programa fica em C.").isEmpty)
        #expect(VoiceTutorGuard.angleLocations(in: "Isto fica em A.").isEmpty)
    }

    @Test func selfCorrectionsAreFlagged() {
        #expect(VoiceTutorGuard.selfCorrections(spoken: mat635) == ["alias,", "quer dizer"])
        #expect(VoiceTutorGuard.selfCorrections(spoken: "O ângulo α está em B.").isEmpty)
        let issues = VoiceTutorGuard.issues(spoken: mat635, sources: "o ângulo OBC = α")
        #expect(issues.contains("angle moves: alfa: O, B"))
        #expect(issues.contains("self-correction: quer dizer"))
    }
}
