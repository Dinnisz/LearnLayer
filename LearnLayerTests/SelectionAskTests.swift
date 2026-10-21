import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// Cleaning and capping what the student selected before it is asked about.
@Suite @MainActor
struct SelectionAskTests {
    @Test func blankOrPunctuationIsNotAsked() {
        #expect(SelectionAsk("", source: .question) == nil)
        #expect(SelectionAsk("  \n\t ", source: .question) == nil)
        #expect(SelectionAsk(" . , ; ", source: .explanation) == nil)
        #expect(SelectionAsk("\u{200B}\u{00AD}", source: .statement) == nil)
    }

    @Test func oneLetterOrSymbolIsAsked() {
        #expect(SelectionAsk(" a ", source: .question)?.text == "a")
        #expect(SelectionAsk("∫", source: .question)?.text == "∫")
        #expect(SelectionAsk("2", source: .statement)?.text == "2")
    }

    @Test func spacesCollapseAndBlankLinesGo() {
        let ask = SelectionAsk("  Determine   a\tderivada \r\n\n\n  da função f.  ", source: .question)
        #expect(ask?.text == "Determine a derivada\nda função f.")
        #expect(ask?.isShortened == false)
    }

    @Test func invisibleCharactersAndLineHyphensGo() {
        #expect(SelectionAsk.cleaned("deri\u{00AD}vada\u{200B}") == "derivada")
        #expect(SelectionAsk.cleaned("a deriva-\nda de f") == "a derivada de f")
        // A minus that ends a line of maths is kept.
        #expect(SelectionAsk.cleaned("x = 3 -\n2") == "x = 3 -\n2")
        #expect(SelectionAsk.cleaned("f(x) = x -\nF") == "f(x) = x -\nF")
    }

    @Test func shortSelectionIsKeptWhole() {
        let text = String(repeating: "a", count: SelectionAsk.maximumCharacters)
        let ask = SelectionAsk(text, source: .explanation)
        #expect(ask?.text == text)
        #expect(ask?.isShortened == false)
    }

    @Test func longSelectionIsCutAtAWord() {
        let words = Array(repeating: "palavra", count: 300).joined(separator: " ")
        let ask = SelectionAsk(words, source: .statement)
        #expect(ask?.isShortened == true)
        let text = ask?.text ?? ""
        #expect(text.count <= SelectionAsk.maximumCharacters + 1)
        #expect(text.hasSuffix("palavra…"))
        #expect(!text.contains("palavr…"))
    }

    @Test func aLongWordIsCutHard() {
        let capped = SelectionAsk.capped(String(repeating: "x", count: 50), limit: 10)
        #expect(capped.text == String(repeating: "x", count: 10) + "…")
        #expect(capped.shortened)
        let short = SelectionAsk.capped("abc", limit: 10)
        #expect(short.text == "abc")
        #expect(!short.shortened)
    }

    @Test func previewIsOneShortLine() {
        let ask = SelectionAsk("primeira linha\nsegunda linha " + String(repeating: "z ", count: 100), source: .question)
        let preview = ask?.preview ?? ""
        #expect(!preview.contains("\n"))
        #expect(preview.hasPrefix("primeira linha segunda linha"))
        #expect(preview.count <= SelectionAsk.previewCharacters + 1)
    }
}

/// What is sent for a selection, its cache key, and which flow answers it.
@Suite @MainActor
struct SelectionAskRequestTests {
    private let exercise = "2. Considere a função f(x) = e^{2x} − 3x.\n(a) Determine f'(x)."

    private func request(_ text: String, source: SelectionSource = .question) -> SelectionAskRequest {
        SelectionAsk(text, source: source)!.helpRequest(
            exercise: exercise, partLabel: "(a)", partAsks: "Determine f'(x).", partAnswer: "f'(x) = 2e^{2x} − 3"
        )
    }

    @Test func theSelectionIsThePassageAndLeadsTheContext() {
        let built = request("e^{2x}")
        #expect(built.passage == "e^{2x}")
        #expect(built.context.hasPrefix("Selected text (from the question):\ne^{2x}\n\n"))
        #expect(built.context.contains("The whole exercise:\n\(exercise)"))
        #expect(built.context.contains("Current part (a): Determine f'(x)."))
        #expect(built.context.contains("Its answer: f'(x) = 2e^{2x} − 3"))
    }

    @Test func theStudentQuestionQuotesTheSelectionOnOneLine() {
        let ask = SelectionAsk("Considere a\nfunção f", source: .statement)!
        #expect(ask.studentQuestion.contains("from the statement"))
        #expect(ask.studentQuestion.contains("\"Considere a função f\""))
        #expect(!ask.studentQuestion.contains("\n"))
        // The mock and the prompt read the question from its first line.
        let context = request("Considere a\nfunção f", source: .statement).context
        #expect(TextHelpMock.studentQuestion(in: context) == ask.studentQuestion)
    }

    @Test func eachSourceIsNamed() {
        for source in SelectionSource.allCases {
            #expect(request("f'(x)", source: source).context.hasPrefix("Selected text (from the \(source.promptName)):"))
        }
    }

    @Test func theLanguageIsReadFromTheExercise() {
        #expect(request("f'(x)").languageText == exercise)
        let alone = SelectionAsk("derivada", source: .explanation)!
            .helpRequest(exercise: "  ", partLabel: "", partAsks: "", partAnswer: "")
        #expect(alone.languageText == "derivada")
    }

    @Test func theVoiceTurnQuotesTheSelectionInPortuguese() {
        let ask = SelectionAsk("taxa de\nvariação", source: .explanation)!
        #expect(ask.voiceTranscript == "Explica-me só esta parte que selecionei: «taxa de variação»")
    }

    @Test func theCacheKeyChangesWithTheSelection() {
        let first = request("e^{2x}")
        let again = request("  e^{2x} ")
        let other = request("3x")
        #expect(first.cacheKey == again.cacheKey)
        #expect(first.cacheKey != other.cacheKey)
        // The same words from the explanation are another question.
        #expect(first.cacheKey != request("e^{2x}", source: .explanation).cacheKey)
    }

    @Test func theCacheKeyHoldsPassageContextAndMock() {
        let key = TextHelpProvider.cacheKey(passage: "a", context: "b", mock: false)
        #expect(key == TextHelpProvider.cacheKey(passage: "a", context: "b", mock: false))
        #expect(key != TextHelpProvider.cacheKey(passage: "a2", context: "b", mock: false))
        #expect(key != TextHelpProvider.cacheKey(passage: "a", context: "b2", mock: false))
        #expect(key != TextHelpProvider.cacheKey(passage: "a", context: "b", mock: true))
        // Moving text between passage and context is not the same request.
        #expect(
            TextHelpProvider.cacheKey(passage: "ab", context: "c", mock: false)
                != TextHelpProvider.cacheKey(passage: "a", context: "bc", mock: false)
        )
    }

    @Test func aTypedFollowUpHasNoSelectionLine() {
        // A typed question sends no selection line.
        let typed = TextHelpContext.followUp(
            studentQuestion: "Porquê 2?", exercise: exercise, partLabel: "(a)", partAsks: "", partAnswer: ""
        )
        #expect(!typed.hasPrefix("Selected text"))
    }

    @Test func theSystemPromptExplainsSelections() {
        let system = TextHelpPrompt.system(language: "Portuguese (Portugal)")
        #expect(system.contains("If the context starts with \"Selected text\""))
        #expect(TextHelpPrompt.version == "4")
    }

    @Test func aConversationKeepsToTheVoice() {
        #expect(SelectionAskRoute.route(voiceConversationActive: true) == .voice)
        #expect(SelectionAskRoute.route(voiceConversationActive: false) == .explanation)
    }
}

/// Between a lifted block on the stage and its PDF page.
@Suite @MainActor
struct SelectionGeometryTests {
    private let frame = CGRect(x: 40, y: 100, width: 400, height: 200)
    private let bounds = CGRect(x: 50, y: 500, width: 200, height: 100)

    @Test func cornersMapToThePage() {
        #expect(SelectionGeometry.pagePoint(CGPoint(x: 40, y: 100), in: frame, bounds: bounds) == CGPoint(x: 50, y: 600))
        #expect(SelectionGeometry.pagePoint(CGPoint(x: 440, y: 300), in: frame, bounds: bounds) == CGPoint(x: 250, y: 500))
    }

    @Test func aLineMapsBackToTheView() {
        let line = CGRect(x: 60, y: 580, width: 100, height: 10)
        let rect = SelectionGeometry.viewRect(line, in: frame, bounds: bounds)
        #expect(rect == CGRect(x: 60, y: 120, width: 200, height: 20))
        let back = SelectionGeometry.pagePoint(CGPoint(x: rect.minX, y: rect.maxY), in: frame, bounds: bounds)
        #expect(back == CGPoint(x: line.minX, y: line.minY))
    }

    @Test func anEmptyFrameDoesNotDivideByZero() {
        let point = SelectionGeometry.pagePoint(.zero, in: .zero, bounds: bounds)
        #expect(point == CGPoint(x: bounds.minX, y: bounds.maxY))
        #expect(SelectionGeometry.viewRect(bounds, in: frame, bounds: .zero).isNull)
    }
}
