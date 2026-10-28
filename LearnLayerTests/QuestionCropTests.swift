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

    // MARK: Numbered parts (2.1, 2.2)

    /// A national exam's question 2 with a shared function and two parts, then question 3.
    private var parts: [QuestionBand.Line] {
        [
            line("1. Qual é o limite da sucessão", 40, x: 60), line("(A) e + 3 (B) 3e (C) e3", 90, x: 90),
            line("2. Seja g a função, de domínio ]-∞, π], definida por", 160, x: 60),
            line("g(x) = sen x se x < 0", 200, x: 200), line("Resolva os itens 2.1. e 2.2. sem recorrer à calculadora.", 260, x: 90),
            line("★ 2.1. Averigue se a função g é contínua em x = 0.", 330, x: 80),
            line("★ 2.2. Estude, no intervalo ]0, π], a função g quanto à monotonia", 400, x: 80),
            line("relativos.", 418, x: 110),
            line("3. Considere o número complexo", 480, x: 60),
        ]
    }

    @Test func aTapInsidePartTwoPointOneGivesThatPartAloneWithTheSharedStem() throws {
        let band = try #require(QuestionBand.select(parts, at: CGPoint(x: 300, y: 335)))
        #expect(band.part == "2.1" && band.label == "2.")
        #expect(band.text.contains("Averigue") && !band.text.contains("Estude") && !band.text.contains("Seja g"))
        #expect(band.stemText.contains("Seja g") && band.stemText.contains("g(x)") && !band.stemText.contains("Averigue"))
        #expect(band.end == 400)
    }

    @Test func theLastPartStopsAtTheNextQuestionAndKeepsItsContinuationLine() throws {
        let band = try #require(QuestionBand.select(parts, at: CGPoint(x: 300, y: 405)))
        #expect(band.part == "2.2")
        #expect(band.text.contains("Estude") && band.text.contains("relativos.") && !band.text.contains("Averigue") && !band.text.contains("Considere"))
        #expect(band.stemText.contains("Seja g"))
    }

    @Test func aTapOnTheStatementGivesTheStatementWithoutThePartsAfterIt() throws {
        let band = try #require(QuestionBand.select(parts, at: CGPoint(x: 300, y: 205)))
        #expect(band.part == nil && band.label == "2.")
        #expect(band.text.contains("Seja g") && band.text.contains("Resolva os itens"))
        #expect(!band.text.contains("Averigue") && !band.text.contains("Estude"))
    }

    @Test func aMeasureIsNotAPartButARealPartNeedsItsClosingDot() {
        #expect(QuestionBand.partLabel(of: "2.5 m de comprimento", in: 2) == nil)
        #expect(QuestionBand.partLabel(of: "2.1. Averigue", in: 2) == "2.1")
        #expect(QuestionBand.partLabel(of: "★ 2.2) Estude", in: 2) == "2.2")
        #expect(QuestionBand.partLabel(of: "3.1. Outra", in: 2) == nil)
        #expect(QuestionBand.partLabel(of: "5.(AE2018)", in: 5) == "5.(AE2018)")
    }

    @Test func twoAlternativeItemsAreCroppedApartUnderTheirIntroduction() throws {
        let lines = [
            line("5.", 40, x: 60), line("Os dois itens que se apresentam a seguir são itens em alternativa.", 70, x: 90),
            line("5.(AE2018)", 140, x: 70), line("Qual das expressões é termo geral de uma sucessão monótona?", 170, x: 100),
            line("5.(AE2023)", 260, x: 70), line("Qual das expressões é termo geral de uma progressão geométrica?", 290, x: 100),
        ]
        let second = try #require(QuestionBand.select(lines, at: CGPoint(x: 200, y: 295)))
        #expect(second.part == "5.(AE2023)")
        #expect(second.text.contains("progressão") && !second.text.contains("monótona"))
        #expect(second.stemText.contains("alternativa"))
    }

    @Test func aPartThenAnOutdentedQuestionEndsAtTheQuestion() throws {
        // A page that continues question 2 (its label is on the page before): 2.3, then "3." with parts.
        let lines = [
            line("2.3. A existência de espaços verdes apresenta vantagens como", 60, x: 100), line("(A) a redução da radiação", 100, x: 130),
            line("3. Na Figura 3, estão representados os fluxos", 234, x: 78),
            line("3.1. Os três centros urbanos são", 860, x: 99), line("3.2. As cidades médias", 960, x: 99),
        ]
        let band = try #require(QuestionBand.select(lines, at: CGPoint(x: 200, y: 66)))
        #expect(band.label == "2.3")
        #expect(band.end == 234)
        #expect(!band.text.contains("Figura 3"))
    }

    @Test func aPageWithOnlyPartsTreatsEachPartAsTheQuestionAndItsTableCellsAreNotLabels() throws {
        let lines = [
            line("1.3. O nosso organismo contém outros elementos químicos", 60, x: 90),
            line("(A) 2,5 × 10⁻³ %", 100, x: 120),
            line("1.4. Associe cada isótopo da Coluna I à Coluna II", 200, x: 90),
            line("(1) Isótopo mais abundante na natureza.", 300, x: 335), line("(2) Isótopo com 9 neutrões.", 330, x: 335),
            line("(3) Isótopo de carga nuclear +17.", 360, x: 335),
        ]
        let inTable = try #require(QuestionBand.select(lines, at: CGPoint(x: 400, y: 335)))
        #expect(inTable.label == "1.4" && inTable.text.contains("Associe") && inTable.text.contains("(3) Isótopo"))
        let first = try #require(QuestionBand.select(lines, at: CGPoint(x: 200, y: 65)))
        #expect(first.label == "1.3" && !first.text.contains("Associe"))
    }

    @Test func textReadThroughAccessibilityIsCutToTheTappedPartWithItsStatement() {
        let whole = """
        2. Seja g a função definida por g(x) = sen x
        Resolva os itens 2.1. e 2.2. sem calculadora.
        2.1. Averigue se g é contínua em x = 0.
        2.2. Estude, no intervalo ]0, π], a função g.
        3. Considere o número complexo
        """
        let one = ScreenQuestion.keepingPart("2.1", of: whole)
        #expect(one.hasPrefix("2. Seja g") && one.contains("Averigue") && !one.contains("Estude") && !one.contains("Considere"))
        let two = ScreenQuestion.keepingPart("2.2", of: whole)
        #expect(two.contains("Seja g") && two.contains("Estude") && !two.contains("Averigue"))
    }
}
