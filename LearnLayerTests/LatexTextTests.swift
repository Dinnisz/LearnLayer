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

    @Test func spacingBeforeABinaryOperatorDoesNotReachTheTypesetter() {
        // Punctuation, then a spacing command, then \times: SwiftMath asserts
        // "Invalid space between Punctuation and Binary Operator".
        let crashing = #"5\times 4!,\,\times 4!"#
        #expect(LatexText.wouldTripTypesetter(crashing))
        let safe = LatexText.normalized(crashing)
        #expect(!LatexText.wouldTripTypesetter(safe))
        #expect(safe.contains(#"\times"#))
        #expect(!safe.contains(#"\,"#))
        #expect(safe.contains("!"))

        // "!" is a close delimiter in SwiftMath 1.7.3, so a factorial glued
        // to \times is not that assertion.
        let factorial = #"5\times 4!\times 4!"#
        #expect(!LatexText.wouldTripTypesetter(factorial))
        #expect(LatexText.normalized(factorial) == factorial)

        #expect(LatexText.wouldTripTypesetter(#"n;\ \times m"#))
        #expect(!LatexText.wouldTripTypesetter(LatexText.normalized(#"n;\ \times m"#)))
        #expect(LatexText.wouldTripTypesetter(#"f\colon\;\times g"#))
        #expect(!LatexText.wouldTripTypesetter(LatexText.normalized(#"f\colon\;\times g"#)))

        // The sign after a relation keeps the same treatment as before.
        let sign = #"x=3:\; -\frac92"#
        #expect(LatexText.wouldTripTypesetter(sign))
        let normalizedSign = LatexText.normalized(sign)
        #expect(!LatexText.wouldTripTypesetter(normalizedSign))
        #expect(normalizedSign.contains(#"\frac{9}{2}"#))
        #expect(!normalizedSign.contains(#"\;"#))

        // An ordinary atom before \times is a real binary operator; the thin
        // space is not an assertion.
        #expect(!LatexText.wouldTripTypesetter(#"a\;\times b"#))
        #expect(!LatexText.wouldTripTypesetter(LatexText.normalized(#"a\;\times b"#)))
        #expect(!LatexText.wouldTripTypesetter(#"g\,\frac{h}{1{,}50}"#))
    }

    @Test func proseIsDetectedWhenTheWordsCarryTheContent() {
        let latex = #"\text{A função é contínua à esquerda e crescente no intervalo dado.}"#
        #expect(LatexText.isProse(latex))
        #expect(!LatexText.isProse(#"\frac{9}{2}"#))
    }
}
