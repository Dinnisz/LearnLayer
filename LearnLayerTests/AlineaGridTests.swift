import AppKit
import CoreGraphics
import CoreText
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

/// A sheet of exercises whose parts a)–q) are set in two columns under one statement (CDI sheet 1, «Resolva as
/// seguintes equações e inequações:»): every part is found, read alone with the statement, and a ⌥-click anywhere
/// on a part's row picks that part.
@Suite @MainActor
struct AlineaGridTests {
    private struct Item { var text: String; var origin: CGPoint }

    private static let left = ["a) 4 < x2 ≤ 9", "b) x2 ≤ 2 − x4,", "c) x3 + x ≤ 2x2,", "d) x − 1 ≤ 1,", "e) x < 1/x,",
                               "f) √1 − x = x − 1", "g)3 √x − 1 = √x − 1,", "h) x2(1 + x) > 0"]
    private static let right = ["i)3 √x2 + 2x > 2,", "j) ex3 < 1,", "k) e−2x − 2e−x ≤ −1,", "l) ln x ≥ 0,", "m) ln x + ln x2 < 4,",
                                "n) x < |x|,", "o) |x| ≤ |x − 2|,", "p) 1 < |x − 2| < 3", "q) x4 − 16 ≤ 0,"]

    private let items: [Item] = {
        var items = [Item(text: "1. Resolva as seguintes equações e inequações:", origin: CGPoint(x: 40, y: 460))]
        for (index, text) in left.enumerated() { items.append(Item(text: text, origin: CGPoint(x: 55, y: 430 - CGFloat(index) * 20))) }
        for (index, text) in right.enumerated() { items.append(Item(text: text, origin: CGPoint(x: 270, y: 430 - CGFloat(index) * 20))) }
        items.append(Item(text: "2. Escreva cada um dos seguintes conjuntos como intervalo ou reunião de intervalos:", origin: CGPoint(x: 40, y: 220)))
        items.append(Item(text: "a) {x ∈ R : |3x − 4| ≥ x2},", origin: CGPoint(x: 55, y: 195)))
        return items
    }()

    private func document() throws -> PDFDocument {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 520, height: 500)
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

    private static let letters = "abcdefghijklmnopq".map(String.init)

    @Test func everyPartOfBothColumnsIsFoundWithTheStatement() throws {
        let document = try document()
        let page = try #require(document.page(at: 0))
        let labels = QuestionDetector.questions(on: page).map(\.label)
        for letter in Self.letters { #expect(labels.contains("1(\(letter))"), "1(\(letter)) missing from \(labels)") }
        // The second question's own part is its own, not a part of 1.
        #expect(labels.contains("2(a)"))
        let i = try #require(QuestionDetector.questions(on: page).first { $0.label == "1(i)" })
        #expect(i.group == "1")
    }

    @Test func aLetterPastHIsAPartOnlyInsideARunOfLetters() {
        // i) after h) is the ninth letter; j) … q) follow on; a lone k) is not a part.
        let run = Self.letters
        #expect(QuestionDetector.inLetterSequence(run, glued: run.map { _ in false }).allSatisfy { $0 })
        #expect(QuestionDetector.inLetterSequence(["a", "k"], glued: [false, false]) == [true, false])
        // A label glued to its formula («g)3 √x») counts only after the letter before it.
        #expect(QuestionDetector.inLetterSequence(["f", "g"], glued: [false, true]) == [true, true])
        #expect(QuestionDetector.inLetterSequence(["g"], glued: [true]) == [false])
        // Roman numbers stay roman: (i), (ii), (iii) with no h) before them.
        #expect(QuestionDetector.inRomanSequence(["i", "ii", "iii"]) == [true, true, true])
        // v) after u) and x) after w) are letters.
        #expect(QuestionDetector.inRomanSequence(["u", "v"]) == [true, true])
        #expect(QuestionDetector.inRomanSequence(["w", "x"]) == [true, true])
    }

    @Test func aClickAnywhereOnAPartsRowPicksThatPart() throws {
        let document = try document()
        let page = try #require(document.page(at: 0))
        let all = QuestionDetector.questions(on: page)
        for letter in Self.letters {
            let part = try #require(all.first { $0.label == "1(\(letter))" })
            let label = part.labelBounds
            let line = try #require(PDFQuestionRead.pageLines(on: page).first { $0.contains(CGPoint(x: label.midX, y: label.midY)) })
            let points = [
                CGPoint(x: label.minX + 1, y: label.midY),
                CGPoint(x: (label.maxX + line.maxX) / 2, y: label.midY),
                CGPoint(x: line.maxX + 6, y: label.midY),
            ]
            for point in points {
                #expect(PDFQuestionRead.question(at: point, on: page)?.label == part.label, "1(\(letter)) at \(point)")
            }
        }
    }

    @Test func theGapBetweenTheColumnsGoesToTheNearerPart() throws {
        let document = try document()
        let page = try #require(document.page(at: 0))
        let all = QuestionDetector.questions(on: page)
        let a = try #require(all.first { $0.label == "1(a)" }), i = try #require(all.first { $0.label == "1(i)" })
        let aLine = try #require(PDFQuestionRead.pageLines(on: page).first { $0.contains(CGPoint(x: a.labelBounds.midX, y: a.labelBounds.midY)) })
        let gap = i.labelBounds.minX - aLine.maxX
        #expect(PDFQuestionRead.question(at: CGPoint(x: aLine.maxX + gap / 4, y: a.labelBounds.midY), on: page)?.label == "1(a)")
        #expect(PDFQuestionRead.question(at: CGPoint(x: i.labelBounds.minX - gap / 4, y: a.labelBounds.midY), on: page)?.label == "1(i)")
        // The statement's line is the whole question.
        let stem = try #require(all.first { $0.label == "1" })
        #expect(PDFQuestionRead.question(at: CGPoint(x: stem.labelBounds.maxX + 40, y: stem.labelBounds.midY), on: page)?.label == "1")
    }

    @Test func aGridPartsAreaIsItsOwnRow() throws {
        let document = try document()
        let page = try #require(document.page(at: 0))
        let all = QuestionDetector.questions(on: page)
        for (index, letter) in "abcdefg".enumerated() {
            let part = try #require(all.first { $0.label == "1(\(letter))" })
            let next = try #require(all.first { $0.label == "1(\(Array("bcdefgh")[index]))" })
            let area = PDFQuestionRead.questionArea(of: part, among: all, on: page)
            // Its own label, and nothing of the next row's.
            #expect(area.contains(CGPoint(x: part.labelBounds.midX, y: part.labelBounds.midY)))
            #expect(area.minY >= next.labelBounds.midY)
            // Not across into the other column.
            #expect(area.maxX < 270)
        }
    }

    @Test func aGridPartIsReadAloneWithItsStatement() throws {
        let document = try document()
        let page = try #require(document.page(at: 0))
        let all = QuestionDetector.questions(on: page)
        let g = try #require(all.first { $0.label == "1(g)" })
        let read = try #require(PDFQuestionRead.make(g, on: page, placement: .unit(on: page)))
        #expect(read.exam.text.contains("Resolva"))
        #expect(read.exam.text.contains("g)"))
        #expect(!read.exam.text.contains("h)"))
        #expect(!read.exam.text.contains("p)"))
    }

    // MARK: Checks on a reading

    @Test func aReadingThatLostARelationOrARootIsNotShown() {
        #expect(PDFQuestionRead.lostRelation(text: "e) x <, ⏎ x", reading: "e) $\\frac{1}{x}$,") == "<")
        #expect(PDFQuestionRead.lostRelation(text: "e) x <, ⏎ x", reading: "e) $x < \\frac{1}{x}$,") == nil)
        #expect(PDFQuestionRead.lostRelation(text: "b) x2 ≤2−x4,", reading: "b) $x^{2} \\leq 2 - x^{4}$,") == nil)
        #expect(PDFQuestionRead.lostRelation(text: "d) x−1 ⏎ x2 ⏎ −1 ≤1,", reading: "d) $\\frac{x-1}{x^2-1} \\le 1$,") == nil)
        #expect(PDFQuestionRead.lostRelation(text: "o) |x|≤|x−2|,", reading: "o) $|x| = |x-2|$") == "≤")
        #expect(PDFQuestionRead.readsRootIndex("g) $\\sqrt[3]{x-1} = \\sqrt{x-1}$"))
        #expect(!PDFQuestionRead.readsRootIndex("g) $\\sqrt{x-1} = \\sqrt{x-1}$"))
    }

    @Test func theReadersPlainTeXIsTypesetTeX() {
        #expect(FormulaCleanup.clean("\\root 3 \\of { x - 1 } = \\sqrt { x - 1 }", pageText: nil) == "\\sqrt[3]{ x - 1 } = \\sqrt { x - 1 }")
        #expect(FormulaCleanup.clean("\\ln \\left( \\frac 1 x \\right) \\ge 0", pageText: nil).contains("\\frac{1}{x}"))
        #expect(FormulaCleanup.clean("\\frac { 1 } x", pageText: nil).contains("\\frac{ 1 }{x}"))
        // The item's label the crop took in is not the formula's.
        #expect(FormulaCleanup.clean("\\text{( q )} \\, \\, \\, \\frac { x } { 2 } \\leq 0", pageText: nil) == "\\frac { x } { 2 } \\leq 0")
        // A formula that is only a label in \text stays as it is.
        #expect(FormulaCleanup.clean("\\text{(a)}", pageText: nil) == "\\text{(a)}")
    }

    @Test func aLatexCommandWrittenWithOneBackslashSurvivesTheJSON() throws {
        let reply = #"{"question": [{"type": "text", "text": "f) $\frac{1}{x} \times 2 \neq 3$\nSeja"}]}"#
        let found = try #require(FastTranscription.transcription(fromContent: reply))
        let text = try #require(found.blocks.first?.text)
        #expect(text.contains("\\frac{1}{x}"))
        #expect(text.contains("\\times"))
        #expect(text.contains("\\neq"))
        // A real line break before a word stays one.
        #expect(text.contains("\nSeja"))
        #expect(!text.unicodeScalars.contains { $0.value == 0x0C })
    }

    @Test func aPartsLabelReadAsALookalikeIsSetRight() {
        let stem = QuestionTranscription.Block(type: "text", text: "1. Resolva as seguintes equações e inequações:")
        let one = QuestionTranscription(blocks: [stem, .init(type: "text", text: "1) $\\ln \\left(\\frac{1}{x}\\right) \\geq 0$")])
        let fixed = one.withLookalikeLabel(part: "l")
        #expect(fixed.partLabels == ["l"])
        #expect(fixed.blocks[0].text == stem.text)
        // Already right, or not a lookalike: unchanged.
        let right = QuestionTranscription(blocks: [.init(type: "text", text: "l) $x$")])
        #expect(right.withLookalikeLabel(part: "l").blocks[0].text == "l) $x$")
        #expect(QuestionTranscription(blocks: [.init(type: "text", text: "9) $x^4$")]).withLookalikeLabel(part: "q").partLabels == ["q"])
        #expect(QuestionTranscription(blocks: [.init(type: "text", text: "7) $x$")]).withLookalikeLabel(part: "l").partLabels.isEmpty)
        // The Mac's reading of the part's own picture takes the PDF's label.
        let local = QuestionTranscription(blocks: [.init(type: "text", text: "I) $\\ln x$")]).withPartLabel("l)")
        #expect(local.blocks[0].text == "l) $\\ln x$")
        let none = QuestionTranscription(blocks: [.init(type: "text", text: "$\\ln x \\geq 0$")]).withPartLabel("l)")
        #expect(none.partLabels == ["l"])
    }

    @Test func aShortPictureIsDrawnLargerForVision() throws {
        let context = try #require(CGContext(
            data: nil, width: 300, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        let short = try #require(context.makeImage())
        let readable = LocalQuestionReader.readable(short)
        #expect(readable.height >= LocalQuestionReader.readableHeight)
        #expect(readable.width == short.width * readable.height / short.height)
    }

    @MainActor @Test func aPartsLetterIsSetInItalicSoLIsNotReadAsOne() {
        #expect(RenderedQuestion.partLabelLetters(in: "l) \u{FFFC}") == NSRange(location: 0, length: 1))
        #expect(RenderedQuestion.partLabelLetters(in: "(iv) x") == NSRange(location: 1, length: 2))
        #expect(RenderedQuestion.partLabelLetters(in: "1) x").location == NSNotFound)
        #expect(RenderedQuestion.partLabelLetters(in: "1. Resolva").location == NSNotFound)
        let font = NSFont(name: "STIXTwoText", size: 18) ?? NSFont.systemFont(ofSize: 18)
        let storage = NSMutableAttributedString(string: "l) x", attributes: [.font: font])
        RenderedQuestion.italicizePartLabel(in: storage, font: font)
        let label = storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        let rest = storage.attribute(.font, at: 1, effectiveRange: nil) as? NSFont
        #expect(label.map { NSFontManager.shared.traits(of: $0).contains(.italicFontMask) } == true)
        #expect(rest == font)
    }
}
