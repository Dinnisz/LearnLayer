import AppKit
import CoreText
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

@Suite @MainActor
struct QuestionDetectorTests {
    @Test func paddingStaysOffTheNextLinesTop() {
        let text = CGRect(x: 50, y: 700, width: 300, height: 12)
        let padded = text.insetBy(dx: -6, dy: -4)
        // The next label's top is 2 pt under the text: the padding shrinks to 1 pt.
        let next = CGRect(x: 50, y: 686, width: 10, height: 12)
        let trimmed = QuestionDetector.withoutNextLineSliver(padded, text: text, nextLabel: next)
        #expect(trimmed.minY == text.minY - 1)
        #expect(trimmed.maxY == padded.maxY)
        // A roomy gap, or a figure under the text, keeps the usual padding.
        let far = CGRect(x: 50, y: 650, width: 10, height: 12)
        #expect(QuestionDetector.withoutNextLineSliver(padded, text: text, nextLabel: far) == padded)
        let withFigure = CGRect(x: 44, y: 600, width: 312, height: 112)
        #expect(QuestionDetector.withoutNextLineSliver(withFigure, text: text, nextLabel: next) == withFigure)
    }

    @Test func detectsLabelsInTheExamTestPDF() throws {
        let url = try #require(Self.testPDFURL(named: "exam.pdf"))
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let labels = QuestionDetector.questions(on: page).map(\.label)
        #expect(Set(labels).isSuperset(of: ["I.1", "I.2", "I.3", "II.1", "II.2"]))
    }

    @Test func theCropKeepsAFigureEdgeUnderItsLowestLabelWhenNothingElseIsThere() throws {
        let page = try #require(Self.page("""
        1. Considere o circuito da figura e indique o valor da tensão pedida no enunciado.
        """))
        let question = try #require(QuestionDetector.questions(on: page).first)
        let text = try #require(page.selection(for: page.bounds(for: .mediaBox))).bounds(for: page)
        // The usual 4-point air under the text, plus the strip that is free of text.
        #expect(question.bounds.minY <= text.minY - 4 - 19)
    }

    @Test func detectsDecimalItemsOnAGeneratedPage() throws {
        let page = try #require(Self.page("""
        GRUPO 2
        2.1. Determine o valor de a.
        2.2. Estude o sinal de f no intervalo ]−∞, 3[.
        """))
        let labels = QuestionDetector.questions(on: page).map(\.label)
        #expect(labels.contains("2.1"))
        #expect(labels.contains("2.2"))
    }

    @Test func subPartBStopsBeforeSiblingC() throws {
        let longB = String(repeating: "texto ", count: 20)
        let longC = String(repeating: "outro ", count: 20)
        let page = try #require(Self.page("""
        1. Enunciado comum da primeira questão com dados partilhados por todas as alíneas.
        (a) Primeira alínea com texto suficientemente longo para ser reconhecida como parte.
        (b) \(longB)
        (c) \(longC)
        """))
        let questions = QuestionDetector.questions(on: page)
        let partB = try #require(questions.first { $0.label.hasSuffix("(b)") })
        #expect(!partB.text.contains("(c)"))
        #expect(!partB.text.contains("outro"))
        #expect(partB.groupText.contains("Enunciado comum"))
    }

    @Test func subPartBStopsBeforeNextQuestionNumber() throws {
        let longB = String(repeating: "linha ", count: 20)
        let page = try #require(Self.page("""
        2. Texto partilhado do grupo dois com enunciado para o modelo.
        (b) \(longB)
        3. Terceira questão que não deve entrar na alínea b.
        """))
        let questions = QuestionDetector.questions(on: page)
        let partB = try #require(questions.first { $0.label.hasSuffix("(b)") })
        #expect(!partB.text.contains("Terceira questão"))
        #expect(!partB.text.contains("3."))
        #expect(partB.groupText.contains("Texto partilhado"))
    }

    @Test func aGluedDecimalLabelIsStillItsOwnPart() throws {
        let page = try #require(Self.page("""
        GRUPO 2
        2.1. Determine o valor de a.
        2.2. Estude o sinal de f no intervalo ]−∞, 3[.
        2.3.@- 6 10, ,
        2.3.1 Isto não é um item.
        """))
        let questions = QuestionDetector.questions(on: page)
        let labels = questions.map(\.label)
        #expect(labels.contains("2.1"))
        #expect(labels.contains("2.2"))
        #expect(labels.contains("2.3"))
        // Every depth is a part of its own now, "2.3.1" included.
        #expect(labels.contains("2.3.1"))
        let part = try #require(questions.first { $0.label == "2.3" })
        #expect(part.groupLabels.contains("2.3"))
        #expect(part.group == "2")
    }

    @Test func separateNumberedQuestionsOnOnePageAreSeparateGroups() throws {
        let page = try #require(Self.page("""
        1. Calcule o valor de 2 + 3 e justifique a resposta.
        2. Resolva a equação x + 1 = 4 no conjunto dos reais.
        3. Determine a derivada da função f(x) = x².
        4. Indique o domínio da função g(x) = 1/x.
        """))
        let questions = QuestionDetector.questions(on: page)
        #expect(questions.map(\.label) == ["1", "2", "3", "4"])
        for question in questions {
            #expect(question.groupLabels == [question.label])
            let others = questions.filter { $0.label != question.label }
            for other in others { #expect(!question.groupText.contains(other.text)) }
            let session = QuestionSession(question: question, images: [])
            #expect(session.partLabels == [question.label])
        }
    }

    @Test func everyNestingLevelIsDetectedAndClickable() throws {
        let page = try #require(Self.page("""
        1. Enunciado da questão um com texto suficiente para a identificar.
        1.1. Primeira subquestão com o seu próprio enunciado e dados.
        1.2. Segunda subquestão com outro enunciado completamente distinto.
        1.2.1. Terceiro nível dentro da segunda subquestão com texto.
        1.2.2 Outro item do terceiro nível, sem ponto final no rótulo.
        1.2.2.1 Quarto nível dentro do item anterior com mais texto.
        """))
        let questions = QuestionDetector.questions(on: page)
        let labels = questions.map(\.label)
        for expected in ["1", "1.1", "1.2", "1.2.1", "1.2.2", "1.2.2.1"] { #expect(labels.contains(expected), "missing \(expected) in \(labels)") }
        for question in questions { #expect(question.group == "1") }
        // Hit-testing: the middle of each printed label finds its own question.
        for label in ["1.2.1", "1.2.2", "1.2.2.1"] {
            let question = try #require(questions.first { $0.label == label })
            let point = CGPoint(x: question.labelBounds.midX, y: question.labelBounds.midY)
            #expect(QuestionDetector.question(labelAt: point, on: page)?.label == label)
        }
        let deep = try #require(questions.first { $0.label == "1.2.1" })
        #expect(deep.text.contains("Terceiro nível"))
        #expect(!deep.text.contains("Outro item"))
        // An item that has items of its own only introduces them; the leaves are what gets solved.
        let session = QuestionSession(question: deep, images: [])
        #expect(Set(session.partLabels) == ["1.1", "1.2.1", "1.2.2.1"])
    }

    @Test func ordinalLabelsAreQuestions() throws {
        let page = try #require(Self.page("""
        1o) Um automóvel move-se com velocidade constante durante dez segundos.
        2o) Determine a aceleração do corpo sabendo que parte do repouso.
        3o) Calcule o trabalho realizado pela força resultante no percurso.
        """))
        let questions = QuestionDetector.questions(on: page)
        #expect(questions.map(\.label) == ["1", "2", "3"])
        let second = try #require(questions.first { $0.label == "2" })
        #expect(second.text.contains("aceleração"))
        #expect(!second.text.contains("automóvel"))
        let point = CGPoint(x: second.labelBounds.midX, y: second.labelBounds.midY)
        #expect(QuestionDetector.question(labelAt: point, on: page)?.label == "2")
    }

    @Test func shortFormulaPartsKeepTheirText() throws {
        let page = try #require(Self.page("""
        8. Considere as funções f e g definidas no conjunto dos números reais.
        (a) Determine o domínio da função f e justifique a resposta dada.
        (b) Estude a monotonia da função f no seu domínio e indique os extremos.
        (c) g(x)
        (d) h(x)
        """))
        let labels = QuestionDetector.questions(on: page).map(\.label)
        for part in ["8(a)", "8(b)", "8(c)", "8(d)"] { #expect(labels.contains(part), "missing \(part) in \(labels)") }
        let c = try #require(QuestionDetector.questions(on: page).first { $0.label == "8(c)" })
        #expect(c.text.contains("g(x)"))
        #expect(!c.text.contains("h(x)"))
        #expect(c.groupText.contains("Considere as funções"))
    }

    @Test func shortWordPartsOnANumberedPageAreOffered() throws {
        let page = try #require(Self.page("""
        2. Considere a função f representada graficamente no referencial.
        (a) Indique o domínio da função.
        (b) Indique o contradomínio da função.
        """))
        let labels = QuestionDetector.questions(on: page).map(\.label)
        #expect(labels.contains("2(a)") && labels.contains("2(b)"))
    }

    @Test func lowercaseRomanPartsAreSubParts() throws {
        let page = try #require(Self.page("""
        3. Considere a função f definida por ramos no conjunto dos números reais.
        (i) A função f é contínua em x = 0? Justifique a resposta dada.
        (ii) Estude a monotonia da função f no seu domínio.
        (iii) Indique os extremos relativos da função f.
        (iv) Determine o contradomínio da função f.
        """))
        let questions = QuestionDetector.questions(on: page)
        let labels = questions.map(\.label)
        for part in ["3(i)", "3(ii)", "3(iii)", "3(iv)"] { #expect(labels.contains(part), "missing \(part) in \(labels)") }
        let ii = try #require(questions.first { $0.label == "3(ii)" })
        #expect(ii.text.contains("monotonia"))
        #expect(!ii.text.contains("extremos"))
        #expect(ii.group == "3")
        #expect(ii.groupText.contains("Considere a função"))
    }

    @Test func aRomanPartOpenedAloneKeepsItsGroupsStatement() throws {
        let page = try #require(Self.page("""
        3. Considere a função f definida por ramos no conjunto dos números reais.
        (i) A função f é prolongável por continuidade em x = 0? Justifique.
        (ii) Estude a monotonia da função f no seu domínio.
        """))
        let questions = QuestionDetector.questions(on: page)
        let i = try #require(questions.first { $0.label == "3(i)" })
        let stem = try #require(i.statementBounds, "3(i) has no statement")
        #expect(i.statementPageIndex == nil)
        // The statement is the stem above (i), not the part itself.
        #expect(stem.minY > i.labelBounds.midY, "statement \(stem) reaches into (i) \(i.labelBounds)")
        #expect(page.selection(for: stem)?.string?.contains("Considere a função") == true)
        let statement = try #require(i.statement(on: page))
        #expect(statement.page == page)
        #expect(statement.pageIndex == i.pageIndex)
        // Only (i) is asked; the statement only travels with it.
        #expect(i.text.contains("prolongável") && !i.text.contains("monotonia"))
    }

    @Test func aPartOnTheNextPageKeepsTheStatementFromThePageBefore() {
        let stem = CGRect(x: 66, y: 80, width: 460, height: 90)
        let top = ExamQuestion(
            label: "3", group: "3", pageIndex: 4, labelBounds: CGRect(x: 72, y: 156, width: 12, height: 14),
            bounds: stem, text: "3. Considere a função f definida por", groupText: "3. Considere a função f definida por"
        )
        func part(_ label: String, group: String = "3") -> ExamQuestion {
            ExamQuestion(
                label: label, group: group, pageIndex: 5, labelBounds: CGRect(x: 72, y: 760, width: 20, height: 14),
                bounds: CGRect(x: 66, y: 720, width: 460, height: 60), text: label, groupText: label
            )
        }
        let carried = QuestionDetector.withCarriedStatement([part("3(i)"), part("3(ii)"), part("4", group: "4")], from: top, previousPageIndex: 4)
        #expect(carried[0].statementBounds == stem && carried[0].statementPageIndex == 4)
        #expect(carried[1].statementBounds == stem && carried[1].statementPageIndex == 4)
        // Another group's question gets nothing.
        #expect(carried[2].statementBounds == nil)

        // A part on the page before already carrying its statement hands that one on (with its page).
        var earlier = part("3(i)")
        earlier.statementBounds = stem
        earlier.statementPageIndex = 4
        let handed = QuestionDetector.withCarriedStatement([part("3(ii)")], from: earlier, previousPageIndex: 5)
        #expect(handed[0].statementBounds == stem && handed[0].statementPageIndex == 4)

        // A part's own statement on its page is kept.
        var own = part("3(iii)")
        own.statementBounds = CGRect(x: 1, y: 2, width: 3, height: 4)
        #expect(QuestionDetector.withCarriedStatement([own], from: top, previousPageIndex: 4)[0].statementPageIndex == nil)
    }

    @Test func aRomanPartsCropEndsAboveTheNextPart() throws {
        let page = try #require(Self.page("""
        3. Considere a função f definida por ramos no conjunto dos números reais.
        (i) A função f é contínua em x = 0? Justifique a resposta dada.
        (ii) Estude a monotonia da função f no seu domínio.
        (iii) Indique os extremos relativos da função f.
        (iv) Determine o contradomínio da função f.
        """))
        let questions = QuestionDetector.questions(on: page)
        let iii = try #require(questions.first { $0.label == "3(iii)" })
        let iv = try #require(questions.first { $0.label == "3(iv)" })
        #expect(iii.bounds.minY >= iv.labelBounds.maxY, "3(iii) \(iii.bounds) reaches into (iv) \(iv.labelBounds)")
        #expect(iii.bounds.contains(CGPoint(x: iii.labelBounds.midX, y: iii.labelBounds.midY)))
        #expect(!iii.text.contains("Determine"))
    }

    @Test func aPartEndsAboveTheNextLabelBelowIt() {
        let label = CGRect(x: 50, y: 700, width: 20, height: 12)
        // A figure edge or padding running 10 pt into the next line stops at that line's top.
        let reaching = CGRect(x: 44, y: 676, width: 312, height: 40)
        let next = CGRect(x: 50, y: 680, width: 20, height: 12)
        let trimmed = QuestionDetector.endingAbove(reaching, label: label, nextLabel: next)
        #expect(trimmed.minY == next.maxY)
        #expect(trimmed.maxY == reaching.maxY)
        // A next label beside this one, or already below the crop, changes nothing.
        let beside = CGRect(x: 300, y: 700, width: 20, height: 12)
        #expect(QuestionDetector.endingAbove(reaching, label: label, nextLabel: beside) == reaching)
        let below = CGRect(x: 50, y: 640, width: 20, height: 12)
        #expect(QuestionDetector.endingAbove(reaching, label: label, nextLabel: below) == reaching)
    }

    @Test func aLoneRomanLookingLabelIsNotAPart() {
        #expect(QuestionDetector.inRomanSequence(["a", "b", "i"]) == [true, true, false])
        #expect(QuestionDetector.inRomanSequence(["v"]) == [false])
        #expect(QuestionDetector.inRomanSequence(["i", "ii", "iii", "iv"]) == [true, true, true, true])
    }

    @Test func aTwoColumnPageIsReadColumnByColumn() throws {
        let left = (1...5).map { "\($0)o) Pergunta \($0) da coluna esquerda com texto próprio\nsegunda linha \($0) da esquerda" }
        let right = (6...10).map { "\($0)o) Pergunta \($0) da coluna direita com texto próprio\nsegunda linha \($0) da direita" }
        let page = try #require(Self.twoColumnPage(left: left.joined(separator: "\n"), right: right.joined(separator: "\n")))
        let questions = QuestionDetector.questions(on: page)
        let labels = Set(questions.map(\.label))
        #expect(labels.isSuperset(of: Set((1...10).map(String.init))), "\(labels)")
        let two = try #require(questions.first { $0.label == "2" })
        #expect(two.text.contains("Pergunta 2"))
        #expect(!two.text.contains("direita"))
        #expect(!two.text.contains("Pergunta 3"))
        let seven = try #require(questions.first { $0.label == "7" })
        #expect(seven.text.contains("Pergunta 7"))
        #expect(!seven.text.contains("esquerda"))
        // Hit-testing in the right column.
        let point = CGPoint(x: seven.labelBounds.midX, y: seven.labelBounds.midY)
        #expect(QuestionDetector.question(labelAt: point, on: page)?.label == "7")
    }

    private static func twoColumnPage(left: String, right: String) -> PDFPage? {
        let data = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return nil }
        context.beginPDFPage(nil)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 8
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.black, .paragraphStyle: paragraph,
        ]
        for (text, x) in [(left, 40.0), (right, 320.0)] {
            let attributed = NSAttributedString(string: text + "\n", attributes: attributes)
            let path = CGPath(rect: CGRect(x: x, y: 72, width: 235, height: 700), transform: nil)
            CTFrameDraw(CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(attributed), CFRange(), path, nil), context)
        }
        context.endPDFPage()
        context.closePDF()
        guard let document = PDFDocument(data: data as Data), let page = document.page(at: 0) else { return nil }
        retainedDocuments.append(document)
        return page
    }

    private static func testPDFURL(named name: String) -> URL? {
        let here = URL(fileURLWithPath: #filePath)
        let folder = here.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tools/TestPDFs", isDirectory: true)
        let url = folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// A figure that straddles two questions stores its labels after the next question's mark:
    /// they must not become part of that question (its picture, its text, where quotes are found).
    @Test func figureLabelOfThePreviousQuestionIsNotTheNextQuestions() throws {
        var mediaBox = CGRect(x: 0, y: 0, width: 595, height: 842)
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &mediaBox, nil))
        context.beginPDFPage(nil)
        func draw(_ text: String, x: CGFloat, y: CGFloat) {
            let attributed = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor.black])
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(attributed), context)
        }
        draw("Questão 1 – Qual é a resistência vista de a e b:", x: 72, y: 700)
        draw("A. 6,5 kΩ", x: 72, y: 670)
        draw("D. Nenhuma das respostas anteriores", x: 72, y: 640)
        draw("Questão 2 – Escolha os parâmetros do equivalente de Thévenin.", x: 72, y: 560)
        draw("A. 1,2 kΩ e 9 V", x: 72, y: 530)
        // The first question's figure, whose lowest label comes last in the text layer.
        draw("2 kΩ do circuito", x: 400, y: 640)
        context.endPDFPage()
        context.closePDF()
        let document = try #require(PDFDocument(data: data as Data))
        Self.retainedDocuments.append(document)
        let page = try #require(document.page(at: 0))
        let questions = QuestionDetector.questions(on: page)
        let second = try #require(questions.first { $0.label == "2" })
        #expect(!second.text.contains("circuito"))
        let first = try #require(questions.first { $0.label == "1" })
        // Its top is its own heading, not the figure label that sat inside the first question.
        #expect(second.bounds.maxY < first.bounds.minY + 30)
    }

    private static func page(_ text: String) -> PDFPage? {
        let data = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return nil }
        context.beginPDFPage(nil)
        let font = NSFont.systemFont(ofSize: 14)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 6
        let block = text.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
        let attributed = NSAttributedString(
            string: block,
            attributes: [.font: font, .foregroundColor: NSColor.black, .paragraphStyle: paragraph]
        )
        let path = CGPath(rect: CGRect(x: 72, y: 72, width: 451, height: 720), transform: nil)
        CTFrameDraw(CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(attributed), CFRange(), path, nil), context)
        context.endPDFPage()
        context.closePDF()
        guard let document = PDFDocument(data: data as Data), let page = document.page(at: 0) else { return nil }
        retainedDocuments.append(document)
        return page
    }

    /// Electromagnetismo e Óptica, 1.º teste modelo: every "Grupo" numbers its items from 1 again. Each item is its
    /// group's, none is dropped as a repeat, and an item carries its group's statement (the capacitors' values).
    @Test func groupsThatNumberFromOneAgainKeepEveryItemWithItsStatement() throws {
        let page = try #require(Self.page("""
        Grupo V – Corrente eléctrica (2 val.)
        Um fio de cobre de comprimento L = 5 m é percorrido por uma corrente I = 2 A.
        1. (0,75) Calcule a resistência do fio e a potência dissipada.
        2. (0,5) Calcule a densidade de corrente no interior do fio.
        Grupo VII – Condensadores e circuito RC (3 val.)
        Um condensador C1 = 6 µF é carregado a 100 V e ligado a um condensador C2 = 3 µF descarregado.
        1. (0,5) Calcule a carga e a energia iniciais armazenadas em C1.
        2. (1,0) Calcule as cargas, as tensões e a energia armazenada em cada condensador no regime estacionário.
        """))
        let questions = QuestionDetector.questions(on: page)
        let labels = questions.map(\.label)
        #expect(Set(labels).isSuperset(of: ["V.1", "V.2", "VII.1", "VII.2"]), "\(labels)")
        let two = try #require(questions.first { $0.label == "VII.2" })
        #expect(two.group == "VII")
        #expect(two.text.contains("regime estacionário"))
        #expect(!two.text.contains("densidade de corrente"))
        #expect(two.groupText.contains("C1 = 6"))
        let stem = try #require(two.statementBounds)
        let stemText = page.selection(for: stem)?.string ?? ""
        #expect(stemText.contains("condensador C1"))
        #expect(!stemText.contains("fio de cobre"))
        let first = try #require(questions.first { $0.label == "V.1" })
        #expect(first.text.contains("resistência do fio"))
    }

    @Test func groupsThatNumberOnKeepTheirLabels() throws {
        let page = try #require(Self.page("""
        GRUPO I
        1. Primeira pergunta do primeiro grupo com texto suficiente.
        2. Segunda pergunta do primeiro grupo com texto suficiente.
        GRUPO II
        3. Terceira pergunta, já no segundo grupo, com texto suficiente.
        4. Quarta pergunta do segundo grupo com texto suficiente.
        """))
        let labels = QuestionDetector.questions(on: page).map(\.label)
        #expect(labels == ["1", "2", "3", "4"], "\(labels)")
    }

    @Test func numberingRestartsWhenANumberComesBackUnderAnotherHeading() {
        #expect(QuestionDetector.numberingRestarts([("1", "I"), ("2", "I"), ("1", "II")]))
        #expect(QuestionDetector.numberingRestarts([("1", "VII"), ("2", "VII")]))
        #expect(!QuestionDetector.numberingRestarts([("1", "I"), ("2", "I"), ("3", "II")]))
        #expect(!QuestionDetector.numberingRestarts([("1", nil), ("2", nil)]))
    }

    /// pdfTeX's Type 3 fonts store «fi» as the T1 code 0x1C: «Justi\u{1C}que», «um \u{1C}o condutor».
    @Test func ligatureCodesAreSpelledOut() {
        #expect(TextNormalizer.normalize("Justi\u{1C}que todas as respostas") == "Justifique todas as respostas")
        #expect(TextNormalizer.normalize("um \u{1C}o condutor \u{1C}no") == "um fio condutor fino")
        #expect(TextNormalizer.normalize("Grupo IV \u{15} Lei de Gauss") == "Grupo IV – Lei de Gauss")
        #expect(TextNormalizer.normalize("e\u{FB03}ciente") == "eficiente".replacingOccurrences(of: "fi", with: "ffi"))
    }

    /// Eletrotecnia, problem 5: the marks table above it ("Problema | 5 a) | 5 b)") is not the problem's label, so
    /// the statement shown with a part starts at "Problema 5", not at the table.
    @Test func aMarksTableIsNotTheProblemsLabel() throws {
        let page = try #require(Self.page("""
        Problema 5 a) 5 b) 6 a) 6 b)
        Cotação 2 2 2 2
        Problema 5
        Considere o circuito da figura.
        a) Indique o número de nós, ramos e malhas elementares do circuito.
        b) Defina correntes de circulação nas malhas elementares e apresente as equações.
        """))
        let questions = QuestionDetector.questions(on: page)
        let partA = try #require(questions.first { $0.label == "5(a)" })
        let stem = try #require(partA.statementBounds)
        let stemText = page.selection(for: stem)?.string ?? ""
        #expect(stemText.contains("Considere o circuito"))
        #expect(!stemText.contains("Cotação"))
    }

    @Test func theFirstPartStartsWhereItsStatementEnds() {
        let stem = CGRect(x: 40, y: 700, width: 400, height: 30)
        let area = CGRect(x: 40, y: 600, width: 400, height: 92)
        let regions = PDFQuestionRead.modelRegions(stem: stem, area: area, figures: [])
        #expect(regions.last?.maxY == stem.minY)
        // A sibling part between them (a whole line or more) stays out.
        let far = CGRect(x: 40, y: 600, width: 400, height: 60)
        #expect(PDFQuestionRead.modelRegions(stem: stem, area: far, figures: []).last == far)
    }

    /// The real paper (pdfTeX, Type 3 fonts): page 2 has Grupos V, VI and VII, each numbered from 1, and starts
    /// with the items of Grupo IV, whose heading and statement are at the foot of page 1.
    @Test func theElectromagnetismPaperKeepsEveryGroupsItems() throws {
        let url = try #require(Self.testPDFURL(named: "teste-modelo-eo.pdf"))
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 1))
        let questions = QuestionDetector.questions(on: page)
        let labels = Set(questions.map(\.label))
        #expect(labels.isSuperset(of: ["IV.1", "IV.4", "V.1", "V.3", "VI.1", "VI.3", "VII.1", "VII.2", "VII.4"]), "\(labels.sorted())")
        let two = try #require(questions.first { $0.label == "VII.2" })
        #expect(two.text.contains("estacionário"))
        let stem = try #require(two.statementBounds)
        let stemText = page.selection(for: stem)?.string ?? ""
        #expect(stemText.contains("6 µF") || stemText.contains("6 μF"), "\(stemText)")
        // Grupo IV's items carry the statement printed on page 1.
        let gauss = try #require(questions.first { $0.label == "IV.1" })
        #expect(gauss.statementPageIndex == 0)
        let gaussStem = try #require(gauss.statementBounds)
        let gaussText = document.page(at: 0)?.selection(for: gaussStem)?.string ?? ""
        #expect(gaussText.contains("esfera condutora"), "\(gaussText)")
        // The ligatures of its fonts are words again.
        #expect(!questions.contains { $0.text.unicodeScalars.contains { $0.value < 0x20 && $0 != "\n" } })
    }

    /// PDFPage loses its document if the PDFDocument is released.
    private static var retainedDocuments: [PDFDocument] = []
}
