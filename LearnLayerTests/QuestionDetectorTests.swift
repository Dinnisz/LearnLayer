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

    /// PDFPage loses its document if the PDFDocument is released.
    private static var retainedDocuments: [PDFDocument] = []
}
