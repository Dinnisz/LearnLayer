import AppKit
import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// The question shown typeset from the model's transcription, checked against what the Mac read.
@Suite @MainActor
struct QuestionTranscriptionTests {
    private func sample() -> QuestionTranscription {
        QuestionTranscription(blocks: [
            .init(type: "text", text: "Um carro parte do repouso com $\\frac{1}{2}a t^2$ e acelera a 3 m/s durante 4 s.", box: [0, 0, 1, 0.2]),
            .init(type: "formula", text: "x(t)=\\frac{1}{2}at^2+v_0t", box: [0, 0.22, 1, 0.12]),
            .init(type: "figure", text: nil, box: [0.1, 0.4, 0.6, 0.5], caption: "Figura 1"),
        ])
    }

    @Test func plainTextHasNoDollarsAndKeepsFormulas() {
        let plain = sample().plainText
        #expect(!plain.contains("$"))
        #expect(plain.contains("partindo") == false)
        #expect(plain.contains("acelera a 3 m/s durante 4 s."))
        #expect(plain.contains("x(t)=\\frac{1}{2}at^2+v_0t"))
    }

    @Test func numbersTheMacReadMustSurvive() {
        let reading = "Calcula 12,5 e 30 e 4 e 7 no circuito"
        let good = QuestionTranscription(blocks: [.init(type: "text", text: "Calcula 12.5 e 30 e 4 e 7 no circuito")])
        let bad = QuestionTranscription(blocks: [.init(type: "text", text: "Calcula 12 e 80 no circuito")])
        #expect(good.agrees(withReading: reading))
        #expect(!bad.agrees(withReading: reading))
        // Too few numbers to judge by: it stands.
        #expect(bad.agrees(withReading: "Calcula 12"))
    }

    @Test func garbledAccessibilityTextIsSpotted() {
        #expect(QuestionTranscription.looksGarbled("] f x g Z ] ] [ \\ 3 2 x 4 1 2 \u{F8FF} \u{2211} @ ;"))
        #expect(!QuestionTranscription.looksGarbled("Considere a função f, de domínio ℝ, definida por f(x) = 2x + 1."))
    }

    @Test func blocksAreReadTolerantly() throws {
        let json = #"[{"type":"Text","text":"a","box":[0,0,1,0.1]},{"type":"figure","text":null,"box":null,"caption":null},{"text":5}]"#
        let blocks = try JSONDecoder().decode([QuestionTranscription.Block].self, from: Data(json.utf8))
        #expect(blocks.count == 3)
        #expect(blocks[0].type == "text" && blocks[0].rect != nil)
        #expect(blocks[1].isFigure && blocks[1].rect == nil)
        #expect(blocks[2].type == "text" && blocks[2].text == nil)
    }

    @Test func streamedQuestionWaitsForTheNextField() {
        let open = #"{"question":[{"type":"text","text":"Olá","box":[0,0,1,0.1],"caption":null}"#
        #expect(QuestionSession.streamedQuestion(open) == nil)
        let closed = open + #"],"subject":"Matemática","fig"#
        #expect(QuestionSession.streamedQuestion(closed)?.blocks.first?.text == "Olá")
    }

    @Test func typesetQuestionFindsQuotesAndMovesFocus() throws {
        let picture = NSImage(size: CGSize(width: 400, height: 300), flipped: false) { rect in
            NSColor.white.setFill(); rect.fill()
            NSColor.black.setStroke()
            NSBezierPath(rect: CGRect(x: 50, y: 40, width: 220, height: 130)).stroke()
            return true
        }
        let data = try #require(picture.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .jpeg, properties: [:]))
        let rendered = try #require(RenderedQuestion.make(
            sample(), picture: data, detected: [CGRect(x: 0.12, y: 0.4, width: 0.55, height: 0.45)], width: 520, pictureWidth: 400
        ))
        #expect(rendered.image.size.width == 520 && rendered.image.size.height > 100)
        // A quote of the prose is found, on the first line(s).
        let quote = rendered.rects(ofQuote: "acelera a 3 m/s")
        #expect(!quote.isEmpty)
        #expect(quote.allSatisfy { $0.minY >= 0 && $0.maxY <= rendered.image.size.height })
        // A quote that is not in the transcription finds nothing.
        #expect(rendered.rects(ofQuote: "inventado").isEmpty)
        // Focus on the figure moves into the figure crop; focus on nothing is dropped.
        let onFigure = ProblemSolution.Focus(x: 0.3, y: 0.55, w: 0.1, h: 0.1, mark: "circle", note: nil, on: nil)
        let moved = try #require(rendered.focus(onFigure))
        #expect(moved.y > 0.3 && moved.y < 1 && moved.w > 0 && moved.w < 0.3)
        let onNothing = ProblemSolution.Focus(x: 0.95, y: 0.95, w: 0.04, h: 0.04, mark: nil, note: nil, on: nil)
        #expect(rendered.focus(onNothing) == nil)
        // A focus on the prose lands on its block.
        let onText = try #require(rendered.focus(ProblemSolution.Focus(x: 0.2, y: 0.05, w: 0.2, h: 0.08, mark: nil, note: nil, on: nil)))
        #expect(onText.y < 0.4)

        if let tiff = rendered.image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: "/tmp/ll-transcription-sample.png"))
        }
    }

    @Test func unsafeLatexNeverCrashesAndNeverShowsRawSource() throws {
        let hostile = QuestionTranscription(blocks: [
            .init(type: "text", text: "Calcula $\\times$ e $5\\times 4!,\\,\\times 4!$ e $\\unknowncommand{x}$ e $$"),
            .init(type: "formula", text: "=3:\\; -"),
            .init(type: "formula", text: ""),
        ])
        // Maths the renderer can't draw is not written out as words: nothing is typeset, the caller shows the crop.
        #expect(RenderedQuestion.untypesetMath(in: hostile) != nil)
        #expect(RenderedQuestion.make(hostile, picture: nil, detected: [], width: 480, pictureWidth: 480) == nil)
        let safe = QuestionTranscription(blocks: [.init(type: "text", text: "Calcula $x^2$ e $\\frac{1}{2}$")])
        let rendered = try #require(RenderedQuestion.make(safe, picture: nil, detected: [], width: 480, pictureWidth: 480))
        #expect(rendered.image.size.height > 20)
    }

    @Test func placeholderKeepsTheCropsProportions() {
        let image = RenderedQuestion.placeholder(size: CGSize(width: 500, height: 200))
        #expect(image.size == CGSize(width: 500, height: 200))
    }

    /// The model's Markdown is never shown as marks: `**…**` is set bold, a pipe table as rows of cells.
    @Test func boldMarksAreSetBoldNotShown() throws {
        let markup = RenderedQuestion.markup("Recorrendo **ao método dos nós**, com **três** equações e $x**2$ ____.")
        #expect(markup.text == "Recorrendo ao método dos nós, com três equações e $x**2$ ____.")
        let text = markup.text as NSString
        #expect(markup.bold.map { text.substring(with: $0) } == ["ao método dos nós", "três"])
        #expect(!markup.hasTable)
        let question = QuestionTranscription(blocks: [.init(type: "text", text: "Use **os sentidos das correntes definidos na figura.**")])
        let rendered = try #require(RenderedQuestion.make(question, picture: nil, detected: [], width: 480, pictureWidth: 480))
        #expect(!rendered.plainText.contains("*"))
        #expect(!rendered.rects(ofQuote: "os sentidos das correntes").isEmpty)
    }

    @Test func aPipeTableIsRowsOfCellsWithNoPipesOrRules() throws {
        let markup = RenderedQuestion.markup("Cotações:\n| Problema | 5 a) | 6 |\n| --- | :---: | --- |\n| Cotação | 1,5 | 3 |")
        #expect(markup.hasTable)
        #expect(markup.text == "Cotações:\nProblema\t5 a)\t6\nCotação\t1,5\t3")
        let font = NSFont.systemFont(ofSize: 18)
        #expect(RenderedQuestion.tabStops(forRowsIn: markup.text, font: font, inner: 460).count == 2)
        let question = QuestionTranscription(blocks: [.init(type: "text", text: "| Problema | 5 a) |\n|---|---|\n| Cotação | 1,5 |")])
        let rendered = try #require(RenderedQuestion.make(question, picture: nil, detected: [], width: 480, pictureWidth: 480))
        #expect(!rendered.plainText.contains("|"))
        #expect(!rendered.plainText.contains("---"))
    }
}
