import AppKit
import CoreGraphics
import CoreText
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

/// ⌥-click on a part ("(ii)") of a question whose statement and display formula sit above its first part:
/// the part is shown, read and solved with that statement.
@Suite @MainActor
struct PartStemReadTests {
    private struct Item { var text: String; var origin: CGPoint }

    /// teste1a CDI-I, question 3: a stem, a piecewise formula on lines of its own, then (i)…(iii).
    private let items: [Item] = [
        .init(text: "2. Usando o principio de inducao matematica, demonstre a seguinte afirmacao:", origin: CGPoint(x: 40, y: 560)),
        .init(text: "n(n + 1) / 4 , n e N.", origin: CGPoint(x: 160, y: 540)),
        .init(text: "3. Considere a funcao f : R \\ {0} -> R definida por", origin: CGPoint(x: 40, y: 500)),
        .init(text: "arcsen x", origin: CGPoint(x: 150, y: 478)),
        .init(text: "1+x2 , se x < 0,", origin: CGPoint(x: 175, y: 470)),
        .init(text: "f (x) =", origin: CGPoint(x: 90, y: 462)),
        .init(text: "1", origin: CGPoint(x: 200, y: 452)),
        .init(text: "(cosh x)", origin: CGPoint(x: 150, y: 446)),
        .init(text: "x , se x > 0.", origin: CGPoint(x: 200, y: 440)),
        .init(text: "(i) A funcao f e prolongavel por continuidade a x = 0? Justifique.", origin: CGPoint(x: 50, y: 410)),
        .init(text: "(ii) A funcao f e diferenciavel em R \\ {0}? Justifique. Determine a funcao derivada", origin: CGPoint(x: 50, y: 390)),
        .init(text: "f' de f em x < 0.", origin: CGPoint(x: 70, y: 376)),
        .init(text: "(iii) Averigue a existencia de extremos locais de f em x < 0. Justifique.", origin: CGPoint(x: 50, y: 356)),
        .init(text: "4. Sejam a, b em R, a < b e g uma funcao diferenciavel em ]a, b[.", origin: CGPoint(x: 40, y: 320)),
    ]

    private func document() throws -> PDFDocument {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 520, height: 600)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        let font = CTFontCreateWithName("Times New Roman" as CFString, 11, nil)
        for item in items {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: item.text, attributes: [.font: font]))
            context.textPosition = item.origin
            CTLineDraw(line, context)
        }
        context.endPDFPage()
        context.closePDF()
        return try #require(PDFDocument(data: data as Data))
    }

    private func screenLines(zoom: CGFloat, offset: CGPoint) -> [QuestionLocator.Line] {
        items.map { item in
            let width = CGFloat(item.text.count) * 5
            return QuestionLocator.Line(
                text: item.text,
                rect: CGRect(x: offset.x + item.origin.x * zoom, y: offset.y + (600 - item.origin.y - 11) * zoom, width: width * zoom, height: 11 * zoom)
            )
        }
    }

    private func read(at page: CGPoint) throws -> PDFQuestionRead {
        let document = try document()
        let zoom: CGFloat = 1.2, offset = CGPoint(x: 200, y: 60)
        let point = CGPoint(x: offset.x + page.x * zoom, y: offset.y + (600 - page.y) * zoom)
        return try #require(PDFQuestionRead.read(lines: screenLines(zoom: zoom, offset: offset), at: point, in: document))
    }

    @Test func aClickedPartCarriesTheStemAndItsDisplayFormula() throws {
        let read = try read(at: CGPoint(x: 120, y: 393))
        #expect(read.exam.label == "3(ii)")
        let text = read.exam.text
        // The statement and the formula above the first part, then the part; never its siblings.
        #expect(text.hasPrefix("3. Considere a funcao f"))
        #expect(text.contains("(cosh x)"))
        #expect(text.contains("arcsen x"))
        #expect(text.contains("(ii) A funcao f e diferenciavel"))
        #expect(!text.contains("(i) A funcao"))
        #expect(!text.contains("(iii)"))
        #expect(!text.contains("4. Sejam"))
        let stem = try #require(text.range(of: "Considere"))
        let part = try #require(text.range(of: "(ii)"))
        #expect(stem.lowerBound < part.lowerBound)
        // Shown typeset in the same order.
        let shown = read.transcription.blocks.compactMap(\.text).joined(separator: "\n")
        #expect(shown.hasPrefix("3. Considere"))
        #expect(shown.contains("(ii) A funcao"))
        // The solver gets the whole group, stem included.
        #expect(read.exam.groupText.contains("Considere a funcao"))
        #expect(read.exam.groupText.contains("(cosh x)"))
    }

    @Test func theFlattenedFormulaIsReadFromTheStemAndPartPictures() throws {
        let read = try read(at: CGPoint(x: 120, y: 393))
        // «(cosh x) x» is a formula whose layout the text lost: the model reads the pictures, stem first.
        #expect(read.textIsFlattened)
        #expect(read.modelImages.count == 2)
    }

    /// The words the page prints in a region the model's picture is drawn from.
    private func printed(in read: PDFQuestionRead) -> [String] {
        read.modelRegions.map { read.page.selection(for: $0)?.string ?? "" }
    }

    @Test func thePartsPicturesHoldTheStemAndThePartOnly() throws {
        let read = try read(at: CGPoint(x: 120, y: 393))
        let seen = printed(in: read)
        #expect(seen.count == 2)
        #expect(seen[0].contains("3. Considere"))
        #expect(seen[0].contains("(cosh x)"))
        #expect(seen[1].contains("(ii) A funcao"))
        #expect(seen[1].contains("f' de f em x < 0."))
        let all = seen.joined(separator: "\n")
        #expect(!all.contains("(i) A funcao"))
        #expect(!all.contains("(iii)"))
        #expect(!all.contains("4. Sejam"))
    }

    @Test func aQuestionsPictureStopsBeforeTheNextQuestion() throws {
        // Kept alive: a page holds its document weakly, and the detector reads nothing from a page without one.
        let document = try document()
        let page = try #require(document.page(at: 0))
        let all = QuestionDetector.questions(on: page)
        let two = try #require(all.first { $0.label == "2" })
        let regions = PDFQuestionRead.modelRegions(stem: nil, area: PDFQuestionRead.questionArea(of: two, among: all), figures: [])
        #expect(regions.count == 1)
        let seen = regions.map { page.selection(for: $0)?.string ?? "" }.joined(separator: "\n")
        #expect(seen.contains("2. Usando"))
        #expect(seen.contains("n(n + 1)"))
        #expect(!seen.contains("Considere"))
    }

    @Test func aGridPartKeepsItsWholeLineWhenTheLabelUnderItIsStretchedUp() {
        // FichaCDI-I Cap3, 6(e)/(f)/(g): «(g) ln(arccos(1/√x))» has a tall bracket, so PDFKit's box for «(g)» reaches
        // up to 678.9, into the line of «(f) (e^{2x} + arcsen(2x))^8» whose own box starts at 676.9.
        func part(_ label: String, _ labelBox: CGRect) -> ExamQuestion {
            ExamQuestion(
                label: "6(\(label))", group: "6", pageIndex: 1, labelBounds: labelBox,
                bounds: CGRect(x: labelBox.minX - 6, y: labelBox.minY - 2, width: 120, height: labelBox.height + 4),
                text: "(\(label))", groupText: ""
            )
        }
        let all = [
            part("e", CGRect(x: 254.7, y: 694.4, width: 13.3, height: 11.6)),
            part("f", CGRect(x: 255.4, y: 676.9, width: 23.1, height: 13.8)),
            part("g", CGRect(x: 254.1, y: 660.7, width: 13.9, height: 18.2)),
        ]
        let area = PDFQuestionRead.questionArea(of: all[1], among: all)
        // The whole line of (f), down to the bottom of its own label…
        #expect(area.minY <= 676.9)
        #expect(area.maxY >= 690.7)
        // …and not the line of (g), whose glyphs end near 672.
        #expect(area.minY > 672)
    }

    @Test func theModelsPicturesHaveNoMarginAboveOrBelow() throws {
        let read = try read(at: CGPoint(x: 120, y: 393))
        #expect(read.modelImages.count == read.modelRegions.count)
        for (data, region) in zip(read.modelImages, read.modelRegions) {
            let image = try #require(NSBitmapImageRep(data: data))
            // Drawn at 2 pixels a point: the picture is the region exactly, not the page's strip across (a grid's
            // part beside it in the other column is not the model's to read).
            #expect(abs(image.pixelsHigh - Int(region.height * 2)) <= 1)
            #expect(abs(image.pixelsWide - Int(region.width * 2)) <= 1)
        }
    }

    @Test func aFlattenedQuestionHasThePageCropAsItsStandIn() throws {
        let read = try read(at: CGPoint(x: 120, y: 393))
        // Shown in place of «(cosh x) x» until the model's LaTeX arrives: the page's shown area, stem included.
        let crop = try #require(read.crop.flatMap(NSImage.init(data:)))
        let area = read.screenFrame
        #expect(abs(crop.size.width / crop.size.height - area.width / area.height) < 0.05)
    }

    @Test func theCropIsTheStemWithThePartUnderItAndNotTheSiblingsBetween() throws {
        let read = try read(at: CGPoint(x: 120, y: 393))
        let regions = read.modelRegions
        #expect(regions.count == 2)
        // The crop is the model's two pictures stacked: as tall as both, shorter than the page from stem to part, (i) and all.
        let stacked = PDFQuestionRead.stackedArea(of: regions)
        #expect(abs(stacked.height - (regions[0].height + regions[1].height)) < 0.01)
        #expect(regions[0].union(regions[1]).height > stacked.height + 10)
        #expect(abs(read.screenFrame.height - stacked.height * 1.2) < 1)
        #expect(abs(read.screenFrame.width - stacked.width * 1.2) < 1)
        let bitmap = try #require(read.crop.flatMap(NSBitmapImageRep.init(data:)))
        let scale = min(3, 2400 / max(stacked.width, stacked.height))
        #expect(abs(bitmap.pixelsHigh - Int(stacked.height * scale)) <= 1)
        // What it shows: the statement and (ii), never (i), which the page prints between them.
        let seen = ScreenText.recognize(in: bitmap)
        #expect(seen.contains("Considere"))
        #expect(seen.contains("diferenci"))
        #expect(!seen.contains("prolong"))
        #expect(!seen.contains("Averigue"))
        // The fast reading must carry this part's label.
        #expect(QuestionTranscription.part(ofLabel: read.exam.label, group: read.exam.group) == "ii")
    }

    @Test func theOtherFlattenedPartsOfThePageAreReadAheadAsAClickWouldSendThem() throws {
        // Kept alive: a page holds its document weakly.
        let document = try document()
        let zoom: CGFloat = 1.2, offset = CGPoint(x: 200, y: 60)
        func click(_ page: CGPoint) throws -> PDFQuestionRead {
            let point = CGPoint(x: offset.x + page.x * zoom, y: offset.y + (600 - page.y) * zoom)
            return try #require(PDFQuestionRead.read(lines: screenLines(zoom: zoom, offset: offset), at: point, in: document))
        }
        let two = try click(CGPoint(x: 120, y: 393))
        let ahead = PDFQuestionRead.flattenedModelImages(onPageOf: two)
        #expect(!ahead.isEmpty)
        #expect(!ahead.contains(two.modelImages))
        #expect(ahead.allSatisfy { !$0.isEmpty })
        // A later click on (iii) sends exactly one of those, so it finds the reading made ahead (same cache key).
        let three = try click(CGPoint(x: 120, y: 359))
        #expect(three.exam.label == "3(iii)")
        #expect(ahead.contains(three.modelImages))
        // A question whose text kept its layout is never read ahead.
        let four = try click(CGPoint(x: 60, y: 323))
        #expect(!four.textIsFlattened)
    }

    @Test func plainTextHasNoCrop() throws {
        let plain = try read(at: CGPoint(x: 60, y: 323))
        #expect(!plain.textIsFlattened)
        #expect(plain.crop == nil)
    }

    @Test func theLiftedQuestionCoversTheStem() throws {
        let read = try read(at: CGPoint(x: 120, y: 393))
        // The part's own area is `exam.bounds` (page points); on screen (zoom 1.2) the question reaches up to the stem.
        let partOnly = read.exam.bounds
        #expect(read.screenFrame.height > partOnly.height * 1.2 * 2)
    }

    @Test func aQuestionWithoutPartsHasNoStem() throws {
        let read = try read(at: CGPoint(x: 160, y: 543))
        #expect(read.exam.label == "2")
        #expect(read.exam.text.hasPrefix("2. Usando"))
        #expect(!read.exam.text.contains("Considere"))
    }
}
