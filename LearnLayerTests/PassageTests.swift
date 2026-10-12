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
}
