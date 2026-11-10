import AppKit
import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct PassageTests {
    @Test func findsAQuoteAcrossHyphenationAndLineBreaks() {
        let source = "o mar desbo-\ncadamente alto naquela tarde"
        let range = Passage.locate("o mar desbocadamente alto", in: source)
        #expect(range != nil)
        if let range {
            #expect(String(Array(source)[range]).contains("desbo"))
        }
    }

    @Test func anInventedQuoteIsNotFound() {
        let source = "O narrador descreve a praia ao entardecer."
        #expect(Passage.locate("a montanha nevada no inverno", in: source) == nil)
    }

    @Test func passageChunkJoinsAHyphenatedLine() {
        let chunk = PassageChunk(lines: [
            PassageLine(number: 5, text: "desbo-"),
            PassageLine(number: 6, text: "cadamente"),
        ])
        #expect(chunk.text == "desbocadamente")
        #expect(chunk.markers.contains { $0.number == 5 && $0.offset == 0 })
    }

    @Test func footnoteDigitGluedToAWordIsSplitOffAsAMark() {
        let chunk = PassageChunk(lines: [PassageLine(number: nil, text: "Reluz, viscoso, o rio; apressam-se as obreiras5; E num")])
        #expect(chunk.text == "Reluz, viscoso, o rio; apressam-se as obreiras; E num")
        #expect(chunk.footnotes == [PassageChunk.Marker(offset: "Reluz, viscoso, o rio; apressam-se as obreiras".count, number: 5)])
    }

    @Test func footnoteOffsetsFollowEarlierLines() {
        let chunk = PassageChunk(lines: [
            PassageLine(number: nil, text: "uma linha"),
            PassageLine(number: nil, text: "e as pilastras6 de ferro"),
        ])
        #expect(chunk.text == "uma linha\ne as pilastras de ferro")
        #expect(chunk.footnotes == [PassageChunk.Marker(offset: "uma linha\ne as pilastras".count, number: 6)])
    }

    /// The «Texto de apoio» shows a poem as printed: one verse per line, its numbers at the start of theirs.
    @Test func passageChunkKeepsOneVersePerLine() {
        let chunk = PassageChunk(lines: [
            PassageLine(number: 10, text: "Reluz, viscoso, o rio; apressam-se as obreiras5;"),
            PassageLine(number: 11, text: "E num cardume negro, hercúleas, galhofeiras,"),
            PassageLine(number: 12, text: "Correndo com firmeza, assomam as varinas."),
        ])
        #expect(chunk.text.components(separatedBy: "\n") == [
            "Reluz, viscoso, o rio; apressam-se as obreiras;",
            "E num cardume negro, hercúleas, galhofeiras,",
            "Correndo com firmeza, assomam as varinas.",
        ])
        #expect(chunk.markers == [PassageChunk.Marker(offset: 0, number: 10)])
        // A quote over two verses is still found.
        #expect(Passage.locate("galhofeiras, Correndo com firmeza", in: chunk.text) != nil)
    }

    /// The menu's number keys, from the row above the letters or the keypad: 3 is the third choice.
    @Test func numberKeysPickTheMenuChoice() {
        #expect(ChoiceKeys.index(characters: "1", modifiers: []) == 0)
        #expect(ChoiceKeys.index(characters: "3", modifiers: []) == 2)
        #expect(ChoiceKeys.index(characters: "3", modifiers: .numericPad) == 2)
        #expect(ChoiceKeys.index(characters: "4", modifiers: [.numericPad, .function]) == 3)
        #expect(ChoiceKeys.index(characters: "3", modifiers: .command) == nil)
        #expect(ChoiceKeys.index(characters: "0", modifiers: []) == nil)
        #expect(ChoiceKeys.index(characters: "a", modifiers: []) == nil)
        var picked: [Int] = []
        let token = ChoiceKeys.show((0..<4).map { index in { picked.append(index) } })
        #expect(ChoiceKeys.isShowing)
        ChoiceKeys.hide(token)
        #expect(!ChoiceKeys.isShowing)
    }

    /// A verse is read literally before a figure is named.
    @Test func thePromptReadsVersesLiterallyFirst() {
        let system = ProblemPrompt.system(language: "Portuguese (Portugal)")
        #expect(system.contains("Read a verse literally first"))
        #expect(system.contains("fishermen lost at sea"))
    }

    @Test func digitsInsideWordsAndSeparateNumbersStay() {
        #expect(Passage.splittingFootnotes("H2O em 1880 e 12 homens").text == "H2O em 1880 e 12 homens")
    }
}

/// The answer column keeps clear of the mascot at the bottom-right: a side inset
/// (not only the bottom gap) so mid-scroll lines never run under the orb.
struct MascotClearanceTests {
    @Test func answerColumnKeepsASideAndBottomInset() {
        #expect(MascotClearance.trailing >= 72)
        #expect(MascotClearance.bottom >= 72)
    }
}
