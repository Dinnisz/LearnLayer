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

    @Test func aRelationThenSpacingThenABinaryOperatorTripsUntilNormalized() {
        // SwiftMath asserts "Invalid space between Relation and Binary Operator"
        // on the minus after `\Rightarrow\;`.
        let formula = #"i^{37}=i^{36}\cdot i=i\;\Rightarrow\;-\sqrt{3}+i=2\,e^{i\frac{5\pi}{6}}"#
        #expect(LatexText.wouldTripTypesetter(formula))
        #expect(!LatexText.wouldTripTypesetter(LatexText.normalized(formula)))
        // A plain space is not that assertion: the relation stays visible.
        #expect(!LatexText.wouldTripTypesetter(#"a\Rightarrow -b"#))
        let pairs = [
            #"a\leq\;\times b"#,
            #"a\geq\,-b"#,
            #"a\approx\;+b"#,
            #"a\in\;\cdot b"#,
            #"a\longrightarrow\;-b"#,
            #"a\neq\;\pm y"#,
            #"a\to\;-b"#,
            #"a\implies\;-b"#,
        ]
        for pair in pairs {
            #expect(LatexText.wouldTripTypesetter(pair))
            #expect(!LatexText.wouldTripTypesetter(LatexText.normalized(pair)))
        }
    }

    @Test func unsupportedCommandsBecomeOnesTheRendererReads() {
        let implies = LatexText.normalized(#"\implies"#)
        #expect(implies.contains(#"\Rightarrow"#))
        let greater = LatexText.normalized(#"\geqslant"#)
        #expect(greater.contains(#"\geq"#))
        #expect(!greater.contains("geqslant"))
        let arrow = LatexText.normalized(#"\xrightarrow{2}"#)
        #expect(arrow.contains(#"\longrightarrow"#))
        #expect(!arrow.contains("stackrel"))
        #expect(LatexText.normalized(#"\:"#).contains(#"\;"#))
        let modulus = LatexText.normalized(#"\pmod{5}"#)
        #expect(modulus.contains("mod"))
        #expect(modulus.contains("5"))
        let table = LatexText.normalized(#"\begin{array}{cc}1&2\end{array}"#)
        #expect(!table.contains("begin{array}"))
        let rowBreak = LatexText.normalized(#"x=1 \\ y=2"#)
        #expect(!rowBreak.contains(#"\;"#))
        #expect(rowBreak.contains("\\\\"))
    }

    @Test func unicodeKeepsEveryDigitWhenAMarkWouldFuseWithIt() {
        func digits(_ text: String) -> String {
            String(text.compactMap { character -> Character? in
                character.isASCII && character.isNumber ? character : nil
            }.sorted())
        }
        #expect(digits(LatexText.unicode(#"\overline{10}"#)) == digits(#"\overline{10}"#))
        #expect(digits(LatexText.unicode(#"\vec{10}"#)) == digits(#"\vec{10}"#))
        #expect(digits(LatexText.unicode(#"\overrightarrow{12}"#)) == digits(#"\overrightarrow{12}"#))
    }

    @Test func proseIsDetectedWhenTheWordsCarryTheContent() {
        let latex = #"\text{A função é contínua à esquerda e crescente no intervalo dado.}"#
        #expect(LatexText.isProse(latex))
        #expect(!LatexText.isProse(#"\frac{9}{2}"#))
    }
}
