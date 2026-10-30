import Foundation
import Testing
@testable import LearnLayer

@Suite
struct FunctionPlotTests {
    private func part(_ json: String) -> ProblemSolution.Part {
        let wrapped = #"{"subject":"Matemática A","parts":["# + json + "]}"
        let solution = try! JSONDecoder().decode(ProblemSolution.self, from: Data(wrapped.utf8))
        return solution.parts[0]
    }

    @Test func plotsAFunctionTheSolutionDoesNotDraw() {
        let question = "Estude a função f definida por f(x) = x^2 - 4*x + 1."
        let graph = FunctionPlot.graph(question: question, subject: "Matemática A", part: part(#"{"label":"1.","asks":"Estude a função.","answer":{"text":"mínimo"}}"#))
        #expect(graph?.expression == "x^2-4*x+1")
        #expect(graph?.isDrawable == true)
    }

    @Test func theWordNullIsNotAnAnswerFormulaAndIsNeverPlotted() {
        let nulled = part(#"{"label":"2","asks":"Escolha.","answer":{"text":"(B) 2 kΩ","expression":"null"}}"#)
        #expect(nulled.answer.expression == nil)
        #expect(part(#"{"label":"2","asks":"x","answer":{"text":"y","expression":" None "}}"#).answer.expression == nil)
        #expect(part(#"{"label":"2","asks":"x","answer":{"text":"y","expression":"2*x+1"}}"#).answer.expression == "2*x+1")
    }

    @Test func usesTheIntervalTheQuestionGives() {
        let question = "Considere a função f(x) = x^2 no intervalo [0, 4]."
        let graph = FunctionPlot.graph(question: question, subject: "Matemática A", part: part(#"{"label":"1.","asks":"Esboce.","answer":{"text":""}}"#))
        #expect((graph?.xMin ?? 1) < 0)
        #expect((graph?.xMax ?? 0) > 4)
        #expect((graph?.xMax ?? 0) < 6)
    }

    @Test func theVariableRowOfASignTableIsNotACurve() {
        let table = """
        {"variable":"x","points":[{"text":"0","value":0},{"text":"3","value":3}],
         "rows":[{"name":"x","expression":"x","cells":["","",""]},
                 {"name":"f'(x)","expression":"x*(exp(3-x)-1)","cells":["","",""]}]}
        """
        let graph = FunctionPlot.graph(
            question: "Estude a monotonia.",
            subject: "Matemática A",
            part: part(#"{"label":"2.2","asks":"Monotonia.","answer":{"text":"decrescente"},"signTable":"# + table + "}")
        )
        #expect(graph == nil)
    }

    @Test func plotsFromTheSignTableWhenTheLineIsNotReadable() {
        let table = """
        {"variable":"x","points":[{"text":"0","value":0},{"text":"4","value":4}],
         "rows":[{"name":"f(x)","expression":"x^2 - 4*x","cells":["","",""]}]}
        """
        let graph = FunctionPlot.graph(
            question: "Estude a monotonia da função f.",
            subject: "Matemática A",
            part: part(#"{"label":"2.","asks":"Estude a função.","answer":{"text":"decrescente"},"signTable":"# + table + "}")
        )
        #expect(graph?.expression == "x^2 - 4*x")
    }

    @Test func skipsContinuityBecauseTheBranchesAreAlreadyDrawn() {
        let continuity = #"{"point":1,"left":"x","right":"x+1"}"#
        let graph = FunctionPlot.graph(
            question: "Estude a função f(x) = x.",
            subject: "Matemática A",
            part: part(#"{"label":"1.","asks":"Continuidade.","answer":{"text":"contínua"},"continuity":"# + continuity + "}")
        )
        #expect(graph == nil)
    }

    @Test func physicsIsNotAMathsFunctionGraph() {
        let graph = FunctionPlot.graph(
            question: "A função x(t) = 2*t descreve o movimento.",
            subject: "Física e Química A",
            part: part(#"{"label":"1.","asks":"Determine x(2).","answer":{"text":"4","expression":"4"}}"#)
        )
        #expect(graph == nil)
    }

    @Test func aBolzanoSolutionPlotsTheIntervalAndTheCrossing() {
        let cards = #"""
        {"label":"2.3","asks":"[-1, 0]","answer":{"text":""},"cards":[
        {"title":"h","note":"","latex":"h(x)=4-e^{3(x+1)}+\\frac{x}{2}"},
        {"title":"left","note":"","latex":"h(-1)=\\frac{5}{2}>0"},
        {"title":"right","note":"","latex":"h(0)=4-e^{3}<0"},
        {"title":"root","note":"","latex":"h(c)=0"}]}
        """#
        let graph = FunctionPlot.graph(question: "2.3.", subject: "Mathematik", part: part(cards))
        #expect(graph?.isDrawable == true)
        #expect(graph?.variable == "x")
        #expect(graph?.expression.contains("exp") == true)
        #expect((graph?.xMin ?? 0) <= -1)
        #expect((graph?.xMax ?? 0) >= 0)
        #expect(graph?.curveStep == 1)
        let left = graph?.marks.first { $0.role == "value" && abs($0.x + 1) < 1e-6 }
        let right = graph?.marks.first { $0.role == "value" && abs($0.x) < 1e-6 }
        #expect(left?.label.contains("5/2") == true)
        #expect(left?.label.contains(">") == true)
        #expect(abs((left?.y ?? 0) - 2.5) < 1e-6)
        #expect(left?.step == 2)
        #expect(right?.label.contains("e³") == true)
        #expect(right?.label.contains("^") == false)
        #expect(right?.label.contains("<") == true)
        #expect((right?.y ?? 0) < 0)
        #expect(right?.step == 3)
        let crossing = graph?.marks.first { $0.role == "crossing" }
        #expect(crossing?.y == 0)
        #expect((crossing?.x ?? -2) > -1 && (crossing?.x ?? 2) < 0)
        #expect(crossing?.step == 4)
    }

    @Test func theWordBolzanoAloneDoesNotPlot() {
        let graph = FunctionPlot.graph(
            question: "Use o teorema de Bolzano.",
            subject: "Matemática A",
            part: part(#"{"label":"1.","asks":"Justifique.","answer":{"text":"pelo teorema de Bolzano"}}"#)
        )
        #expect(graph == nil)
    }

    @Test func dropsACurveThatDoesNotPlot() {
        let aid = VisualAid(kind: .graph, expression: "not a function", variable: "x", xMin: -1, xMax: 1)
        #expect(aid.plot == nil)
        let line = VisualAid(kind: .graph, expression: "2*x+1", variable: "x", xMin: -2, xMax: 2)
        #expect(line.plot?.isDrawable == true)
    }
}

@Suite
struct ExplanationWordingTests {
    private func part(subject: String, json: String) -> (String, ProblemSolution.Part) {
        let wrapped = #"{"subject":"\#(subject)","parts":["# + json + "]}"
        let solution = try! JSONDecoder().decode(ProblemSolution.self, from: Data(wrapped.utf8))
        return (solution.subject, solution.parts[0])
    }

    @Test func aTextAnswerIsAnExplanation() {
        let (_, part) = part(subject: "Português", json: #"{"label":"1.","asks":"Comente o excerto.","answer":{"text":"O sujeito recusa."},"evidence":[{"quote":"não sei","point":"recusa","why":"mostra a recusa"}]}"#)
        #expect(QuestionSession.explains(subject: "Português", part: part, expectsText: true, hasEvidenceAnswer: true))
    }

    @Test func historyWithoutAFormulaIsAnExplanation() {
        let (_, part) = part(subject: "História A", json: #"{"label":"2.","asks":"Relacione os documentos.","answer":{"text":"Ambos descrevem a crise."}}"#)
        #expect(QuestionSession.explains(subject: "História A", part: part, expectsText: false, hasEvidenceAnswer: false))
    }

    @Test func aCalculatedAnswerStaysASolution() {
        let (_, part) = part(subject: "Matemática A", json: #"{"label":"1.","asks":"Calcule f(2).","answer":{"text":"4","expression":"4"}}"#)
        #expect(QuestionSession.explains(subject: "Matemática A", part: part, expectsText: false, hasEvidenceAnswer: false) == false)
    }

    @Test func beforeTheReplyADocumentReadsAsAnExplanation() {
        #expect(QuestionSession.explains(subject: nil, part: nil, expectsText: true, hasEvidenceAnswer: false))
        #expect(QuestionSession.explains(subject: nil, part: nil, expectsText: false, hasEvidenceAnswer: false) == false)
    }
}
