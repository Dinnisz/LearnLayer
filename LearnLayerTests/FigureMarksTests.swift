import AppKit
import CoreText
import Foundation
import PDFKit
import Testing
@testable import LearnLayer

/// The tutor's marks on the figure: labels found in the page's own text, figure marks kept
/// off the formula, marks started in the order they are said, and a mascot that explains
/// only when asked.
@Suite @MainActor
struct FigureMarksTests {
    // MARK: Label spellings

    @Test func labelsAreTriedInTheWaysAPageWritesThem() {
        let ion = FigureLabels.variants(of: "H +")
        #expect(ion.contains("H+") && ion.contains("H⁺") && ion.contains("H"))
        #expect(ion.firstIndex(of: "H⁺")! < ion.firstIndex(of: "H")!)
        let sulfate = FigureLabels.variants(of: "SO4")
        #expect(sulfate.contains("SO₄") && sulfate.contains("SO"))
        let charged = FigureLabels.variants(of: "SO42-")
        #expect(charged.contains("SO₄²⁻"))
        let option = FigureLabels.variants(of: "(B)")
        #expect(option.first == "(B)")
        #expect(option.contains("B)") && option.contains("B"))
        #expect(FigureLabels.variants(of: "alfa").contains("α"))
        #expect(FigureLabels.variants(of: "\\alpha").contains("α"))
        #expect(FigureLabels.variants(of: "  ").isEmpty)
    }

    @Test func cueWordsBeforeAMarkMeanTheFigure() {
        let spoken = "Olhamos para o ponto B e para o ângulo alfa, e para a fórmula a."
        let b = (spoken as NSString).range(of: "B e").location
        let alpha = (spoken as NSString).range(of: "alfa").location
        let a = (spoken as NSString).range(of: "a.").location
        #expect(FigureLabels.saidAboutTheFigure(spoken: spoken, at: b))
        #expect(FigureLabels.saidAboutTheFigure(spoken: spoken, at: alpha))
        #expect(!FigureLabels.saidAboutTheFigure(spoken: spoken, at: a))
        #expect(!FigureLabels.saidAboutTheFigure(spoken: spoken, at: nil))
    }

    // MARK: Figure or formula

    @Test func aPointLetterInsideASegmentNameIsThePoint() {
        #expect(SpeechMarkLayout.isPointInsideAName("C", latex: "CB = \\frac{\\cos\\alpha}{\\sin\\alpha}"))
        #expect(SpeechMarkLayout.isPointInsideAName("B", latex: "A_{[BCD]} = \\frac{CB \\cdot h}{2}"))
        // On its own somewhere in the formula, the letter is the formula's symbol.
        #expect(!SpeechMarkLayout.isPointInsideAName("C", latex: "C = 2\\pi r"))
        #expect(!SpeechMarkLayout.isPointInsideAName("C", latex: "CB + C = 3"))
        // Lower case and commands are never point names.
        #expect(!SpeechMarkLayout.isPointInsideAName("a", latex: "ab = 2"))
        #expect(!SpeechMarkLayout.isPointInsideAName("D", latex: "\\Delta x = 3"))
        #expect(!SpeechMarkLayout.isPointInsideAName("CB", latex: "CB = 1"))
    }

    @Test func aTermTheFormulaDoesNotHoldGoesOnTheFigure() {
        let latex = "|q_{SO_4^{2-}}| = 2\\,|q_{H^+}|"
        #expect(SpeechMarkLayout.namesSomethingElse(.circle(term: "(B)"), latex: latex))
        #expect(SpeechMarkLayout.namesSomethingElse(.circle(term: "D"), latex: "CB = 1"))
        #expect(!SpeechMarkLayout.namesSomethingElse(.highlight(term: "força é igual"), latex: "F = ma"))
        #expect(!SpeechMarkLayout.namesSomethingElse(.highlight(term: "força"), latex: "F = ma"))
        // A symbol of the formula stays there.
        #expect(!SpeechMarkLayout.namesSomethingElse(.circle(term: "a"), latex: "F = m a"))
        #expect(!SpeechMarkLayout.namesSomethingElse(.circle(term: "C"), latex: "C = 2\\pi r"))
        // No formula: nothing to keep it off.
        #expect(!SpeechMarkLayout.namesSomethingElse(.circle(term: "B"), latex: ""))
        // Formulas and plots are never figure marks.
        #expect(!SpeechMarkLayout.namesSomethingElse(.formula(latex: "x"), latex: "x = 1"))
    }

    @Test func anAngleSaidAsAnAngleGoesOnTheFigureEvenWhenTheFormulaHasIt() {
        let spoken = "O ângulo alfa tem tangente um."
        var said = VoiceDrawingCommand.circle(term: "α")
        said.mentionUTF16 = (spoken as NSString).range(of: "alfa").location
        let latex = "CB = \\frac{\\cos\\alpha}{\\sin\\alpha}"
        #expect(SpeechMarkLayout.namesSomethingElse(said, latex: latex, spoken: spoken))
        var plain = VoiceDrawingCommand.circle(term: "α")
        plain.mentionUTF16 = 0
        #expect(!SpeechMarkLayout.namesSomethingElse(plain, latex: latex, spoken: "alfa aparece na fórmula"))
    }

    @Test func aFigureMarkDrawsNothingOnTheFormula() {
        let latex = "|q_{SO_4^{2-}}| = 2\\,|q_{H^+}|"
        #expect(SpeechMarkLayout.strokes(for: .circle(term: "(B)"), latex: latex, text: "É a opção B.").isEmpty)
        // A real symbol is still ringed.
        #expect(!SpeechMarkLayout.strokes(for: .circle(term: "m"), latex: "F = m a", text: "a massa m").isEmpty)
    }

    @Test func arrowsAndCirclesAreFigureLabels() {
        #expect(FigureLabels.label(of: .arrow(from: "H+", to: "SO4")) == "SO4")
        #expect(FigureLabels.label(of: .circle(term: "B")) == "B")
        #expect(FigureLabels.label(of: .formula(latex: "x")) == nil)
        #expect(FigureLabels.goesOnThePage(.arrow(from: "a", to: "b"), latex: "a = b", spoken: ""))
        #expect(!FigureLabels.goesOnThePage(.formula(latex: "x"), latex: nil, spoken: ""))
    }

    // MARK: Found on the page

    /// A page with a sentence naming C and B, then the figure's lone labels further down.
    /// The document is kept for the whole suite: a page whose document is gone reads garbled text.
    private static var documents: [PDFDocument] = []

    private func page() throws -> PDFPage {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 600, height: 400)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        let font = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
        func draw(_ text: String, _ x: CGFloat, _ y: CGFloat) {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, context)
        }
        draw("Os pontos C e B estao na reta.", 40, 360)
        draw("C", 300, 200)
        draw("B", 450, 200)
        draw("(A)", 80, 100)
        draw("(B)", 300, 100)
        draw("D", 500, 20)
        context.endPDFPage()
        context.closePDF()
        let document = try #require(PDFDocument(data: data as Data))
        Self.documents.append(document)
        return try #require(document.page(at: 0))
    }

    @Test func aLoneLabelWinsOverTheSameLetterInTheText() throws {
        let page = try page()
        let bounds = CGRect(x: 0, y: 60, width: 600, height: 340)
        let c = try #require(FigureLabels.rectOnPage(of: "C", page: page, within: bounds))
        #expect(c.minX > 280 && c.minX < 320 && c.midY > 190 && c.midY < 230)
        let b = try #require(FigureLabels.rectOnPage(of: "B", page: page, within: bounds))
        #expect(b.minX > 430)
    }

    @Test func anOptionIsFoundWithItsBrackets() throws {
        let page = try page()
        let bounds = CGRect(x: 0, y: 60, width: 600, height: 340)
        let option = try #require(FigureLabels.rectOnPage(of: "(B)", page: page, within: bounds))
        #expect(option.minX > 280 && option.minX < 320 && option.midY < 130)
    }

    @Test func aLabelOutsideTheQuestionIsNotFound() throws {
        let page = try page()
        #expect(FigureLabels.rectOnPage(of: "D", page: page, within: CGRect(x: 0, y: 60, width: 600, height: 340)) == nil)
        #expect(FigureLabels.rectOnPage(of: "Z", page: page, within: CGRect(x: 0, y: 0, width: 600, height: 400)) == nil)
    }

    @Test func aStartedFigureMarkIsPlacedOnTheLiftedQuestion() throws {
        let page = try page()
        let bounds = CGRect(x: 0, y: 60, width: 600, height: 340)
        let equation = Equation(page: page, pageIndex: 0, bounds: bounds, text: page.string ?? "", context: "")
        let json = #"{"spoken":"O ponto [[0]]C e a opção [[1]]B.","drawing":[{"op":"circle","term":"C","segment":1},{"op":"circle","term":"(B)","segment":3}]}"#
        let reply = try VoiceTutorReply.decode(from: json)
        let frame = CGRect(x: 10, y: 20, width: 300, height: 170)
        let none = VoiceFigureMarkLayer.placed(reply: reply, question: "", started: [], sources: [(equation, frame)])
        #expect(none.isEmpty)
        let placed = VoiceFigureMarkLayer.placed(reply: reply, question: "", started: [0, 1], sources: [(equation, frame)])
        #expect(placed.map(\.id) == [0, 1])
        for mark in placed { #expect(frame.insetBy(dx: -10, dy: -10).contains(mark.rect)) }
    }

    // MARK: Only when asked

    #if DEBUG
    @Test func theResolutionShowsWithoutTheMascotExplainingUntilAsked() async throws {
        let statement = "Um carro parte com v0 = 12 m/s e acelera com a = 2 m/s² durante t = 5 s."
        let json = #"{"subject":"Física","parts":[{"label":"1","asks":"Calcule a velocidade final.","hint":"h","answer":"22 m/s","cards":[{"title":"Dados","note":"Os dados.","latex":""},{"title":"Velocidade","note":"Somar.","latex":"v = 22"}]}]}"#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let session = QuestionSession(question: ExamQuestion(
            label: "1", group: "1", pageIndex: 0, labelBounds: .zero, bounds: .zero, text: statement, groupText: statement
        ))
        session.debugShow(solution)
        session.debugOpen(.solution)
        // The steps are there to explain (the "Explain It to Me" button shows), nothing is said yet.
        #expect(!session.guideSteps.isEmpty)
        #expect(!session.isGuiding)
        var said: [Int] = []
        #expect(session.mascotClicked(reduceMotion: true) { step in said.append(step) })
        #expect(session.isGuiding)
        for _ in 0..<400 where session.isGuiding { try await Task.sleep(for: .milliseconds(25)) }
        #expect(said.first == 0)
        session.stopGuide()
    }
    #endif
}
