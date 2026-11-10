import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// LaTeX PDFs set ≠, ∉, ⊄ … as a long solidus (U+0338) over the sign, which the text layer keeps apart, often before
/// the sign: read as the one symbol, so the relation check does not count a second «=» (CDI3 1(a) «(t̸= 0)»).
@Suite @MainActor
struct NegatedRelationsTests {
    /// CDI3 (1.º teste 2025/26) 1(a), as PDFKit reads its text layer.
    private static let cdi3Line = "(a) (5,0 val.)\ny′\n=\n1\nt y−tcos t+ t2 (t\u{0338}= 0)"
    /// Its reading (fast-questions.json), the one the check set aside as «relation lost (=)».
    private static let cdi3Reading = "$y^{\\prime}=\\frac{1}{t}y-t\\cos t+t^{2}$\n$(t\\neq0)$"

    @Test func theSlashBeforeOrAfterItsSignIsTheNegatedSign() {
        #expect(TextNormalizer.negatedRelations("(t\u{0338}= 0)") == "(t\u{2260} 0)")
        #expect(TextNormalizer.negatedRelations("(t =\u{0338} 0)") == "(t \u{2260} 0)")
        #expect(TextNormalizer.negatedRelations("t \u{0338} = 0") == "t \u{2260} 0")
        #expect(TextNormalizer.negatedRelations("a\u{0338}<b, a>\u{0338}b") == "a≮b, a≯b")
        #expect(TextNormalizer.negatedRelations("x\u{0338}≤1, x\u{0338}≥1") == "x≰1, x≱1")
        #expect(TextNormalizer.negatedRelations("x\u{0338}∈A, A\u{0338}⊂B, A⊆\u{0338}B, a\u{0338}≡b") == "x∉A, A⊄B, A⊈B, a≢b")
        // Nothing to compose: left as it is.
        #expect(TextNormalizer.negatedRelations("x = 1, ã") == "x = 1, ã")
        #expect(TextNormalizer.negatedRelations("a\u{0338}b") == "a\u{0338}b")
    }

    @Test func theNormalizerComposesThemToo() {
        #expect(TextNormalizer.normalize("(t\u{0338}= 0)") == "(t≠ 0)")
        #expect(!TextNormalizer.normalize(Self.cdi3Line).unicodeScalars.contains("\u{0338}"))
    }

    @Test func cdi3OneAKeepsItsRelationsOnceComposed() {
        // Raw, «t̸=» counted as a second «=»: every reading was set aside and the crop shown.
        let composed = TextNormalizer.normalize(Self.cdi3Line)
        #expect(composed.contains("(t≠ 0)"))
        #expect(PDFQuestionRead.lostRelation(text: composed, reading: Self.cdi3Reading) == nil)
        // The check composes the text it is given as well.
        #expect(PDFQuestionRead.lostRelation(text: Self.cdi3Line, reading: Self.cdi3Reading) == nil)
        // «≠» read as «=» is still lost.
        #expect(PDFQuestionRead.lostRelation(text: composed, reading: "$y'=\\frac{1}{t}y-t\\cos t+t^2$ $(t=0)$") == "≠")
    }

    @Test func oneRelationShortOfSeveralIsASlipButALostOrSwappedSignIsNot() {
        // Two «=» on the page, one read: a slip, shown rather than the crop.
        #expect(PDFQuestionRead.isMinorRelationShortfall(text: "x = 1 e y = 2", reading: "$x = 1$, $y 2$"))
        #expect(PDFQuestionRead.isMinorRelationShortfall(text: "a ≤ b ≤ c", reading: "$a \\leq b, c$"))
        // The only relation lost (CDI 1(e) «x < 1/x» read as «1/x»): a side of the formula gone.
        #expect(!PDFQuestionRead.isMinorRelationShortfall(text: "e) x <, ⏎ x", reading: "e) $\\frac{1}{x}$,"))
        // «≠» read as «=»: wrong maths, never shown.
        #expect(!PDFQuestionRead.isMinorRelationShortfall(text: "y = 1 (t ≠ 0)", reading: "$y = 1$ $(t = 0)$"))
        // «≤» read as «=» (CDI 1(o)).
        #expect(!PDFQuestionRead.isMinorRelationShortfall(text: "o) |x|≤|x−2|, a = b", reading: "o) $|x| = |x-2|$, $a = b$"))
        // Two lost.
        #expect(!PDFQuestionRead.isMinorRelationShortfall(text: "a = b = c = d", reading: "$a = b c d$"))
        // Nothing lost is no shortfall at all.
        #expect(!PDFQuestionRead.isMinorRelationShortfall(text: "a = b", reading: "$a = b$"))
    }
}
