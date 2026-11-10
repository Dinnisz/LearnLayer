import Foundation
import Testing
@testable import LearnLayer

/// A written answer in LaTeX rows reads as words: no "text" left from
/// \text{…}, and ∞, π and exponents kept.
struct AnswerTextLayoutTests {
    private func proseLines(_ pieces: [AnswerTextLayout.Piece]) -> [String] {
        pieces.compactMap { if case .prose(let line) = $0 { line } else { nil } }
    }

    private func latexLines(_ pieces: [AnswerTextLayout.Piece]) -> [String] {
        pieces.compactMap { if case .latex(let line) = $0 { line } else { nil } }
    }

    /// "text" only as the \text command a typeset line still draws.
    private func hasTextLeftover(_ line: String) -> Bool {
        line.range(of: #"(?<!\\)text"#, options: .regularExpression) != nil
    }

    @Test func wordRowsAreWrittenOut() {
        let latex = #"\text{(i) Não}\\ \text{(iii) Mínimo local em } x=-1\text{, não monótona}\\ \text{(iv) } 0 \text{ e } +\infty"#
        let pieces = AnswerLines.clauses(latex).flatMap { AnswerTextLayout.pieces(from: $0) }
        #expect(proseLines(pieces) == ["(i) Não", "(iii) Mínimo local em x = −1, não monótona", "(iv) 0 e +∞"])
        #expect(latexLines(pieces).isEmpty)
        #expect(!pieces.contains { if case .prose(let line) = $0 { hasTextLeftover(line) } else { false } })
    }

    /// "0^2+1^2+2^2+3^2+4^2=30" has no braces or backslash; it is still maths, not a sentence.
    @Test func bareCaretIsTypeset() {
        #expect(AnswerTextLayout.pieces(from: "0^2+1^2+2^2+3^2+4^2=30").allSatisfy {
            if case .latex = $0 { return true } else { return false }
        })
    }

    @Test func exponentRowStaysTypeset() {
        let latex = #"\text{(i) Não}\\ \text{(iv) } 0 \text{ e } e^{1/2}"#
        let pieces = AnswerLines.clauses(latex).flatMap { AnswerTextLayout.pieces(from: $0) }
        #expect(proseLines(pieces) == ["(i) Não"])
        let typeset = latexLines(pieces)
        #expect(typeset.count == 1)
        #expect(typeset.first?.contains("e^{1/2}") == true)
        #expect(!typeset.contains { hasTextLeftover($0) })
    }

    @Test func doubleEscapedCommandsAreCommands() {
        // The model escaped every backslash twice: `\\text` is \text, not a line break.
        let latex = #"\\text{(i) Não}\\\\ \\text{(iv) } 0 \\text{ e } +\\infty"#
        let pieces = AnswerTextLayout.pieces(from: latex)
        #expect(proseLines(pieces) == ["(i) Não", "(iv) 0 e +∞"])
        #expect(!LatexText.unicode(#"\\text{(i) Não}"#).contains("text"))
        #expect(LatexText.unicode(#"0 \\text{ e } +\\infty"#) == "0 e +∞")
    }

    @Test func quadSeparatedPartsGetOneLineEach() {
        // Parts joined by "; \quad" instead of "\\", with ";" also inside \text{…}.
        let latex = #"\text{(i) Não;} \quad \text{(ii) Sim, } f'(x) = \frac{1-x^2}{(1+x^2)\sqrt{x^4+x^2+1}}; \quad \text{(iii) Mínimo local em } x=-1, \text{ não monótona;} \quad \text{(iv) } 0 \text{ e } e"#
        let clauses = AnswerLines.clauses(latex)
        #expect(clauses.count == 4)
        let pieces = clauses.flatMap { AnswerTextLayout.pieces(from: $0) }
        #expect(pieces.count == 4)
        #expect(pieces.first == .prose("(i) Não"))
        #expect(pieces.last == .prose("(iv) 0 e e"))
        #expect(proseLines(pieces) == ["(i) Não", "(iii) Mínimo local em x = −1, não monótona", "(iv) 0 e e"])
        let typeset = latexLines(pieces)
        #expect(typeset.count == 1)
        #expect(typeset.first?.hasPrefix(#"\text{(ii) Sim, }"#) == true)
        #expect(typeset.first?.contains(#"\frac{1-x^2}{(1+x^2)\sqrt{x^4+x^2+1}}"#) == true)
        #expect(!typeset.contains { $0.contains(#"\quad"#) })
        #expect(!proseLines(pieces).contains { hasTextLeftover($0) })
        #expect(proseLines(pieces).allSatisfy { AnswerTextLayout.isProseLine($0) })
    }

    @Test func semicolonInsideTextDoesNotSplitTypesetLine() {
        let pieces = AnswerTextLayout.pieces(from: #"\text{(a) Sim;} \ f(x) = x^2"#)
        #expect(pieces == [.latex(#"\text{(a) Sim;} \ f(x) = x^2"#)])
    }

    @Test func realLineBreaksStayLineBreaks() {
        #expect(LatexText.undoubledCommands(#"a\\ b"#) == #"a\\ b"#)
        #expect(LatexText.undoubledCommands(#"a\\\text{b}"#) == #"a\\\text{b}"#)
        #expect(LatexText.undoubledCommands(#"\\pi"#) == #"\pi"#)
    }

    @Test func signTableCellsWritePi() {
        #expect(SignTableView.readable("-pi/6") == "−π/6")
        #expect(SignTableView.readable(#"-\pi/6"#) == "−π/6")
        #expect(SignTableView.readable(#"-\\pi/6"#) == "−π/6")
        #expect(SignTableView.readable("-infty") == "−∞")
    }
}
