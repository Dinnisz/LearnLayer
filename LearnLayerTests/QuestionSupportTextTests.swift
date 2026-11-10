import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// A reading question gets the text printed above it; a self-contained one is sent as it was.
@Suite @MainActor
struct QuestionSupportTextTests {
    private let page = """
        GRUPO I
        Leia o poema de Cesário Verde.
        Nas nossas ruas, ao anoitecer,
        Há tal soturnidade, há tal melancolia,
        E as varinas, hercúleas, galhofeiras,
        Descalças! Nas descargas de carvão,
        1. Explique o sentido da primeira estrofe.
        4. Identifique o recurso expressivo no verso 3.
        5. Caracterize a forma como o sujeito poético descreve as varinas.
        """

    private func question(_ label: String, _ text: String) -> ExamQuestion {
        ExamQuestion(label: label, group: label, pageIndex: 0, labelBounds: .zero, bounds: .zero, text: text, groupText: text, groupLabels: [label])
    }

    @Test func aQuestionAboutThePoemIsSentWithThePoem() throws {
        let text = "5. Caracterize a forma como o sujeito poético descreve as varinas."
        let support = try #require(PDFQuestionRead.textBefore(label: "5", text: text, in: page))
        #expect(support.contains("E as varinas, hercúleas, galhofeiras,"))
        #expect(!support.contains("sujeito poético"))

        let session = QuestionSession(question: question("5", text), subject: "", supportText: support)
        #expect(session.requestText.hasPrefix(text))
        #expect(session.requestText.contains(TutorLanguage.current == .pt ? "Texto de apoio (" : "Source text ("))
        #expect(session.requestText.contains("Nas nossas ruas, ao anoitecer,"))
        #expect(session.requestText.contains("Descalças! Nas descargas de carvão,"))
        // What the question shows is its own text.
        #expect(session.question.text == text)
    }

    @Test func theLabelFindsTheQuestionWhenItsFirstLineIsShort() throws {
        let support = try #require(PDFQuestionRead.textBefore(label: "4", text: "4.", in: page))
        #expect(support.contains("Descalças!"))
        #expect(!support.contains("recurso expressivo"))
    }

    @Test func aMathsQuestionIsSentUnchanged() {
        let text = "2. Resolva a equação x^2 - 5x + 6 = 0 e indique as soluções."
        let session = QuestionSession(question: question("2", text), subject: "", supportText: page)
        #expect(session.requestText == text)
    }

    @Test func aPassageAlreadyInTheGroupIsNotSentTwice() {
        let group = page
        let support = String(page.prefix(120))
        #expect(QuestionSession.supportPassage(support, for: group) == nil)
    }

    @Test func textReferencesAreRecognised() {
        #expect(QuestionSession.refersToText("Explique o sentido dos versos 3 e 4."))
        #expect(QuestionSession.refersToText("Segundo o texto, qual é a intenção do autor?"))
        #expect(QuestionSession.refersToText("Transcreva da linha 12 a expressão."))
        #expect(QuestionSession.refersToText("What does the speaker feel in lines 3-5?"))
        #expect(!QuestionSession.refersToText("Calcule a resistência equivalente do circuito."))
        #expect(!QuestionSession.refersToText("Determine o limite de f(x) quando x tende para 2."))
    }
}
