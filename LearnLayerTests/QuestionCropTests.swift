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

    @Test func optionsAreRecognisedAndNoisyParenthesesAreNotLabels() {
        #expect(QuestionBand.isOption("(D)"))
        #expect(QuestionBand.isOption("B. Rab = 21/13 kΩ"))
        #expect(!QuestionBand.isOption("1 kW"))
        #expect(QuestionBand.label(of: "(0) ;") == nil)
        #expect(QuestionBand.label(of: "(2) x") == "(2)")
    }

    @Test func aSpanOfMostOfThePageOrASliverIsSuspect() {
        #expect(QuestionBand.isSuspect(top: 0, bottom: 760, pageHeight: 800, lineHeight: 12))
        #expect(QuestionBand.isSuspect(top: 200, bottom: 210, pageHeight: 800, lineHeight: 12))
        #expect(!QuestionBand.isSuspect(top: 300, bottom: 360, pageHeight: 800, lineHeight: 12))
    }

    @Test func segmentFindsTheBlockAroundTheClickWithoutLabelsOrFooter() throws {
        let lines = [
            line("Título da folha", 20),
            line("Considere o circuito da figura.", 200), line("Determine a corrente I.", 216), line("A. 1 A   B. 2 A", 232),
            line("Considere agora o sinal x(t).", 330), line("Calcule a sua energia.", 346),
            line("12", 700, x: 280, width: 10),
        ]
        let block = try #require(QuestionBand.segment(lines, at: CGPoint(x: 200, y: 340), pageHeight: 800))
        #expect(block.top == 330 && block.bottom == 358)
        let first = try #require(QuestionBand.segment(lines, at: CGPoint(x: 200, y: 220), pageHeight: 800))
        #expect(first.top == 200 && first.bottom == 244)
    }

    @Test func segmentBridgesAFigureAndKeepsTheOptionsBelowIt() throws {
        let lines = [
            line("Questão 4 – Qual a tensão em R?", 200),
            line("A. 1 V", 360), line("B. 2 V", 376),
            line("Questão 5 – Outra", 450),
        ]
        let figure = CGRect(x: 80, y: 220, width: 200, height: 130)
        let block = try #require(QuestionBand.segment(lines, at: CGPoint(x: 100, y: 205), pageHeight: 800, figures: [figure]))
        #expect(block.top == 200 && block.bottom == 388)
        // Without bridging, the figure's gap would cut the options off.
        let cut = try #require(QuestionBand.segment(lines, at: CGPoint(x: 100, y: 205), pageHeight: 800))
        #expect(cut.bottom == 212)
    }

    @Test func segmentStopsAtABreakInADensePage() throws {
        // A dense page of evenly spaced lines with a break after line 3.
        var lines: [QuestionBand.Line] = (0..<50).map { line("linha \($0)", 10 + CGFloat($0) * 15) }
        lines.removeAll { $0.rect.minY > 60 && $0.rect.minY < 90 }
        let block = try #require(QuestionBand.segment(lines, at: CGPoint(x: 100, y: 30), pageHeight: 800))
        #expect(block.bottom <= 72)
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
