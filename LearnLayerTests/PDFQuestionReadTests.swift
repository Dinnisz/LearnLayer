import AppKit
import CoreGraphics
import CoreText
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

/// ⌥-click in a viewer that shows a PDF: the question under the click comes from the file's own text and paths.
@Suite @MainActor
struct PDFQuestionReadTests {
    /// Where each line of the synthetic page sits (page points, y up).
    private struct Item { var text: String; var origin: CGPoint }

    private let items: [Item] = [
        .init(text: "MAP45 Introducao aos circuitos eletronicos", origin: CGPoint(x: 60, y: 560)),
        .init(text: "Questao 1 - O circuito da figura, visto dos terminais a e b, equivale a", origin: CGPoint(x: 40, y: 480)),
        .init(text: "uma resistencia de valor:", origin: CGPoint(x: 40, y: 466)),
        .init(text: "A. Rab = 6,5 kOhm", origin: CGPoint(x: 50, y: 448)),
        .init(text: "B. Rab = 21/13 kOhm", origin: CGPoint(x: 50, y: 432)),
        .init(text: "C. Rab = 3 kOhm", origin: CGPoint(x: 50, y: 416)),
        .init(text: "D. Nenhuma das respostas anteriores", origin: CGPoint(x: 50, y: 400)),
        .init(text: "Questao 2 - Considere o circuito da figura e escolha a resposta certa", origin: CGPoint(x: 40, y: 300)),
        .init(text: "sabendo que a fonte esta ligada ha muito tempo.", origin: CGPoint(x: 40, y: 286)),
        .init(text: "A. V = 0 V e I = 0 A", origin: CGPoint(x: 50, y: 268)),
        .init(text: "B. V = 20 V e I = 0 A", origin: CGPoint(x: 50, y: 252)),
        .init(text: "C. V = 5 V e I = 1 A", origin: CGPoint(x: 50, y: 236)),
        .init(text: "D. Nenhuma das respostas anteriores", origin: CGPoint(x: 50, y: 220)),
    ]

    private func document() throws -> PDFDocument {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 470, height: 600)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        let font = CTFontCreateWithName("Times New Roman" as CFString, 11, nil)
        for item in items {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: item.text, attributes: [.font: font]))
            context.textPosition = item.origin
            CTLineDraw(line, context)
        }
        // A circuit to the right of each question's options, with a label inside it.
        context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        context.setLineWidth(1)
        for top in [CGFloat(450), 270] {
            context.stroke(CGRect(x: 260, y: top - 60, width: 100, height: 55))
            context.move(to: CGPoint(x: 230, y: top - 30)); context.addLine(to: CGPoint(x: 260, y: top - 30)); context.strokePath()
            context.move(to: CGPoint(x: 360, y: top - 30)); context.addLine(to: CGPoint(x: 385, y: top - 30)); context.strokePath()
            context.move(to: CGPoint(x: 300, y: top - 5)); context.addLine(to: CGPoint(x: 300, y: top + 8)); context.strokePath()
            let label = CTLineCreateWithAttributedString(NSAttributedString(string: "R1", attributes: [.font: font]))
            context.textPosition = CGPoint(x: 305, y: top - 36)
            CTLineDraw(label, context)
            // The values of its parts, in a column to the right.
            for (row, value) in ["V1 = 20 V", "R2 = 75 k", "R3 = 50 k", "R4 = 50 k"].enumerated() {
                let legend = CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: [.font: font]))
                context.textPosition = CGPoint(x: 400, y: top - 4 - CGFloat(row) * 13)
                CTLineDraw(legend, context)
            }
        }
        context.endPDFPage()
        context.closePDF()
        return try #require(PDFDocument(data: data as Data))
    }

    /// The lines the Mac would have read from a picture of the page shown at `zoom`, `offset` into the screen.
    private func screenLines(zoom: CGFloat, offset: CGPoint) -> [QuestionLocator.Line] {
        items.map { item in
            let width = CGFloat(item.text.count) * 5
            return QuestionLocator.Line(
                text: item.text,
                rect: CGRect(x: offset.x + item.origin.x * zoom, y: offset.y + (600 - item.origin.y - 11) * zoom, width: width * zoom, height: 11 * zoom)
            )
        }
    }

    private func screenPoint(_ page: CGPoint, zoom: CGFloat, offset: CGPoint) -> CGPoint {
        CGPoint(x: offset.x + page.x * zoom, y: offset.y + (600 - page.y) * zoom)
    }

    @Test func clickOnQuestionOneResolvesQuestionOne() throws {
        let document = try document()
        let zoom: CGFloat = 1.4, offset = CGPoint(x: 310, y: 90)
        // On the first option of question 1, and on the very label.
        for page in [CGPoint(x: 120, y: 452), CGPoint(x: 55, y: 484)] {
            let read = try #require(PDFQuestionRead.read(
                lines: screenLines(zoom: zoom, offset: offset), at: screenPoint(page, zoom: zoom, offset: offset), in: document
            ))
            #expect(read.exam.label == "1")
            #expect(read.exam.text.contains("Questao 1"))
            #expect(!read.exam.text.contains("Questao 2"))
        }
    }

    @Test func clickOnQuestionTwoResolvesQuestionTwo() throws {
        let document = try document()
        let zoom: CGFloat = 0.9, offset = CGPoint(x: 150, y: 40)
        let read = try #require(PDFQuestionRead.read(
            lines: screenLines(zoom: zoom, offset: offset), at: screenPoint(CGPoint(x: 100, y: 240), zoom: zoom, offset: offset), in: document
        ))
        #expect(read.exam.label == "2")
        #expect(read.exam.text.contains("fonte esta ligada"))
    }

    @Test func figureIsRedrawnFromThePathsAndItsLabelStaysOutOfTheText() throws {
        let document = try document()
        let zoom: CGFloat = 1.4, offset = CGPoint(x: 310, y: 90)
        let read = try #require(PDFQuestionRead.read(
            lines: screenLines(zoom: zoom, offset: offset), at: screenPoint(CGPoint(x: 120, y: 452), zoom: zoom, offset: offset), in: document
        ))
        #expect(read.hasFigure)
        #expect(read.transcription.blocks.contains { $0.type == "figure" })
        // The words of the circuit belong to the drawing, not to the question's sentence.
        #expect(!read.exam.text.contains("R1"))
        #expect(!read.exam.text.contains("R3 = 50"))
        #expect(read.exam.text.contains("Nenhuma das respostas"))
        let typeset = try #require(RenderedQuestion.make(
            read.transcription, picture: read.picture, detected: read.figureBoxes, width: 520, pictureWidth: read.pictureWidth,
            fontSize: 18, vector: read.lookup
        ))
        #expect(typeset.vectorFigureCount == 1)
        #expect(typeset.croppedFigureCount == 0)
        // The statement comes before the options, the drawing between them.
        let blocks = read.transcription.blocks
        let figure = try #require(blocks.firstIndex { $0.type == "figure" })
        let firstOption = try #require(blocks.firstIndex { PDFQuestionRead.isOption($0.text ?? "") })
        #expect(figure < firstOption)
        // Nothing from the screen is sent or shown: the model's picture is drawn from the PDF.
        #expect(!read.modelImages.isEmpty)
    }

    /// Accents dropped, letters misread, a line cut short: the way a fast reading of a screen comes out.
    @Test func roughReadingStillPlacesThePage() throws {
        let document = try document()
        let zoom: CGFloat = 1.2, offset = CGPoint(x: 200, y: 70)
        var lines = screenLines(zoom: zoom, offset: offset)
        lines = lines.enumerated().map { index, line in
            var text = line.text.replacingOccurrences(of: "c", with: index % 2 == 0 ? "e" : "c")
            if index % 3 == 0 { text = String(text.dropLast(3)) }
            return QuestionLocator.Line(text: text, rect: line.rect)
        }
        // Chrome of the window the page is not in.
        lines.append(QuestionLocator.Line(text: "AutoFill can assist with filling in this form", rect: CGRect(x: 40, y: 20, width: 300, height: 10)))
        let read = try #require(PDFQuestionRead.read(
            lines: lines, at: screenPoint(CGPoint(x: 100, y: 240), zoom: zoom, offset: offset), in: document
        ))
        #expect(read.exam.label == "2")
    }

    /// A window picture has an alpha channel (screencapture): read as it is, its clear background is black and
    /// nothing is found. The reading flattens it on white first.
    @Test func aPictureWithAlphaIsReadOnWhite() throws {
        let width = 900, height = 160
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica" as CFString, 40, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: "Questao 1 equivalent resistance", attributes: [.font: font, .foregroundColor: CGColor(gray: 0, alpha: 1)]
        ))
        context.textPosition = CGPoint(x: 20, y: 60)
        CTLineDraw(line, context)
        let image = try #require(context.makeImage())
        let lines = QuestionLocator.readLines(QuestionLocator.opaque(image), size: CGSize(width: width, height: height), accurate: false)
        #expect(lines.contains { PDFFigureSource.fold($0.text).contains("equivalent") })
    }

    /// The window's capture is read after its file is deleted: the picture must already hold its pixels.
    @Test func aCapturedPictureSurvivesItsFileBeingDeleted() throws {
        let side = 64
        let context = try #require(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let rep = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("LearnLayer-test-\(UUID().uuidString).png")
        try #require(rep.representation(using: .png, properties: [:])).write(to: file)
        let image = try #require(ScreenGrab.decodedPicture(at: file))
        try FileManager.default.removeItem(at: file)
        let read = NSBitmapImageRep(cgImage: image)
        let pixel = try #require(read.colorAt(x: 10, y: 10)?.usingColorSpace(.deviceRGB))
        #expect(pixel.redComponent > 0.8 && pixel.greenComponent < 0.4 && pixel.alphaComponent > 0.9)
    }

    @Test func aPageNotInTheDocumentIsNotPlaced() throws {
        let document = try document()
        let other = [
            QuestionLocator.Line(text: "Completely different words on another page", rect: CGRect(x: 10, y: 10, width: 200, height: 12)),
            QuestionLocator.Line(text: "And a second unrelated sentence here", rect: CGRect(x: 10, y: 40, width: 200, height: 12)),
        ]
        #expect(PDFQuestionRead.read(lines: other, at: CGPoint(x: 50, y: 20), in: document) == nil)
    }

    @Test func clickAboveEveryQuestionIsNotAQuestion() throws {
        let document = try document()
        let zoom: CGFloat = 1, offset = CGPoint(x: 100, y: 100)
        #expect(PDFQuestionRead.read(
            lines: screenLines(zoom: zoom, offset: offset), at: screenPoint(CGPoint(x: 100, y: 560), zoom: zoom, offset: offset), in: document
        ) == nil)
    }

    @Test func subtractLeavesTheStripsAroundAHole() {
        let strips = PDFQuestionRead.subtract(CGRect(x: 40, y: 40, width: 20, height: 20), from: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(strips.count == 4)
        #expect(strips.allSatisfy { !$0.intersects(CGRect(x: 41, y: 41, width: 18, height: 18)) })
        #expect(PDFQuestionRead.subtract(CGRect(x: 200, y: 200, width: 5, height: 5), from: CGRect(x: 0, y: 0, width: 100, height: 100)).count == 1)
    }

    @Test func optionsAreRecognised() {
        #expect(PDFQuestionRead.isOption("A. Rab = 3 kΩ"))
        #expect(PDFQuestionRead.isOption("(c) 12"))
        #expect(PDFQuestionRead.isOption("B) yes"))
        #expect(!PDFQuestionRead.isOption("Questão 1 – O circuito"))
    }

    /// CDI sheet 1(d): a fraction the text layer laid line by line is read from the picture; a line of prose is not.
    @Test func aPartThatIsAFormulaOverSeveralLinesIsStacked() {
        #expect(PDFQuestionRead.isStackedFormula("d) x−1\nx2\n−1 ≤1,"))
        #expect(PDFQuestionRead.isStackedFormula("h) x2(1 + x)\n(x2 + 1)(2−x) > 0"))
        #expect(!PDFQuestionRead.isStackedFormula("c) x3 + x ≤2x2,"))
        #expect(!PDFQuestionRead.isStackedFormula("a) Indique o valor de x\nsabendo que x > 2"))
    }
}
