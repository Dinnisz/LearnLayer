import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct LatexTextTests {
    @Test func fracWithoutBracesBecomesUnicode() {
        #expect(LatexText.unicode(#"-\frac92"#) == "−9/2")
        #expect(LatexText.normalized(#"\frac92"#).contains(#"\frac{9}{2}"#))
    }

    @Test func leftHandLimit() {
        let text = LatexText.unicode(#"\lim_{x\to3^-}"#)
        #expect(text.contains("lim"))
        #expect(text.contains("x"))
        #expect(text.contains("→"))
        #expect(text.contains("3"))
        #expect(text.contains("⁻"))
    }

    @Test func accentedTextIsSplitOutOfMaths() {
        let latex = #"f \text{ é contínua } em 0"#
        let pieces = LatexText.accentedTextPieces(MathView.withAccents(latex))
        #expect(pieces != nil)
        #expect(pieces?.contains { $0.isText && $0.content.contains("contínua") } == true)
    }

    @Test func proseIsDetectedWhenTheWordsCarryTheContent() {
        let latex = #"\text{A função é contínua à esquerda e crescente no intervalo dado.}"#
        #expect(LatexText.isProse(latex))
        #expect(!LatexText.isProse(#"\frac{9}{2}"#))
    }
}
