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

    /// Eletrotecnia, question 4: options set with fraction bars and phasor overlines, stacked under one another,
    /// with a circuit beside them. The rules are formulas, not a figure: no word of the statement or of an option
    /// is cut out, and the question is read from its picture (the text layer has the glyphs, not the layout).
    @Test func fractionBarsAndOverlinesAreFormulasNotAFigure() throws {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 470, height: 600)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        let font = CTFontCreateWithName("Times New Roman" as CFString, 11, nil)
        func text(_ string: String, _ x: CGFloat, _ y: CGFloat) {
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font])), context)
        }
        func rule(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat) { context.fill(CGRect(x: x, y: y, width: width, height: 0.5)) }
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        text("Questao 4 - Escolha a afirmacao verdadeira considerando o circuito da figura, a", 40, 520)
        text("funcionar em regime forcado sinusoidal.", 40, 506)
        // A. −Va + 1/(jωC) Ic + R Ic = 0
        text("A.  -Va +", 50, 480); rule(64, 489, 10)
        text("1", 104, 486); rule(98, 484, 22); text("jwC", 98, 474)
        text("Ic + R Ic = 0", 124, 480); rule(124, 489, 10)
        // B. Vb = R/(R + jωC) Va
        text("B.  Vb =", 50, 455); rule(64, 464, 10)
        text("R", 110, 461); rule(96, 459, 40); text("R + jwC", 96, 449)
        text("Va", 140, 455); rule(140, 464, 10)
        // C. Ic = (Va − Vb)/(jωC)
        text("C.  Ic =", 50, 430); rule(64, 439, 8)
        text("Va - Vb", 92, 436); rule(90, 434, 40); text("jwC", 100, 424)
        text("D.  Nenhuma das respostas anteriores", 50, 405)
        // The circuit, to the right.
        context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        context.setLineWidth(1)
        context.stroke(CGRect(x: 300, y: 410, width: 100, height: 70))
        context.move(to: CGPoint(x: 350, y: 410)); context.addLine(to: CGPoint(x: 350, y: 480)); context.strokePath()
        context.endPDFPage()
        context.closePDF()
        let document = try #require(PDFDocument(data: data as Data))
        let page = try #require(document.page(at: 0))
        let question = try #require(QuestionDetector.questions(on: page).first { $0.label == "4" })
        let placement = PDFFigureSource.Placement(page: page, pageUnitsPerPoint: 1, place: .identity, residual: 0, anchors: 0)
        let read = try #require(PDFQuestionRead.make(question, on: page, placement: placement))
        // Only the circuit is a figure; the options' rules are not.
        #expect(read.figureBoxes.count == 1)
        #expect(read.exam.text.contains("Escolha a afirmacao verdadeira"))
        #expect(read.exam.text.contains("regime forcado sinusoidal"))
        #expect(read.exam.text.contains("Nenhuma das respostas anteriores"))
        #expect(read.exam.text.contains("R + jwC"))
        #expect(read.textIsFlattened)
        #expect((VectorPage.of(page)?.mathRuleCount(in: question.bounds) ?? 0) >= 3)
    }

    /// A word underlined in a statement is not a formula.
    @Test func anUnderlineIsNotAMathRule() throws {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 470, height: 300)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        let font = CTFontCreateWithName("Times New Roman" as CFString, 11, nil)
        context.textPosition = CGPoint(x: 40, y: 200)
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "1. Indique o que NAO se verifica no circuito.", attributes: [.font: font])), context)
        context.textPosition = CGPoint(x: 40, y: 186)
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Justifique a resposta com calculos.", attributes: [.font: font])), context)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 92, y: 198, width: 22, height: 0.5))
        context.endPDFPage()
        context.closePDF()
        let document = try #require(PDFDocument(data: data as Data))
        let page = try #require(document.page(at: 0))
        #expect(VectorPage.of(page)?.mathRuleCount(in: CGRect(x: 0, y: 150, width: 470, height: 80)) == 0)
    }

    /// The real Eletrotecnia paper (Word): question 4 keeps its statement and options and is read from its picture;
    /// problem 5(a)'s statement starts at "Problema 5", not at the marks table above it.
    @Test func theCircuitsPaperReadsQuestionFourAndProblemFive() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Tools/TestPDFs/icse-map45.pdf")
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 1))
        let all = QuestionDetector.questions(on: page)
        let placement = PDFFigureSource.Placement(page: page, pageUnitsPerPoint: 1, place: .identity, residual: 0, anchors: 0)
        let four = try #require(all.first { $0.label == "4" })
        let read = try #require(PDFQuestionRead.make(four, on: page, placement: placement))
        #expect(read.exam.text.contains("Escolha a afirmação verdadeira"))
        #expect(read.exam.text.contains("regime forçado sinusoidal"))
        #expect(read.exam.text.contains("Nenhuma das respostas anteriores"))
        #expect(read.textIsFlattened)
        #expect(read.figureBoxes.count == 1)
        let partA = try #require(all.first { $0.label == "5(a)" })
        let stem = try #require(partA.statementBounds)
        let stemText = page.selection(for: stem)?.string ?? ""
        #expect(!stemText.contains("Cotação"))
        // Clean text stays text.
        let readA = try #require(PDFQuestionRead.make(partA, on: page, placement: placement))
        #expect(readA.textIsFlattened == false)
        // «C = 100 µF»: the Symbol-font µ and comma are drawn but lost from the text layer, so the picture is read.
        let six = try #require(all.first { $0.label == "6" || $0.label.hasPrefix("6") })
        #expect((VectorPage.of(page)?.lostCharacterCount(in: PDFQuestionRead.questionArea(of: six, among: all)) ?? 0) > 0)
        let sixA = try #require(all.first { $0.label == "6(a)" })
        let readSix = try #require(PDFQuestionRead.make(sixA, on: page, placement: placement))
        #expect(readSix.textIsFlattened == true)
    }

    /// 1.º Teste Modelo de Electromagnetismo e Óptica (LaTeX, T1-encoded Type 3 fonts with no ToUnicode map): the «fi»
    /// ligatures (code 0x1C) vanish from the text layer («por um o condutor», «superciais»), so question I.1 is read
    /// from its picture. The synthetic page, drawn with a plain font, loses nothing.
    @Test func ligaturesWithNoToUnicodeSendTheQuestionToItsPicture() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Tools/TestPDFs/teste-modelo-eo.pdf")
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let all = QuestionDetector.questions(on: page)
        guard let one = all.first(where: { $0.label == "I.1" }) else {
            Issue.record("labels: \(all.map(\.label))")
            return
        }
        let area = PDFQuestionRead.questionArea(of: one, among: all)
        #expect((VectorPage.of(page)?.lostCharacterCount(in: area) ?? 0) > 0)
        let placement = PDFFigureSource.Placement(page: page, pageUnitsPerPoint: 1, place: .identity, residual: 0, anchors: 0)
        let read = try #require(PDFQuestionRead.make(one, on: page, placement: placement))
        #expect(read.textIsFlattened == true)

        let clean = try #require(try self.document().page(at: 0))
        #expect(VectorPage.of(clean)?.lostCharacterCount(in: clean.bounds(for: .mediaBox)) == 0)
    }

    /// ICSE T60, question 4: the circuit beside its options stops at «Secção II»; the heading and the marks table under
    /// it are not labels of the drawing, so neither the figure nor the model's picture reaches them.
    @Test func questionFourStopsAtTheSectionHeading() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Tools/TestPDFs/icse-t60.pdf")
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 1))
        let heading = try #require(QuestionDetector.headingBounds(on: page).first)
        let four = try #require(QuestionDetector.questions(on: page).first { $0.label == "4" })
        let placement = PDFFigureSource.Placement(page: page, pageUnitsPerPoint: 1, place: .identity, residual: 0, anchors: 0)
        let read = try #require(PDFQuestionRead.make(four, on: page, placement: placement))
        #expect(read.hasFigure)
        #expect(!read.modelRegions.isEmpty)
        for region in read.modelRegions { #expect(region.minY >= heading.maxY) }
        let box = try #require(read.figureBoxes.first)
        let pick = try #require(read.lookup(box))
        #expect(pick.figure.region.minY >= heading.maxY)
        #expect(!pick.figure.labels.contains { $0.text.contains("Sec") || $0.rect.maxY < heading.minY })
    }
}
