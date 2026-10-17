import AppKit
import CoreText
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

@Suite @MainActor
struct QuestionPagesTests {
    @Test func aDecimalGroupDoesNotSendThePreviousPageAgain() throws {
        let document = try #require(Self.document([
            "2.1. Determine o valor de a.\n2.2. Estude o sinal de f.",
            "2.3. Mostre que h tem um zero no intervalo.",
        ]))
        let page = try #require(document.page(at: 1))
        let question = try #require(QuestionDetector.questions(on: page).first { $0.label == "2.3" })
        #expect(question.startsOnPreviousPage)
        let sent = QuestionPages.pages(for: question, on: page)
        #expect(sent.count == 1)
        #expect(document.index(for: sent[0]) == 1)
    }

    @Test func aNamedFigureStillSendsItsPage() throws {
        let document = try #require(Self.document([
            "Figura 1 – o esquema\nUm circuito simples.",
            "2.1. Observe a Figura 1 e calcule a corrente.",
        ]))
        let page = try #require(document.page(at: 1))
        let question = try #require(QuestionDetector.questions(on: page).first { $0.label == "2.1" })
        let sent = QuestionPages.pages(for: question, on: page)
        #expect(sent.count == 2)
        #expect(sent.contains { document.index(for: $0) == 0 })
    }

    @Test func aReadingPartKeepsThePreviousPage() throws {
        let document = try #require(Self.document([
            "I.1) Primeira pergunta sobre o texto.",
            "I.2) Segunda pergunta sobre o mesmo texto.",
        ]))
        let page = try #require(document.page(at: 1))
        let question = try #require(QuestionDetector.questions(on: page).first { $0.label == "I.2" })
        #expect(question.startsOnPreviousPage)
        let sent = QuestionPages.pages(for: question, on: page)
        #expect(sent.count == 2)
    }

    private static func document(_ pages: [String]) -> PDFDocument? {
        let data = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return nil }
        let font = NSFont.systemFont(ofSize: 14)
        for page in pages {
            context.beginPDFPage(nil)
            var top: CGFloat = 770
            for line in page.components(separatedBy: "\n") {
                let attributed = NSAttributedString(string: line, attributes: [.font: font, .foregroundColor: NSColor.black])
                let framesetter = CTFramesetterCreateWithAttributedString(attributed)
                let rect = CGRect(x: 72, y: top - 22, width: 451, height: 20)
                CTFrameDraw(CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: rect, transform: nil), nil), context)
                top -= 28
            }
            context.endPDFPage()
        }
        context.closePDF()
        guard let document = PDFDocument(data: data as Data) else { return nil }
        retained.append(document)
        return document
    }

    private static var retained: [PDFDocument] = []
}
