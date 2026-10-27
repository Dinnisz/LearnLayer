import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// Each tapped exam question is cropped alone: not its neighbours, not the exam's header, not the footer.
struct QuestionCropTests {
    private func line(_ text: String, _ y: CGFloat, x: CGFloat = 60, width: CGFloat = 400) -> QuestionBand.Line {
        .init(text: text, rect: CGRect(x: x, y: y, width: width, height: 12))
    }

    /// Header, answer table, three questions with option lines, then the page number.
    private var page: [QuestionBand.Line] {
        [
            line("MAP45", 20), line("Duração: 0:45", 50), line("Número: Nome:", 80), line("Secção I", 110),
            line("Questão 1 2 3 4", 150),
            line("Questão 1 – O circuito da figura", 200), line("A. R = 6,5 kΩ", 220), line("D. Nenhuma", 240),
            line("Questão 2 – Considere o circuito", 300), line("A. RTh = 1,2 kΩ", 320), line("D. Nenhuma", 340),
            line("Questão 3 – Escolha a afirmação", 400), line("A. V5 = 0 V", 420), line("D. Nenhuma", 440),
            line("1", 700, x: 280, width: 8),
        ]
    }

    @Test func aTapInsideAQuestionSelectsOnlyThatQuestion() throws {
        let lines = page
        let band = try #require(QuestionBand.select(lines, at: CGPoint(x: 200, y: 322)))
        #expect(band.label == "Questão 2")
        #expect(band.text.contains("Considere") && band.text.contains("RTh"))
        #expect(!band.text.contains("Questão 1") && !band.text.contains("Questão 3"))
        #expect(!band.text.contains("Duração"))
    }

    @Test func theLastQuestionStopsBeforeThePageNumber() throws {
        let band = try #require(QuestionBand.select(page, at: CGPoint(x: 200, y: 425)))
        #expect(band.label == "Questão 3")
        #expect(band.text.hasSuffix("D. Nenhuma"))
        #expect(band.frame.maxY < 700)
    }

    @Test func theHeaderIsNotAQuestion() {
        #expect(QuestionBand.select(page, at: CGPoint(x: 200, y: 52)) == nil)
    }

    @Test func anAnswerTableRowIsNotAQuestionLabel() {
        #expect(QuestionBand.label(of: "Questão 1 2 3 4") == nil)
        #expect(QuestionBand.label(of: "Questão 1 – O circuito") == "Questão 1")
        #expect(QuestionBand.label(of: "Resposta") == nil)
    }

    @Test func textReadAsOneBlockForThePageIsCutToTheQuestion() {
        let whole = """
        MAP45
        Duração: 0:45
        Secção I
        Questão 1 2 3 4
        Cotação 2 3 2 3
        Questão 1 – O circuito da figura
        A. R = 6,5 kΩ
        Questão 2 – Considere o circuito
        A. RTh = 1,2 kΩ
        Questão 3 – Escolha a afirmação
        A. V5 = 0 V
        """
        var read = ScreenQuestion(text: whole, frame: .zero, appName: "Preview", bundleID: nil, hasImage: false, method: "block")
        read.focus = whole
        let region = QuestionRegion(frame: .zero, label: "Questão 2", hasFigure: true, text: "", picture: nil)
        let cut = read.trimmed(to: region)
        #expect(cut.text.hasPrefix("Questão 2"))
        #expect(cut.text.contains("RTh") && !cut.text.contains("Questão 3") && !cut.text.contains("Duração"))

        let first = read.trimmed(to: QuestionRegion(frame: .zero, label: "Questão 1", hasFigure: true, text: "", picture: nil))
        #expect(first.text.hasPrefix("Questão 1 – O circuito") && !first.text.contains("Cotação"))
    }
}
