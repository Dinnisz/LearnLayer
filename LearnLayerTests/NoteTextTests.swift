//
//  NoteTextTests.swift
//  LearnLayerTests
//

import Foundation
import Testing
@testable import LearnLayer

/// The step notes of the stage-check samples, as they must be set: every
/// formula typeset whole, every word left as text, nothing glued to a word.
@Suite struct NoteTextTests {
    private func formulas(_ note: String) -> [String] {
        NoteMath.pieces(note).filter(\.isMath).map(\.text)
    }

    @Test func aNoteIsSplitWithoutLosingAWord() {
        let notes = [
            "Para x ≤ 3 a função é dada pelo primeiro ramo, por isso f(3) calcula-se nele.",
            "À direita surge 0/0: fatoriza-se x² − 9 e usa-se o limite notável (eʸ − 1)/y → 1, com y = x − 3.",
            "Sem atrito, a resultante é a componente do peso ao longo da tábua, P sen θ, e sen θ = h/1,50.",
            "Usa-se e³ > 4 (e³ ≈ 20,09), pois e > 2.",
            "É a equação da opção (B).",
        ]
        for note in notes {
            #expect(NoteMath.pieces(note).map(\.text).joined() == note)
        }
    }

    /// "x ≤ 3 a função" was set as "x ≤ 3a": a word is never a factor.
    @Test func aWordAfterAFormulaStaysAWord() {
        #expect(formulas("Para x ≤ 3 a função é dada pelo primeiro ramo") == ["x ≤ 3"])
        #expect(formulas("Em x = 0 a derivada muda de sinal de − para +, por isso") == ["x = 0"])
        #expect(formulas("não existe limite em x = 3 e f não é contínua") == ["x = 3", "f"])
        #expect(formulas("f' < 0 em ]−∞, 0[ e f' > 0 em ]0, 3[: f decresce") == ["f' < 0", "]−∞, 0[", "f' > 0", "]0, 3[", "f"])
        #expect(formulas("g(x) = f(x) + x e procura-se um zero de g em ]−1, 0[.") == ["g(x) = f(x) + x", "g", "]−1, 0[."])
    }

    /// A comma ends a formula: "x < 3, 3 − x > 0" is two.
    @Test func aCommaSeparatesTwoFormulas() {
        #expect(formulas("Para x < 3, 3 − x > 0, logo e^{3−x} > 1 e o segundo fator") == ["x < 3,", "3 − x > 0,", "e^{3−x} > 1"])
        #expect(formulas("Como g(0) < 0 < g(−1), o teorema") == ["g(0) < 0 < g(−1),"])
    }

    /// "x² − 9" was split after x², and "(eʸ − 1)/y → 1" stayed words.
    @Test func aFormulaIsReadWhole() {
        #expect(formulas("fatoriza-se x² − 9 e usa-se o limite notável (eʸ − 1)/y → 1, com y = x − 3.")
            == ["x² − 9", "(eʸ − 1)/y → 1,", "y = x − 3."])
        #expect(formulas("À direita surge 0/0: fatoriza-se") == ["0/0"])
    }

    /// The aside in "e³ > 4 (e³ ≈ 20,09)" is its own formula, so the space
    /// before it stays; brackets of words are words.
    @Test func anAsideAndAnOptionLetterKeepTheirMeaning() {
        #expect(formulas("Usa-se e³ > 4 (e³ ≈ 20,09), pois e > 2.") == ["e³ > 4", "(e³ ≈ 20,09),", "e > 2."])
        #expect(formulas("É a equação da opção (B).").isEmpty)
        #expect(formulas("que é contínuo (soma e produto de funções contínuas), logo o limite é f(3).") == ["f(3)."])
        #expect(formulas("por isso o vetor diretor (1, 3, 0) é normal") == ["(1, 3, 0)"])
        #expect(formulas("Substituindo G(6, 9, 0) obtém-se 6 + 27 + d = 0, logo d = −33.")
            == ["G(6, 9, 0)", "6 + 27 + d = 0,", "d = −33."])
    }

    /// Factors side by side across a space: "½ a t²", "P sen θ", "9,8 m/s²".
    @Test func factorsSideBySideStayOneFormula() {
        #expect(formulas("logo d = ½ a t².") == ["d = ½ a t²."])
        #expect(formulas("da tábua, P sen θ, e sen θ = h/1,50.") == ["P sen θ,", "sen θ = h/1,50."])
        #expect(formulas("A aceleração é 9,8 m/s² e a massa 2 kg.") == ["9,8 m/s²"])
        #expect(formulas("Distância em 1,0 s").isEmpty)
        #expect(formulas("com t = 1,0 s, logo") == ["t = 1,0 s,"])
        #expect(formulas("A resultante é a componente do peso.").isEmpty)
    }

    /// Decimal commas typeset with no space; an interval's comma stays a separator.
    @Test func theLatexKeepsDecimalsAndFunctions() {
        #expect(NoteMath.latex("sen θ = h/1,50") == #"\sen  \theta  = h/1{,}50"#)
        #expect(NoteMath.latex("d = ½ a t²") == #"d = \frac{1}{2}\,a\,t^{2}"#)
        #expect(NoteMath.latex("[−1,0] ⊂ ]−∞,3]") == #"[-1,0] \subset  ]-\infty ,3]"#)
        #expect(NoteMath.latex("]−1; 2,5[") == "]-1; 2{,}5[")
        #expect(NoteMath.latex("√(x + 1) = 2") == #"\sqrt{x + 1} = 2"#)
        for note in ["Usa-se e³ > 4 (e³ ≈ 20,09), pois e > 2.", "logo d = ½ a t².", "e sen θ = h/1,50."] {
            for formula in formulas(note) {
                let drawable = NoteMath.latex(formula).unicodeScalars.allSatisfy(\.isASCII)
                #expect(drawable, "\(formula)")
            }
        }
    }

    /// A line wraps only at the note's spaces: "]0, 3[:" and "f(3)." move as one.
    @Test func itemsBreakOnlyAtSpaces() {
        let items = NoteLayout.items(NoteMath.pieces("em ]0, 3[: f decresce, como f(3)."))
        let texts = items.map { $0.map(\.text).joined() }
        #expect(texts == ["em", "]0, 3[:", "f", "decresce,", "como", "f(3)."])
        #expect(items[1].map(\.isMath) == [true, false])
    }

    /// Words and formulas on one baseline: a fraction opens the line, and
    /// the word beside it sits level with the formula's baseline.
    @Test func aLineSharesOneBaseline() {
        let sizes: [(width: Double, height: Double)] = [(40, 16), (60, 40), (30, 16)]
        let plan = NoteLayout.plan(sizes: sizes, width: 500, spacing: 3, lineSpacing: 4, baselines: [12, 26, 12])
        #expect(plan.lineCount == 1)
        #expect(plan.height == 26 + 14)
        let baselines = zip(plan.places, [12.0, 26, 12]).map { $0.y + $1 }
        #expect(baselines.allSatisfy { abs($0 - 26) < 1e-9 })
        #expect(plan.places[1].x == 43)
        // Two lines: the second starts below the first's deepest descent.
        let wrapped = NoteLayout.plan(sizes: sizes, width: 105, spacing: 3, lineSpacing: 4, baselines: [12, 26, 12])
        #expect(wrapped.lineCount == 2)
        #expect(wrapped.places[2].y == 40 + 4)
        #expect(wrapped.places[2].x == 0)
    }

    /// A full line set again a hair narrower, as its frame on the pixel grid
    /// is, drops its last word below the height it reported: so the flow is
    /// placed by the plan its size came from (see `FlowLayoutTests`).
    @Test func aFullLineWrapsInAHairNarrowerWidth() {
        let sizes: [(width: Double, height: Double)] = [(40.25, 16), (30.25, 16), (26.125, 16)]
        let full = 40.25 + 3 + 30.25 + 3 + 26.125
        let reported = NoteLayout.plan(sizes: sizes, width: full, spacing: 3, lineSpacing: 4)
        #expect(reported.lineCount == 1)
        #expect(reported.width == full)
        let onPixels = NoteLayout.plan(sizes: sizes, width: (full * 2).rounded(.down) / 2, spacing: 3, lineSpacing: 4)
        #expect(onPixels.lineCount == 2)
        #expect(onPixels.height > reported.height)
    }

    /// Notes that mark their maths with "$": the marks never show, and a
    /// Greek name ("\delta", or "delta" that lost its backslash) is the letter.
    private static let dollarNotes = [
        "Como $g'$ é contínua em $c$ e $g'(c) < 0$, existe uma vizinhança onde $g' < 0$.",
        "Sejam $x_1, x_2 \\in Vdelta(c)$ com $x_1 < x_2$.",
        "Sendo $\\xi \\in ]x_1,x_2[ \\subset Vdelta(c)$, tem-se $g'(\\xi) < 0$.",
    ]

    @Test func dollarMathReadsAsUnicode() {
        let plain = Self.dollarNotes.map(NoteMath.plainText)
        for text in plain {
            #expect(!text.contains("$"))
            #expect(!text.contains("delta"))
            #expect(!text.contains("\\"))
        }
        #expect(plain[0] == "Como g' é contínua em c e g'(c) < 0, existe uma vizinhança onde g' < 0.")
        #expect(plain[1].contains("x₁, x₂ ∈ V_δ(c)"))
        #expect(plain[2].contains("ξ ∈ ]x₁,x₂[ ⊂ V_δ(c)"))
        #expect(plain[2].contains("g'(ξ) < 0"))
    }

    @Test func dollarMathIsTypesetAsWritten() {
        for note in Self.dollarNotes {
            let pieces = NoteMath.pieces(note)
            #expect(pieces.contains { $0.isMath })
            #expect(pieces.allSatisfy { !$0.text.contains("$") })
            #expect(pieces.filter { $0.isMath }.allSatisfy { $0.isLatex })
        }
        let third = NoteMath.pieces(Self.dollarNotes[2]).filter(\.isMath).map(\.text)
        #expect(third.first == "\\xi \\in ]x_1,x_2[ \\subset V_{\\delta}(c),")
        #expect(NoteMath.pieces("Sejam \\(x_1 \\in V\\delta(c)\\).").filter(\.isMath).map(\.text) == ["x_1 \\in V_{\\delta}(c)."])
    }

    /// A note without "$" is read exactly as before.
    @Test func aNoteWithoutDollarsIsUnchanged() {
        let note = "f' < 0 em ]−∞, 0[ e f' > 0 em ]0, 3[: f decresce"
        #expect(NoteMath.delimited(note) == nil)
        #expect(NoteMath.plainText(note) == note)
        #expect(NoteMath.pieces(note).allSatisfy { !$0.isLatex })
    }

    @Test func unicodeReadsSetsAndGluedNeighbourhoods() {
        #expect(LatexText.unicode(#"\xi \in A \subset B"#) == "ξ ∈ A ⊂ B")
        #expect(LatexText.unicode(#"x \in V_\delta(c)"#) == "x ∈ V_δ(c)")
        #expect(LatexText.unicode(#"x \in V\delta(c)"#) == "x ∈ V_δ(c)")
        #expect(LatexText.unicode(#"\forall \varepsilon > 0"#) == "∀ ε > 0")
    }

    /// The reported size wins; the estimate only stands in for nothing.
    @Test func anItemIsPlacedAtItsOwnSize() {
        #expect(NoteLayout.placedSize(estimate: (70, 18), reported: (33, 15)) == (33, 15))
        #expect(NoteLayout.placedSize(estimate: (70, 18), reported: (0, 0)) == (70, 18))
        #expect(NoteLayout.placedSize(estimate: (70, 18), reported: (900, 20), containerWidth: 300) == (300, 20))
    }
}
