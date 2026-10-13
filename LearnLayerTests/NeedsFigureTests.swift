import Foundation
import Testing
@testable import LearnLayer

@Suite
struct NeedsFigureTests {
    private func solution(subject: String, parts: String) -> ProblemSolution {
        let json = #"{"subject":"\#(subject)","needsFigure":true,"parts":["# + parts + "]}"
        return try! JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
    }

    private func prose(_ asks: String) -> String {
        #"{"label":"3.2","asks":"\#(asks)","answer":{"text":"A metáfora organiza o texto."}}"#
    }

    @Test func languageAndPhilosophyNeverDependOnAMissingFigure() {
        for subject in ["Português", "Francês", "French", "Inglês", "English", "Filosofia", "Philosophy"] {
            let solution = solution(subject: subject, parts: prose("Comente a figure de style."))
            #expect(solution.ignoresMissingFigure(questionText: "Comente a figure de style dominante."))
        }
    }

    @Test func aWrittenAnswerFromADocumentDoesNot() {
        let part = """
        {"label":"20","asks":"Explique o processo.","answer":{"text":"A erosão recua a arriba."},
         "evidence":[{"quote":"a arriba recua","point":"erosão","why":"mostra o recuo"}]}
        """
        let solution = solution(subject: "Biologia e Geologia", parts: part)
        #expect(solution.ignoresMissingFigure(questionText: "Com base no documento 1, explique."))
    }

    @Test func aDocumentItemThatIsNotADiagramDoesNot() {
        let solution = solution(subject: "Biologia e Geologia", parts: prose("Explique."))
        #expect(solution.ignoresMissingFigure(questionText: "Leia o texto e explique o processo descrito."))
        #expect(solution.ignoresMissingFigure(questionText: "No contexto da teoria, explique.") == false)
    }

    @Test func aDiagramTheModelCouldNotReadStillCounts() {
        let solution = solution(subject: "Biologia e Geologia", parts: prose("Identifique."))
        #expect(solution.ignoresMissingFigure(questionText: "Observe a figura e identifique a estrutura.") == false)
        #expect(solution.ignoresMissingFigure(questionText: "Leia o documento e observe a figura.") == false)
        let physics = solution(
            subject: "Física e Química A",
            parts: #"{"label":"8.1","asks":"Calcule.","answer":{"text":"2,4","expression":"2.4"}}"#
        )
        #expect(physics.ignoresMissingFigure(questionText: "Na figura, calcule a energia.") == false)
    }

    @Test func aRhetoricalFigureIsNotADiagram() {
        #expect(QuestionSession.mentionsFigureWord("A figure de style dominante é a metáfora.") == false)
        #expect(QuestionSession.mentionsFigureWord("Comente a figura de estilo.") == false)
        #expect(QuestionSession.mentionsPrintedFigure("Comente a figure de style.") == false)
        #expect(QuestionSession.mentionsFigureWord("Observe a Figura 2 e a figure of speech.") == true)
        #expect(QuestionSession.mentionsFigureWord("See fig. 2.") == true)
        #expect(QuestionSession.mentionsPrintedFigure("O circuito da figura está incompleto.") == true)
    }
}
