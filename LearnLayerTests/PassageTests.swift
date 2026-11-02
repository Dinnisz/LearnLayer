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
        #expect(chunk.text == "uma linha e as pilastras de ferro")
        #expect(chunk.footnotes == [PassageChunk.Marker(offset: "uma linha e as pilastras".count, number: 6)])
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
