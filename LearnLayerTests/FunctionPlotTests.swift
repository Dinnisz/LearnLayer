import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

@Suite
struct FunctionPlotTests {
    // MARK: "0 ≤ x ≤ 4" and the axes at the origin

    private static let sqrtQuestion = "2. Find the volume of the solid obtained by rotating the region under y = √x, 0 ≤ x ≤ 4, about the x-axis."

    private var sqrtPart: ProblemSolution.Part {
        part(#"{"label":"1","figureTopic":"function","asks":"Calcular o volume do sólido gerado pela rotação, em torno do eixo Ox, da região sob y = √x para 0 ≤ x ≤ 4.","steps":["Método dos discos: V = π∫₀⁴ [f(x)]² dx, com f(x) = √x","V = 8π"],"answer":{"text":"V = 8π","expression":"8*pi"},"answerLatex":"V = 8\\pi"}"#)
    }

    @Test func aChainedInequalityIsTheGraphsWindow() throws {
        let graph = try #require(FunctionPlot.graph(question: Self.sqrtQuestion, subject: "Cálculo", part: sqrtPart))
        // [0, 4] with a little room, not the default [-5, 5].
        #expect(graph.xMin < 0 && graph.xMin >= -0.5)
        #expect(graph.xMax > 4 && graph.xMax <= 4.5)
        #expect(FunctionGraph.chainedIntervals(in: "0 <= x <= 4").first.map { [$0.0, $0.1] } == [0, 4])
        #expect(FunctionGraph.chainedIntervals(in: #"0 \le x \le 2"#).first.map { [$0.0, $0.1] } == [0, 2])
        #expect(FunctionGraph.chainedIntervals(in: "-1 < t < 2,5").first.map { [$0.0, $0.1] } == [-1, 2.5])
        #expect(FunctionGraph.chainedIntervals(in: "x ≤ 4").isEmpty)
    }

    @Test func theYAxisStandsAtZeroSoTheCurveStartsAtTheOrigin() throws {
        let graph = try #require(FunctionPlot.graph(question: Self.sqrtQuestion, subject: "Cálculo", part: sqrtPart))
        #expect(CurveGraphView.yAxisValue(graph) == 0)
        let plot = CurveGraphView.plotRect(in: CGSize(width: 420, height: 380))
        let mapping = PlotMapping(graph: graph, yRange: graph.yRange, plot: plot)
        let origin = mapping.point(x: 0, y: 0)
        let start = mapping.point(x: 0, y: graph.y(at: 0, parameter: 0, expression: try? Expression(graph.expression)))
        #expect(abs(start.x - origin.x) < 0.5 && abs(start.y - origin.y) < 0.5)
        // The axis is near the left edge of the window, not in its middle.
        #expect(origin.x - plot.minX < plot.width * 0.1)
        // A window that misses 0 keeps the axis at its left edge.
        var shifted = graph
        shifted.xMin = 2
        #expect(CurveGraphView.yAxisValue(shifted) == 2)
    }

    @Test func theTicksAreRoundNumbers() {
        #expect(CurveGraphView.ticks(from: -0.25, to: 4.25) == [0, 1, 2, 3, 4])
        #expect(CurveGraphView.ticks(from: -5, to: 5) == [-4, -2, 0, 2, 4])
        #expect(CurveGraphView.tickLabel(3) == "3")
        #expect(CurveGraphView.tickLabel(0.5, language: "pt-PT") == "0,5")
        #expect(CurveGraphView.tickLabel(0.5, language: "en") == "0.5")
        #expect(CurveGraphView.tickLabel(-2, language: "pt-PT").hasSuffix("2"))
    }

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
struct GraphRelevanceTests {
    private func session(label: String, text: String, solution json: String) throws -> QuestionSession {
        let question = ExamQuestion(
            label: label, group: "1", pageIndex: 0, labelBounds: .zero, bounds: .zero,
            text: text, groupText: text, groupLabels: [label]
        )
        let session = QuestionSession(question: question)
        #if DEBUG
        session.debugShow(try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8)))
        #endif
        return session
    }

    @Test func anInductionProofShowsNoCurve() throws {
        let text = #"1.2. Prove, por indução matemática, que \sum_{k=1}^{n} k = \frac{n(n+1)}{2} para todo o n \in \mathbb{N}."#
        let json = #"""
        {"subject":"Matemática A","graph":{"xLabel":"n","yLabel":"S(n)","variable":"n","expression":"n*(n+1)/2","xMin":0,"xMax":10,"showsCar":false},
         "parts":[{"label":"1.2","asks":"Prove por indução.","hint":"","answer":{"text":"Provado por indução.","expression":"n*(n+1)/2"},"steps":[],"uses":[],
          "cards":[{"title":"Base","note":"n = 1","latex":"S(1)=1"},{"title":"Hereditariedade","note":"","latex":"S(n+1)=S(n)+(n+1)"}]}]}
        """#
        #expect(GraphRelevance.isDecorative(text))
        let session = try session(label: "1.2", text: text, solution: json)
        #if DEBUG
        #expect(session.part?.label == "1.2")
        #expect(session.graph == nil)
        #expect(session.hasGraph == false)
        #endif
    }

    @Test func aDerivativeSignWithNoFormulaGetsASketch() throws {
        let text = "2.1. Sabe-se que g'(c) < 0. Justifique que g é decrescente numa vizinhança de c."
        let json = #"""
        {"subject":"Matemática A","parts":[{"label":"2.1","asks":"Justifique que g é decrescente perto de c.","hint":"","answer":{"text":"g é decrescente numa vizinhança de c."},"steps":[],"uses":[],
          "cards":[{"title":"Sinal da derivada","note":"Como g'(c) < 0, g decresce perto de c.","latex":"g'(c)<0"}]}]}
        """#
        #expect(!GraphRelevance.isDecorative(text))
        let session = try session(label: "2.1", text: text, solution: json)
        #if DEBUG
        let graph = try #require(session.graph)
        #expect(session.hasGraph)
        #expect(graph.yLabel == "g(x)")
        let c = try #require(graph.marks.first { $0.label == "c" })
        #expect(graph.y(at: graph.xMin) > graph.y(at: c.x))
        #expect(graph.y(at: c.x) > graph.y(at: graph.xMax))
        #expect(graph.marks.map(\.label) == ["c − δ", "c", "c + δ"])
        #endif
    }

    /// The marks a sketch at a point c needs: c on the x axis, between c − δ and c + δ.
    private func expectNeighbourhood(_ graph: ExplanationScript.Graph, falls: Bool) throws {
        let c = try #require(graph.marks.first { $0.label == "c" })
        #expect(c.role == "crossing")
        #expect(c.y == 0)
        #expect(c.x > graph.xMin && c.x < graph.xMax)
        let left = try #require(graph.marks.first { $0.label == "c − δ" })
        let right = try #require(graph.marks.first { $0.label == "c + δ" })
        #expect(left.x < c.x && c.x < right.x)
        #expect(left.x > graph.xMin && right.x < graph.xMax)
        #expect(abs(graph.y(at: left.x) - left.y) < 1e-9)
        #expect(abs(graph.y(at: right.x) - right.y) < 1e-9)
        if falls {
            #expect(graph.y(at: c.x - 0.1) > graph.y(at: c.x + 0.1))
        } else {
            #expect(graph.y(at: c.x - 0.1) < graph.y(at: c.x + 0.1))
        }
        #expect(GraphRelevance.agrees(graph, falls: falls))
        #expect(!GraphRelevance.agrees(graph, falls: !falls))
    }

    /// CDI question 4: the model drew a curve that rises and then goes flat,
    /// the opposite of g'(c) < 0. The sketch that falls through c replaces it.
    @Test func aModelCurveThatContradictsTheSignGivesWayToTheSketch() throws {
        let text = "4. Mostre que se g' é contínua em c e g'(c) < 0, então g é estritamente decrescente numa vizinhança V_δ(c)."
        let json = #"""
        {"subject":"Matemática A","graph":{"xLabel":"x","yLabel":"g(x)","variable":"x","expression":"2 - 2/(1 + x^2)","xMin":0,"xMax":6,"showsCar":false},
         "parts":[{"label":"4","asks":"Mostre que g é estritamente decrescente perto de c.","hint":"","answer":{"text":"Como g'(c) < 0 e g' é contínua, g' < 0 em V_δ(c), logo g é estritamente decrescente aí."},"steps":[],"uses":[],
          "cards":[{"title":"Sinal da derivada","note":"g'(c) < 0 e g' contínua: g' < 0 numa vizinhança de c.","latex":"g'(c)<0"}]}]}
        """#
        let session = try session(label: "4", text: text, solution: json)
        #if DEBUG
        let graph = try #require(session.graph)
        #expect(graph.expression != "2 - 2/(1 + x^2)")
        #expect(graph.yLabel == "g(x)")
        try expectNeighbourhood(graph, falls: true)
        #endif
    }

    @Test func aPositiveDerivativeAtCRises() throws {
        let text = "4. Mostre que se g' é contínua em c e g'(c) > 0, então g é estritamente crescente numa vizinhança V_δ(c)."
        let json = #"""
        {"subject":"Matemática A","graph":{"xLabel":"x","yLabel":"g(x)","variable":"x","expression":"2/(1 + x^2)","xMin":0,"xMax":6,"showsCar":false},
         "parts":[{"label":"4","asks":"Mostre que g é estritamente crescente perto de c.","hint":"","answer":{"text":"Como g'(c) > 0, g é estritamente crescente numa vizinhança de c."},"steps":[],"uses":[],
          "cards":[{"title":"Sinal da derivada","note":"g'(c) > 0.","latex":"g'(c)>0"}]}]}
        """#
        let session = try session(label: "4", text: text, solution: json)
        #if DEBUG
        let graph = try #require(session.graph)
        #expect(graph.expression != "2/(1 + x^2)")
        try expectNeighbourhood(graph, falls: false)
        #endif
        try expectNeighbourhood(try #require(GraphRelevance.sketch(text)), falls: false)
        try expectNeighbourhood(try #require(GraphRelevance.sketch(text.replacingOccurrences(of: "> 0", with: "< 0"))), falls: true)
    }

    @Test func aModelCurveThatAgreesWithTheSignIsKept() throws {
        let text = "4. Sabe-se que g'(c) < 0. Mostre que g é decrescente perto de c."
        let json = #"""
        {"subject":"Matemática A","graph":{"xLabel":"x","yLabel":"g(x)","variable":"x","expression":"4 - x","xMin":0,"xMax":4,"showsCar":false},
         "parts":[{"label":"4","asks":"Mostre que g é decrescente perto de c.","hint":"","answer":{"text":"g é decrescente perto de c."},"steps":[],"uses":[],
          "cards":[{"title":"Sinal da derivada","note":"g'(c) < 0.","latex":"g'(c)<0"}]}]}
        """#
        let session = try session(label: "4", text: text, solution: json)
        #if DEBUG
        #expect(session.graph?.expression == "4 - x")
        #endif
    }

    @Test func theSignDecidesTheDirection() throws {
        let rises = try #require(GraphRelevance.sketch(#"Como f^{\prime}(x) > 0 em ]0, 2[, f é crescente."#))
        #expect(rises.yLabel == "f(x)")
        #expect(rises.y(at: rises.xMax) > rises.y(at: rises.xMin))
        #expect(rises.marks.isEmpty)
        #expect(GraphRelevance.statedFall("g'(c) < 0") == true)
        #expect(GraphRelevance.statedFall(#"f^{\prime}(x) > 0"#) == false)
        #expect(GraphRelevance.statedFall("O resultado é 3.") == nil)
        // A second derivative is concavity, not this sketch.
        #expect(GraphRelevance.sketch("f''(x) > 0") == nil)
        #expect(GraphRelevance.sketch("O resultado é 3.") == nil)
    }

    @Test func aLimitGetsItsShape() throws {
        let level = try #require(GraphRelevance.sketch(#"\lim_{x \to +\infty} h(x) = 2, logo y = 2 é assíntota."#))
        #expect(level.yLabel == "h(x)")
        #expect(abs(level.y(at: level.xMax) - 2) < 0.1)
        #expect(level.marks.first?.label == "y = 2")
        let wall = try #require(GraphRelevance.sketch("lim x→0 f(x) = +∞"))
        #expect(wall.y(at: 0.1) > wall.y(at: 2))
    }

    @Test func aDerivativeOrLimitInASumIsNotDecoration() {
        #expect(!GraphRelevance.isDecorative(#"\lim_{n \to \infty} \sum_{k=1}^{n} 1/k^2, n \in \mathbb{N}"#))
        #expect(!GraphRelevance.isDecorative("Estude a monotonia da função f(x) = x^2."))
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
