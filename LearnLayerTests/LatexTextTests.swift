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

    /// The renderer reads only ASCII outside its commands: θ, ½, → and ³
    /// were dropped from "sen θ = h/1,50" and "d = ½ a t²".
    @Test func symbolsBecomeTheCommandsThatDrawThem() {
        #expect(LatexText.normalized("d = ½ a t²") == #"d = \frac{1}{2} a t^{2}"#)
        #expect(LatexText.normalized("sen θ = h") == #"sen \theta  = h"#)
        #expect(LatexText.normalized("e³⁻ˣ → 1, x₁ ≤ ∞") == #"e^{3-x} \to  1, x_{1} \leq  \infty "#)
        #expect(LatexText.normalized(#"x \in ℝ"#).contains(#"\mathbb{R}"#))
        for sample in ["d = ½ a t²", "sen θ = h/1,50", "e³⁻ˣ → 1", "f′(x) ≥ 0", "x ∈ ]−1, 0[", "α + β = 90°"] {
            let drawable = LatexText.normalized(sample).unicodeScalars.allSatisfy(\.isASCII)
            #expect(drawable, "\(sample)")
        }
        #expect(LatexText.normalized(#"x\dots"#) == #"x\ldots"#)
    }

    /// 9{,}1 and 1{,}50 are decimals: no space after the comma, as TeX sets them.
    @Test func aBracedCommaIsADecimalComma() {
        #expect(LatexText.normalized(#"g\approx 9{,}1"#) == #"g\approx 9\decimalcomma 1"#)
        #expect(LatexText.normalized(#"\frac{h}{1{,}50}"#) == #"\frac{h}{1\decimalcomma 50}"#)
        #expect(LatexText.normalized("(1, 3, 0)") == "(1, 3, 0)")
        #expect(LatexText.unicode(#"20\decimalcomma 09"#) == "20,09")
    }

    /// "]−1, 0[" was set as "] − 1, 0[": the renderer takes "]" for a closing
    /// bracket and the minus after it for a subtraction.
    @Test func anIntervalOpenOnEitherSideIsOneGroup() {
        #expect(LatexText.normalized("]-1,0[") == #"\left]-1,0\right["#)
        #expect(LatexText.normalized(#"]-\infty,0]"#) == #"\left]-\infty,0\right]"#)
        #expect(LatexText.normalized(#"[0,3]\cup]4,5["#) == #"[0,3]\cup\left]4,5\right["#)
        #expect(LatexText.normalized(#"\exists c\in]-1,0[:\ f(c)=-c"#) == #"\exists c\in\left]-1,0\right[:\; f(c)=-c"#)
        #expect(LatexText.normalized("[0,3]") == "[0,3]")
        #expect(LatexText.normalized(#"\left[0,1\right]"#) == #"\left[0,1\right]"#)
        #expect(LatexText.normalized("[x]") == "[x]")
    }

    /// `\n` in `\nexists` is not a row break; it must stay one symbol before `\lim`.
    @Test func nexistsIsNotSplitBeforeLim() {
        let latex = #"\nexists \lim_{x\to3} f(x)"#
        #expect(LatexText.normalized(latex).contains(#"\nexists"#))
        let plain = LatexText.unicode(latex)
        #expect(plain.contains("∄"))
        #expect(!plain.contains("nexistslim"))
        #expect(plain.contains("lim"))
    }

    /// sen and tg are operators like \sin: "g sen θ", not "gsenθ".
    @Test func functionNamesStayOperators() {
        #expect(LatexText.normalized(#"a=g\mathrm{sen}\theta"#) == #"a=g\sen \theta"#)
        #expect(LatexText.normalized(#"\operatorname{tg}x"#) == #"\tg x"#)
        #expect(LatexText.normalized(#"\mathrm{m}"#) == #"\mathrm{m}"#)
        #expect(LatexText.unicode(#"g\sen \theta"#).contains("sen θ"))
    }

    /// "or" between solutions keeps only the operator's own spacing, written any way.
    @Test func orBetweenSolutionsIsSpacedEvenly() {
        #expect(LatexText.tightConnectives(#"x = -1 \quad \vee \quad x = 3"#) == #"x = -1 \vee x = 3"#)
        #expect(LatexText.tightConnectives(#"x=-1\ \lor\ x=3"#) == #"x=-1 \vee x=3"#)
        #expect(LatexText.tightConnectives(#"a \qquad\vee~b"#) == #"a \vee b"#)
        // A row break before it stays a row break; \veebar is another command.
        #expect(LatexText.tightConnectives(#"a \\ \vee b"#) == #"a \\ \vee b"#)
        #expect(LatexText.tightConnectives(#"p \veebar q"#) == #"p \veebar q"#)
        // The typeset line and a solution's lines both get it.
        #expect(LatexText.normalized(#"x = -1 \quad \vee \quad x = 3"#) == #"x = -1 \vee x = 3"#)
        #expect(ProblemSolution.Card(title: "", latex: #"x=1 \quad\vee\quad x=2"#).latex == #"x=1 \vee x=2"#)
    }

    /// The renderer drops "'": f'(x) is set as f^{\prime}(x), as TeX does.
    @Test func aPrimeIsASuperscriptPrime() {
        #expect(LatexText.normalized("f'(x)") == #"f^{\prime}(x)"#)
        #expect(LatexText.normalized("f''(x)") == #"f^{\prime\prime}(x)"#)
        #expect(LatexText.normalized("f′(x)") == #"f^{\prime}(x)"#)
        #expect(LatexText.normalized(#"\text{d'água}"#) == #"\text{d'água}"#)
        #expect(LatexText.normalized(#"\'e"#) == #"\'e"#)
        let answer = LatexText.normalized(#"g(0)=4-3e^{3}<0 \Rightarrow c\in]-1,0["#)
        #expect(answer.contains(#"\Rightarrow"#))
        #expect(!answer.hasSuffix("\\"))
        #expect(!LatexText.normalized(#"g(0)=4-3e^{3}<0\"#).hasSuffix("\\"))
    }

    /// Every formula the stage check draws typesets: `9{,}1` once threw
    /// inside SwiftMath, which restyles number atoms.
    @Test func everyStageFormulaTypesets() {
        #expect(MathView.typesets(#"g\approx 9{,}1"#))
        #expect(MathView.typesets(NoteMath.latex("e³ ≈ 20,09")))
        for sample in StageCheck.samples {
            for part in sample.solution.parts {
                for card in part.cards ?? [] {
                    for piece in NoteMath.pieces(card.note ?? "") where piece.isMath {
                        #expect(MathView.typesets(NoteMath.latex(piece.text)), "\(sample.name): \(piece.text)")
                    }
                    let latex = card.latex
                    guard !latex.isEmpty, !LatexText.isProse(latex), LatexText.tableRows(latex) == nil,
                          LatexText.accentedTextPieces(MathView.withAccents(latex)) == nil else { continue }
                    #expect(MathView.typesets(latex), "\(sample.name): \(latex)")
                }
            }
        }
    }
}
