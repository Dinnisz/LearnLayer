import AppKit
import CoreText
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

@Suite @MainActor
struct QuestionDetectorTests {
    @Test func detectsLabelsInTheExamTestPDF() throws {
        let url = try #require(Self.testPDFURL(named: "exam.pdf"))
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let labels = QuestionDetector.questions(on: page).map(\.label)
        #expect(Set(labels).isSuperset(of: ["I.1", "I.2", "I.3", "II.1", "II.2"]))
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
        #expect(!labels.contains("2.3.1"))
        let part = try #require(questions.first { $0.label == "2.3" })
        #expect(part.groupLabels.contains("2.3"))
        #expect(part.group == "2")
    }

    private static func testPDFURL(named name: String) -> URL? {
        let here = URL(fileURLWithPath: #filePath)
        let folder = here.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tools/TestPDFs", isDirectory: true)
        let url = folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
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
