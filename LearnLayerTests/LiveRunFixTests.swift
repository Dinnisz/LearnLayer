//
//  LiveRunFixTests.swift
//  LearnLayerTests
//

import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

@Suite struct LiveRunFixTests {
    @Test func bracketsStoredBackwardsReadLeftToRight() {
        let stored = [
            PDFReadingOrder.Glyph(x: 60, y: 100, character: "]"),
            PDFReadingOrder.Glyph(x: 50, y: 100, character: "0"),
            PDFReadingOrder.Glyph(x: 40, y: 100, character: " "),
            PDFReadingOrder.Glyph(x: 30, y: 100, character: ","),
            PDFReadingOrder.Glyph(x: 20, y: 100, character: "1"),
            PDFReadingOrder.Glyph(x: 10, y: 100, character: "-"),
            PDFReadingOrder.Glyph(x: 0, y: 100, character: "["),
        ]
        #expect(PDFReadingOrder.reorder(stored) == "[-1, 0]")
        let prose = [
            PDFReadingOrder.Glyph(x: 0, y: 100, character: "E"),
            PDFReadingOrder.Glyph(x: 8, y: 100, character: "s"),
            PDFReadingOrder.Glyph(x: 14, y: 100, character: "t"),
        ]
        #expect(PDFReadingOrder.reorder(prose) == "Est")
    }

    @Test func aGarbledIntervalUsesTheSolversAsk() {
        let extracted = "2.3. No intervalo , 1 0- 6@ , estude a função."
        #expect(QuestionText.isGarbledMath(extracted))
        #expect(QuestionText.isGarbledMath("2.2. Estude o sinal de f no intervalo ]−∞, 3[.") == false)
        let shown = QuestionText.displayed(extracted: extracted, asks: "Estude a função no intervalo [-1, 0].")
        #expect(shown == "2.3. Estude a função no intervalo [-1, 0].")
        let clean = "2.2. Estude o sinal de f no intervalo ]−∞, 3[."
        #expect(QuestionText.displayed(extracted: clean, asks: "Outra frase.") == clean)
        let glued = "2.3.@- 6 10, ,"
        #expect(QuestionText.isGarbledMath(glued))
        #expect(QuestionText.isGarbledMath("@- 6 10, ,"))
        let transcribed = QuestionText.displayed(
            extracted: glued, asks: "Mostre que a função h tem um zero no intervalo [-1, 0]."
        )
        #expect(transcribed == "2.3. Mostre que a função h tem um zero no intervalo [-1, 0].")
        #expect(!transcribed.contains("@"))
    }

    @Test func aGluedPartIsStillAskedAndShown() throws {
        let text = "2.1. Determine o valor de a.\n2.2. Estude o sinal.\n2.3.@- 6 10, ,"
        #expect(QuestionText.decimalPartLabels(in: text) == ["2.1", "2.2", "2.3"])
        #expect(QuestionText.decimalPartLabels(in: "2.3.1 Isto não é um item.").isEmpty)
        let question = ExamQuestion(
            label: "2.3", group: "2", pageIndex: 0, labelBounds: .zero, bounds: .zero,
            text: "2.3.@- 6 10, ,", groupText: text, groupLabels: ["2.1", "2.2"]
        )
        let session = QuestionSession(question: question)
        #expect(session.partLabels == ["2.1", "2.2", "2.3"])
        let json = #"{"subject":"Matemática","parts":[{"label":"2.1","asks":"a","hint":"","answer":"1","steps":[],"uses":[]},{"label":"2.2","asks":"b","hint":"","answer":"2","steps":[],"uses":[]},{"label":"2.3","asks":"Mostre que h tem um zero em [-1, 0].","hint":"","answer":"existe","steps":[],"uses":[],"cards":[{"title":"Sinal","note":"h(-1) > 0 e h(0) < 0.","latex":"h(x)=4-exp(3*(x+1))+x/2"}]}]}"#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        #if DEBUG
        session.debugShow(solution)
        #expect(session.part?.label == "2.3")
        #expect(session.part?.asks.contains("[-1, 0]") == true)
        #endif
    }

    @Test func theMarkIsPlottedOnTheFunctionItNames() {
        let template = IllustrationTemplate(
            kind: .function,
            f: "4 - exp(3*(x+1)) - x/2",
            g: "4 - exp(3*(x+1)) + x/2",
            xMin: -1, xMax: 0,
            marks: [
                .init(x: "-1", text: "g(-1) = 5/2 > 0"),
                .init(x: "0", text: "g(0) = 4 - exp(3) < 0"),
            ]
        )
        let compiled = template.compile(language: "English")
        #expect(compiled.disagreements.isEmpty)
        let labels = compiled.elements.filter { $0.kind == .label }.compactMap(\.text)
        #expect(labels.contains { $0.contains("5/2") && $0.contains("2.5") })
        #expect(!labels.contains { $0.contains("3.5") })
        let white = compiled.elements.first { $0.kind == .curve && $0.color == "white" }
        // x is rewritten as (s) on the curve. g is "+ (s)/2"; f is "- (s)/2".
        #expect(white?.curveY?.contains("+ (s)/2") == true)
        #expect(white?.curveY?.contains("- (s)/2") != true)
        let axis = compiled.elements.first { element in
            guard element.kind == .arrow, let y = Double(element.y ?? ""), let y2 = Double(element.y2 ?? "") else { return false }
            return abs(y - y2) < 0.02
        }
        let name = compiled.elements.first { $0.kind == .label && $0.text == "x" }
        let axisY = Double(axis?.y ?? "") ?? -1
        let nameY = Double(name?.y ?? "") ?? -99
        let nameX = Double(name?.x ?? "") ?? 0
        let tipX = Double(axis?.x2 ?? "") ?? 0
        #expect(abs(nameY - axisY) < 0.9)
        #expect(nameX > tipX - 1.2)
        let points = compiled.elements.filter { $0.kind == .point }
        #expect(points.count >= 3)
    }

    @Test func theEndpointGraphBeatsAWindowThatHidesThem() throws {
        let json = #"""
        {"subject":"Matemática","graph":{"xLabel":"x","yLabel":"f(x)","variable":"x","expression":"x","xMin":-20,"xMax":20,"showsCar":false},
         "parts":[{"label":"2.3","asks":"No intervalo [-1, 0].","hint":"","answer":{"text":"existe"},"cards":[
           {"title":"g","note":"","latex":"g(x)=4-e^{3(x+1)}+\\frac{x}{2}"},
           {"title":"left","note":"","latex":"g(-1)=\\frac{5}{2}>0"},
           {"title":"right","note":"","latex":"g(0)=4-e^{3}<0"},
           {"title":"root","note":"","latex":"g(c)=0"}]}]}
        """#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let question = ExamQuestion(
            label: "2.3", group: "2", pageIndex: 0, labelBounds: .zero, bounds: .zero,
            text: "2.3. Mostre que g tem um zero em [-1, 0].",
            groupText: "2.3. Mostre que g tem um zero em [-1, 0].", groupLabels: ["2.3"]
        )
        #if DEBUG
        let session = QuestionSession(question: question)
        session.debugShow(solution)
        let graph = session.graph
        #expect(graph?.yLabel == "g(x)")
        #expect((graph?.xMin ?? 0) <= -1)
        #expect((graph?.xMax ?? 0) >= 0)
        #expect((graph?.xMax ?? 20) < 5)
        #expect(graph?.marks.contains { $0.role == "crossing" } == true)
        #endif
    }

    @Test func aFormulaUsedByAnotherPartStaysOffThisOne() {
        let json = #"""
        {"subject":"Matemática","formulas":[
          {"name":"Limite notável","latex":"\\lim_{x\\to0}\\frac{e^{x}-1}{x}=1"},
          {"name":"Superfície esférica","latex":"(x-x_0)^2+(y-y_0)^2+(z-z_0)^2=r^2"}
        ],"parts":[
          {"label":"2.3","asks":"Mostre que g tem um zero.","hint":"","steps":[],"answer":{"text":"existe"},
           "cards":[{"title":"Sinal","note":"g(-1) > 0 e g(0) < 0.","latex":"g(x)=4-e^{3(x+1)}+x/2"}]},
          {"label":"4.1","asks":"Qual é o plano?","hint":"","steps":[],"answer":{"text":"(B)"},
           "cards":[{"title":"Normal","note":"O plano perpendicular à reta tem o vetor diretor como normal.","latex":"x+3y-33=0"}]},
          {"label":"4.2","asks":"A esfera.","hint":"","steps":[],"answer":{"text":"r"},
           "cards":[{"title":"Esfera","note":"A superfície esférica.","latex":"(x-x_0)^2+(y-y_0)^2+(z-z_0)^2=r^2"}]}
        ]}
        """#
        let solution = try! JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let bolzano = solution.formulas(for: solution.parts[0]).map(\.name)
        let plane = solution.formulas(for: solution.parts[1]).map(\.name)
        #expect(!bolzano.contains("Limite notável"))
        #expect(!bolzano.contains("Superfície esférica"))
        #expect(!plane.contains("Superfície esférica"))
        #expect(!plane.contains("Limite notável"))
        #expect(solution.formulas(for: solution.parts[2]).map(\.name).contains("Superfície esférica"))
    }

    @Test func anEquationLineKeepsItsOperatorsAndTheStemPrecedesTheOptions() {
        let scrambled = [
            PDFReadingOrder.Glyph(x: 40, y: 100, character: "y"),
            PDFReadingOrder.Glyph(x: 0, y: 100, character: "x"),
            PDFReadingOrder.Glyph(x: 12, y: 102, character: "+"),
            PDFReadingOrder.Glyph(x: 28, y: 100, character: "3"),
            PDFReadingOrder.Glyph(x: 70, y: 100, character: "0"),
            PDFReadingOrder.Glyph(x: 55, y: 101, character: "="),
        ]
        #expect(PDFReadingOrder.assemble(scrambled) == "x+3y=0")
        let split = PDFReadingOrder.assemble([
            .init(x: 0, y: 100, character: "x"),
            .init(x: 10, y: 100, character: "\n"),
            .init(x: 8, y: 108, character: "+"),
            .init(x: 0, y: 0, character: "\n"),
            .init(x: 20, y: 100, character: "3"),
        ])
        #expect(split.contains("+"))
        let stem = "4.1. Qual das equações seguintes define o plano perpendicular à reta (A) x + 3y - 9 = 0 (B) x + 3y - 33 = 0 (C) x + 2y + 2z = 27 (D) x + 2y + 6z = 15 DH e que passa no ponto G?"
        let ordered = PDFReadingOrder.stemBeforeOptions(stem)
        let stemEnd = ordered.range(of: "(A)")!
        let head = ordered[..<stemEnd.lowerBound]
        #expect(head.contains("passa no ponto G?"))
        #expect(!ordered[stemEnd.lowerBound...].contains("passa no ponto"))
    }

    @Test func aSubsetStaysInsideTheSentence() {
        let pieces = NoteMath.pieces("Em [−1,0] ⊂ ]−∞,3] a função é contínua em [−1,0].")
        let math = pieces.filter(\.isMath).map(\.text)
        #expect(math.contains { $0.contains("⊂") && $0.contains("[") })
        #expect(pieces.contains { !$0.isMath && $0.text.contains("contínua") })
    }

    @Test func aSpaceFigureDrawsTheBoxTheVerticesAndTheLine() {
        let figure = SpaceFigure(
            points: [
                .init(name: "A", x: 6, y: 0, z: 0),
                .init(name: "D", x: 6, y: 0, z: 4),
                .init(name: "G", x: 2, y: 5, z: 1),
                .init(name: "H", x: 2, y: 5, z: 6),
            ],
            edges: ["AD", "GH"],
            line: .init(name: nil, point: [0, 0, 0], direction: [1, 0, 0], through: ["D", "H"], step: nil),
            plane: .init(name: "plano", normal: [1, 3, 0], point: [6, 9, 0], through: ["G"], step: nil)
        )
        let drawn = figure.projectedIllustration(title: "4.1")
        let labels = drawn?.elements.filter { $0.kind == .label || $0.kind == .point }.compactMap(\.text) ?? []
        #expect(labels.contains("A"))
        #expect(labels.contains("D"))
        #expect(labels.contains("G"))
        #expect(labels.contains("H"))
        #expect(labels.contains("DH"))
        #expect((drawn?.elements.filter { $0.kind == .line }.count ?? 0) >= 12)
        let checked = figure.validated()
        #expect(checked?.line?.name == "DH")
        #expect(abs((checked?.line?.direction[2] ?? 0) - 2) < 1e-6)
        func spot(_ name: String) -> (Double, Double)? {
            guard let element = drawn?.elements.first(where: { $0.text == name }),
                  let x = Double(element.x ?? ""), let y = Double(element.y ?? "") else { return nil }
            return (x, y)
        }
        if let h = spot("H"), let line = spot("DH") {
            let dx = h.0 - line.0, dy = h.1 - line.1
            #expect((dx * dx + dy * dy).squareRoot() >= 0.5)
        } else {
            #expect(Bool(false))
        }
        if let a = figure.stillDrawing()?.dot("A"), let origin = spot("O") {
            let dx = a.x - origin.0, dy = a.y - origin.1
            #expect((dx * dx + dy * dy).squareRoot() >= 0.3)
        } else {
            #expect(Bool(false))
        }
    }

    @Test func aSignTableIsNotDrawnAgainBesideTheSteps() throws {
        let table = """
        {"variable":"x","points":[{"text":"−∞","value":null},{"text":"0","value":0},{"text":"3","value":3}],
         "rows":[{"name":"x","expression":"x","cells":["","−","0","+","+"]},
                 {"name":"e^{3-x}-1","expression":"exp(3-x)-1","cells":["","+","+","+","0"]},
                 {"name":"f'(x)","expression":"x*(exp(3-x)-1)","cells":["","−","0","+","0"]}]}
        """
        let json = #"{"subject":"Matemática A","parts":[{"label":"2.2","asks":"Monotonia.","answer":{"text":"decrescente"},"answerLatex":"\\text{decrescente em }]\\text{-}\\infty,0]","signTable":"# + table + "}]}"
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let question = ExamQuestion(
            label: "2.2", group: "2", pageIndex: 0, labelBounds: .zero, bounds: .zero,
            text: "2.2. Estude a monotonia.", groupText: "2.2. Estude a monotonia.", groupLabels: ["2.2"]
        )
        #if DEBUG
        let session = QuestionSession(question: question)
        session.debugShow(solution)
        #expect(session.solutionFigure != nil)
        #expect(session.graph == nil)
        #endif
        let plotted = FunctionPlot.graph(question: question.groupText, subject: "Matemática A", part: solution.parts[0])
        #expect(plotted?.expression == "exp(3-x)-1")
    }

    @Test func unusedFormulasStayOffTheStage() {
        let steps = "Deriva-se o primeiro ramo e estuda-se o sinal de f'."
        #expect(FormulaUse.isReferenced(
            name: "Limite notável",
            latex: #"\lim_{x\to0}\frac{e^{x}-1}{x}=1"#,
            in: steps
        ) == false)
        #expect(FormulaUse.isReferenced(
            name: "Regra do produto",
            latex: "(uv)'=u'v+uv'",
            in: "A soma das derivadas dá o declive."
        ) == false)
        #expect(FormulaUse.isReferenced(
            name: "Regra do produto",
            latex: "(uv)'=u'v+uv'",
            in: "Deriva-se com a regra do produto."
        ))
        #expect(FormulaUse.isReferenced(
            name: "Limite notável",
            latex: #"\lim_{x\to0}\frac{e^{x}-1}{x}=1"#,
            in: "Usa-se o limite notável com y = x − 3."
        ))
    }

    @Test func aFigureThatOnlyTouchesCannotChangeSign() {
        let figure = "f' touches the x-axis at -1 and stays below until the origin"
        let answer = "f' changes sign at -1"
        #expect(FigureConsistency.disagreement(figure: figure, answer: answer) != nil)
        let portuguese = "f' toca o eixo dos xx em −1 e permanece abaixo até à origem"
        #expect(FigureConsistency.disagreement(figure: portuguese, answer: "f' muda de sinal em −1") != nil)
        #expect(FigureConsistency.disagreement(
            figure: "f' crosses the x-axis at -1, changing sign from negative to positive",
            answer: answer
        ) == nil)
        #expect(FigureConsistency.disagreement(figure: figure, answer: "o mínimo é f(0)") == nil)
    }

    @Test func geometryDrawsTheParameterLineAndNamesTheCurves() {
        let template = IllustrationTemplate(
            kind: .geometry,
            figurePoints: [
                .init(name: "O", x: "0", y: "0", answer: false),
                .init(name: "C", x: "0", y: "a", answer: false),
            ],
            parameter: .init(name: "a", label: "a", value: 1, min: 0, max: 3),
            circles: [.init(centre: "C", radius: "1+a/2", through: nil)],
            curves: [.init(f: "x^2", xMin: -2, xMax: 2)],
            axes: true
        )
        let compiled = template.compile(language: "Portuguese (Portugal)")
        let texts = compiled.elements.compactMap(\.text)
        #expect(texts.contains("y = a"))
        #expect(texts.contains { $0.contains("r =") && $0.contains("a/2") })
        #expect(texts.contains("circunferência"))
        #expect(texts.contains("parábola"))
        let names = compiled.elements.filter { $0.text == "circunferência" || $0.text == "parábola" }
        #expect(names.allSatisfy { $0.visible == nil })
        #expect(compiled.elements.first { $0.text?.contains("r =") == true }?.visible == "revealed")
        #expect(!compiled.elements.isEmpty)
    }

    @Test func aRejectedFreeFormFallsBackToAFunction() throws {
        let json = #"{"subject":"Física","parts":[{"label":"8.4","asks":"Esboce f.","hint":"","answer":{"text":"f(x)=x^2","expression":"x^2"},"cards":[{"title":"A curva","note":"Uma parábola.","latex":"x^2"}]}]}"#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let part = try #require(solution.parts.first)
        let scene = try #require(IllustrationFallback.scene(groupText: "8.4. Esboce a função f.", part: part, language: "Portuguese (Portugal)"))
        #expect(CompiledIllustration(scene).isDrawable)
        #expect(scene.template?.kind == .function)
        #expect(scene.rejected != true)
    }

    #if DEBUG
    @Test @MainActor func theFirstStageMomentShowsOneStep() throws {
        let json = #"{"subject":"Matemática","parts":[{"label":"2.3","asks":"Estude.","hint":"Olhe o sinal.","answer":"crescente","cards":[{"title":"Um","note":"Primeiro.","latex":""},{"title":"Dois","note":"Segundo.","latex":""},{"title":"Três","note":"Terceiro.","latex":""},{"title":"Quatro","note":"Quarto.","latex":""}]}]}"#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let session = QuestionSession(question: ExamQuestion(
            label: "2.3", group: "2", pageIndex: 0, labelBounds: .zero,
            bounds: .zero, text: "2.3", groupText: "2.3"
        ))
        session.debugShow(solution)
        session.showFirstStep()
        #expect(session.currentStep == 1)
        #expect(session.showsAnswer == false)
        #expect(session.totalSteps == 4)
        session.choose(.solution)
        #expect(session.mode == .solution)
    }
    #endif

    @Test func aProseLineIsNotZippedWithTheLineBelowIt() {
        let glyphs = [
            PDFReadingOrder.Glyph(x: 0, y: 100, character: "Q"),
            PDFReadingOrder.Glyph(x: 8, y: 100, character: "u"),
            PDFReadingOrder.Glyph(x: 16, y: 100, character: "a"),
            PDFReadingOrder.Glyph(x: 24, y: 100, character: "l"),
            PDFReadingOrder.Glyph(x: 32, y: 100, character: " "),
            PDFReadingOrder.Glyph(x: 2, y: 100, character: "d"),
            PDFReadingOrder.Glyph(x: 48, y: 100, character: "a"),
            PDFReadingOrder.Glyph(x: 56, y: 100, character: "s"),
            PDFReadingOrder.Glyph(x: 0, y: 80, character: "("),
            PDFReadingOrder.Glyph(x: 10, y: 80, character: "B"),
            PDFReadingOrder.Glyph(x: 18, y: 80, character: ")"),
            PDFReadingOrder.Glyph(x: 30, y: 80, character: "x"),
            PDFReadingOrder.Glyph(x: 40, y: 80, character: " "),
            PDFReadingOrder.Glyph(x: 48, y: 80, character: "0"),
            PDFReadingOrder.Glyph(x: 56, y: 80, character: "3"),
            PDFReadingOrder.Glyph(x: 64, y: 80, character: "y"),
            PDFReadingOrder.Glyph(x: 72, y: 80, character: "3"),
            PDFReadingOrder.Glyph(x: 80, y: 80, character: "3"),
        ]
        let text = PDFReadingOrder.reorder(glyphs)
        #expect(text.contains("Qual das"))
        #expect(!text.contains("(Q"))
        // The option's glyphs are already in x-order, including y. The space
        // sits between x and 0, so the line is not "(B) x 033".
        #expect(text.contains("(B)x 03y33"))
        let inserted = PDFReadingOrder.inserting(
            [(x: 12, y: 100, text: "+"), (x: 44, y: 80, text: "+")],
            into: glyphs
        )
        let joined = inserted.map(\.character).joined()
        #expect(!joined.contains("u+a"))
        #expect(joined.contains("x +") || joined.contains("x+"))
    }

    @Test func punctuationStaysOnTheFormulaItFollows() {
        let continuity = NoteMath.pieces("g é contínua em [−1, 0] ⊂ ]−∞, 3[, pois nesse intervalo é soma de funções contínuas.")
        #expect(!continuity.contains { $0.text.trimmingCharacters(in: .whitespaces).hasPrefix(",") })
        #expect(continuity.contains { !$0.isMath && $0.text.contains("pois") })
        let conclusion = NoteMath.pieces("Pelo teorema de Bolzano, g tem um zero em ]−1, 0[.")
        #expect(!conclusion.contains { $0.text.trimmingCharacters(in: .whitespaces) == "." })
        #expect(NoteMath.sameSentence(
            "g contínua em [−1,0]",
            "g é contínua em [−1,0] ⊂ ]−∞,3[, pois nesse intervalo é soma de funções contínuas."
        ))
        #expect(NoteMath.sameSentence("x+3y-33=0", "O plano tem equação x + 3y − 33 = 0.") == false)
    }

    @Test func aLongAnswerSplitsIntoClausesAShortOneDoesNot() {
        let study = AnswerLines.clauses(#"\text{decrescente em }]-\infty,0],\ \text{crescente em }[0,3];\ \min f=f(0)=4-e^3"#)
        #expect(study.count == 3)
        #expect(study.contains { $0.contains("decrescente") && !$0.contains(#"\text{crescente"#) })
        #expect(study.contains { $0.contains(#"\text{crescente"#) })
        #expect(study.contains { $0.contains("\\min") })
        let gravity = AnswerLines.clauses(#"g\approx 9{,}1\ \text{m s}^{-2}"#)
        #expect(gravity.count == 1)
        #expect(gravity[0].contains("9"))
    }

    @Test func anAuxiliarySumReplacesTheLineTheModelDrew() throws {
        let json = #"""
        {"subject":"Matemática","parts":[{"label":"2.3","asks":"Mostre que existe um zero em [-1, 0].","hint":"","answer":{"text":"existe"},"cards":[
          {"title":"Definição","note":"Ordenada simétrica da abcissa.","latex":"g(x)=f(x)+x"},
          {"title":"Extremo esquerdo","note":"","latex":"g(-1)=\\frac{5}{2}>0"},
          {"title":"Extremo direito","note":"","latex":"g(0)=4-e^{3}<0"},
          {"title":"Zero","note":"","latex":"g(c)=0"}]}]}
        """#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let part = try #require(solution.parts.first)
        let scene = Illustration(
            title: "2.3", width: 10, height: 6, duration: nil, parameters: [], elements: [],
            template: IllustrationTemplate(
                kind: .function,
                f: "4 - exp(3*(x+1)) - x/2",
                g: "-x",
                xMin: -1.5, xMax: 1,
                marks: [.init(x: "-1", text: "(-1; 3.5)")]
            )
        )
        let drawn = scene.plottingAuxiliarySum(using: part).compilingTemplate(language: "English")
        #expect(drawn.disagreements?.isEmpty != false)
        let curves = drawn.elements.filter { $0.kind == .curve }
        let white = curves.first { $0.color == "white" }
        // g = (f) + x. f contributes "−x/2"; the added x is the last term.
        // The symmetry line y = −x is not a second curve.
        #expect(white?.curveY?.contains("-(s)/2") == true || white?.curveY?.contains("- (s)/2") == true)
        #expect(white?.curveY?.contains("+((s))") == true || white?.curveY?.contains("+(s)") == true || white?.curveY?.contains("+ (s)") == true)
        #expect(!curves.contains { $0.color == "second" })
        let labels = drawn.elements.filter { $0.kind == .label }.compactMap(\.text)
        #expect(labels.contains { $0.contains("5/2") || $0.contains("2.5") })
        #expect(!labels.contains { $0.contains("3.5") })
        let model = ExplanationScript.Graph(
            xLabel: "x", yLabel: "f(x)", variable: "x",
            expression: "4 - exp(3*(x+1)) - x/2",
            xMin: -20, xMax: 20, parameters: [], draggable: nil, area: nil, showsCar: false,
            marks: [], curveStep: nil
        )
        let graph = FunctionPlot.graph(
            question: "Mostre que existe um zero em [-1, 0].",
            subject: "Matemática", part: part, model: model
        )
        #expect(graph?.yLabel == "g(x)")
        #expect((graph?.xMin ?? 0) <= -1)
        #expect((graph?.xMax ?? 0) >= 0)
        #expect((graph?.xMax ?? 20) < 5)
        #expect(graph?.marks.contains { $0.role == "crossing" } == true)
        #expect(graph?.marks.contains { $0.role == "value" } == true)
    }

    @Test func aCancellingLineIsNotPlottedAsG() throws {
        let json = #"""
        {"subject":"Matemática","parts":[{"label":"2.3","asks":"Mostre que existe um zero em [-1, 0].","hint":"","answer":{"text":"existe"},"cards":[
          {"title":"Equação","note":"f(x) = -x equivale a um zero de g.","latex":"g(x)=f(x)+x"},
          {"title":"Esquerda","note":"","latex":"g(-1)=\\frac{5}{2}>0"},
          {"title":"Direita","note":"","latex":"g(0)=4-e^{3}<0"},
          {"title":"Zero","note":"","latex":"g(c)=0"}]}]}
        """#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let part = try #require(solution.parts.first)
        let model = ExplanationScript.Graph(
            xLabel: "x", yLabel: "f(x)", variable: "x",
            expression: "4 - exp(3*(x+1)) - x/2",
            xMin: -20, xMax: 20, parameters: [], draggable: nil, area: nil, showsCar: false,
            marks: [], curveStep: nil
        )
        let graph = try #require(FunctionPlot.graph(
            question: "Mostre que existe um zero em [-1, 0].",
            subject: "Matemática", part: part, model: model
        ))
        let left = try #require(graph.marks.first { abs($0.x + 1) < 1e-6 && $0.role == "value" })
        let right = try #require(graph.marks.first { abs($0.x) < 1e-6 && $0.role == "value" })
        #expect(abs(left.y - 2.5) < 0.05)
        #expect(right.y < -10)
        var wide = graph
        wide.xMin = -2
        wide.xMax = 6
        let window = wide.yRange
        #expect(window.lowerBound < -10)
        #expect(window.upperBound > 2)
        #expect(window.contains(0))
        #expect(window.upperBound - window.lowerBound < 120)
        let drawn = try #require(FunctionGraph.illustration(
            question: "Mostre que existe um zero em [-1, 0].", part: part, model: model, language: "English"
        ))
        #expect(CompiledIllustration(drawn).isDrawable)
        let white = drawn.elements.first { $0.kind == .curve && $0.color == "white" }
        #expect(white?.curveY?.contains("exp") == true)
        #expect(!drawn.elements.contains { $0.kind == .curve && $0.color == "second" })
        let labels = drawn.elements.filter { $0.kind == .label }.compactMap(\.text)
        #expect(labels.contains { $0.contains("5/2") || $0.contains("2.5") })
        #expect(!labels.contains { $0.contains("3.5") })
    }

    @Test func anOptionLineGainsTheMissingOperators() {
        // "(A) x + 3y = 0" with + and = absent, and 3 stored after y.
        let glyphs = [
            PDFReadingOrder.Glyph(x: 0, y: 40, character: "("),
            PDFReadingOrder.Glyph(x: 8, y: 40, character: "A"),
            PDFReadingOrder.Glyph(x: 16, y: 40, character: ")"),
            PDFReadingOrder.Glyph(x: 28, y: 40, character: "x"),
            PDFReadingOrder.Glyph(x: 82, y: 40, character: "y"),
            PDFReadingOrder.Glyph(x: 70, y: 40, character: "3"),
            PDFReadingOrder.Glyph(x: 140, y: 40, character: "0"),
        ]
        let text = PDFReadingOrder.reorder(glyphs).replacingOccurrences(of: " ", with: "")
        #expect(text == "(A)x+3y=0")
    }

    @Test func aMixedNoteReservesALineForTheFormula() {
        let note = "g é contínua em [−1, 0] ⊂ ]−∞, 3[, pois nesse intervalo é soma de funções contínuas."
        let pieces = NoteMath.pieces(note).map { (text: $0.text, isMath: $0.isMath) }
        let narrow = NoteLayout.plan(pieces: pieces, fontSize: 13, width: 150, spacing: 3, lineSpacing: 4)
        #expect(narrow.lineCount >= 2)
        let math = pieces.first { $0.isMath }
        let mathHeight = NoteLayout.pieceSize(text: math?.text ?? " ", isMath: true, fontSize: 13).height
        #expect(narrow.height > mathHeight + 4)
        let words = narrow.places.enumerated().filter { !pieces[$0.offset].isMath }
        let formulas = narrow.places.enumerated().filter { pieces[$0.offset].isMath }
        #expect(!words.isEmpty)
        #expect(!formulas.isEmpty)
        for word in words {
            for formula in formulas {
                let above = word.element.y + word.element.height <= formula.element.y + 0.5
                let below = formula.element.y + formula.element.height <= word.element.y + 0.5
                let left = word.element.x + word.element.width <= formula.element.x + 0.5
                let right = formula.element.x + formula.element.width <= word.element.x + 0.5
                #expect(above || below || left || right)
            }
        }
    }

    @Test func aLongAnswerFitsTheShortStageWithoutScrollingTheShortOne() {
        #expect(PanelFit.scrolls(natural: 316, available: 284) == false)
        #expect(PanelFit.scrolls(natural: 289, available: 284) == false)
        #expect(PanelFit.scrolls(natural: 340, available: 284) == false)
        #expect(PanelFit.scrolls(natural: 316, available: 284, floor: 0.97))
        let fitted = 2.03 * (PanelFit.scale(natural: 316, available: 284) / PanelFit.scale(natural: 316, available: 284, floor: 0.97))
        #expect(fitted >= 1.15)
        let wider = 2.03 * (PanelFit.scale(natural: 340, available: 284) / PanelFit.scale(natural: 340, available: 284, floor: 0.97))
        #expect(wider >= 1.15)
        #expect(PanelFit.compactFloor < 0.97)
        #expect(PanelFit.compactFloor <= 284.0 / 316.0)
        #expect(PanelFit.compactFloor <= 284.0 / 340.0)
    }

    /// Glyph runs from MatA635 page 5 (item 4.1), positions from the PDF and
    /// the symbol subset decoded (+, −, =). Stored out of visual order.
    @Test func theExamOptionGlyphsReadInPlace() {
        let minus = "\u{2212}"
        func glyph(_ x: Double, _ y: Double, _ character: String) -> PDFReadingOrder.Glyph {
            .init(x: x, y: y, character: character)
        }
        var glyphs: [PDFReadingOrder.Glyph] = []
        // (A) 3x − y − 9 = 0
        glyphs += [glyph(102.76, 387, ")"), glyph(95.54, 387, "A"), glyph(92.21, 387, "(")]
        glyphs += [glyph(138.43, 385.3, "y"), glyph(119.27, 385.3, "x")]
        glyphs += [glyph(174.12, 385.9, "0"), glyph(156.18, 385.9, "9"), glyph(112.28, 385.9, "3")]
        glyphs += [glyph(164.81, 385.6, "="), glyph(146.88, 385.6, minus), glyph(127.66, 385.6, minus)]
        // (B) x + 3y − 33 = 0
        glyphs += [glyph(102.75, 408, ")"), glyph(95.53, 408, "B"), glyph(92.20, 408, "(")]
        glyphs += [glyph(137.80, 406.3, "y"), glyph(113.12, 406.3, "x")]
        glyphs += [glyph(179.05, 406.9, "0"), glyph(161.55, 406.9, "3"), glyph(155.56, 406.9, "3"), glyph(130.80, 406.9, "3")]
        glyphs += [glyph(169.74, 406.6, "="), glyph(146.24, 406.6, minus), glyph(121.49, 406.6, "+")]
        // (C) 6x − 2y + 27 = 0
        glyphs += [glyph(102.75, 429, ")"), glyph(95.53, 429, "C"), glyph(92.20, 429, "(")]
        glyphs += [glyph(144.18, 427.3, "y"), glyph(119.27, 427.3, "x")]
        glyphs += [glyph(186.05, 427.9, "0"), glyph(168.15, 427.9, "7"), glyph(162.15, 427.9, "2"), glyph(137.18, 427.9, "2"), glyph(112.27, 427.9, "6")]
        glyphs += [glyph(176.74, 427.6, "="), glyph(152.62, 427.6, "+"), glyph(127.65, 427.6, minus)]
        // (D) 2x + 6y + 15 = 0
        glyphs += [glyph(102.75, 450, ")"), glyph(95.53, 450, "D"), glyph(92.20, 450, "(")]
        glyphs += [glyph(144.18, 448.3, "y"), glyph(119.49, 448.3, "x")]
        glyphs += [glyph(184.65, 448.9, "0"), glyph(167.00, 448.9, "5"), glyph(161.00, 448.9, "1"), glyph(137.18, 448.9, "6"), glyph(112.49, 448.9, "2")]
        glyphs += [glyph(175.34, 448.6, "="), glyph(152.62, 448.6, "+"), glyph(127.87, 448.6, "+")]
        let lines = PDFReadingOrder.assemble(glyphs).split(separator: "\n").map { $0.replacingOccurrences(of: " ", with: "") }
        #expect(lines.contains("(A)3x\(minus)y\(minus)9=0"))
        #expect(lines.contains("(B)x+3y\(minus)33=0"))
        #expect(lines.contains("(C)6x\(minus)2y+27=0"))
        #expect(lines.contains("(D)2x+6y+15=0"))
        // The clause PDFKit left after the options, including the space before "?".
        let stem = "4.1. Qual das equações seguintes define o plano perpendicular à reta (A) 3x − y − 9 = 0 (B) x + 3y − 33 = 0 (C) 6x − 2y + 27 = 0 (D) 2x + 6y + 15 = 0 DH e que passa no ponto G ?"
        let ordered = PDFReadingOrder.stemBeforeOptions(stem)
        let stemEnd = ordered.range(of: "(A)")!
        #expect(ordered[..<stemEnd.lowerBound].contains("passa no ponto G?"))
        #expect(!ordered[stemEnd.lowerBound...].contains("passa no ponto"))
        // The 0 of "= 0" landed between x and y, and the minus glyphs are in place.
        let parked = PDFReadingOrder.assemble([
            glyph(92, 40, "("), glyph(96, 40, "A"), glyph(100, 40, ")"),
            glyph(112, 40, "3"), glyph(119, 40, "x"), glyph(130, 40, "0"),
            glyph(128, 40, minus), glyph(138, 40, "y"), glyph(147, 40, minus), glyph(156, 40, "9"),
        ]).replacingOccurrences(of: " ", with: "")
        #expect(parked == "(A)3x\(minus)y\(minus)9=0")
    }


    @Test func aRectangularBoxDrawsEveryVertexAwayFromTheLineName() {
        let figure = SpaceFigure(
            points: [
                .init(name: "B", x: 0, y: 6, z: 0),
                .init(name: "C", x: 0, y: 6, z: 4),
                .init(name: "G", x: 6, y: 9, z: 0),
            ],
            edges: nil,
            line: .init(name: nil, point: [1, 3, 0], direction: [1, 3, 0], through: ["D", "H"], step: nil),
            plane: .init(name: nil, normal: [1, 3, 0], point: [6, 9, 0], through: ["G"], step: nil)
        )
        let checked = figure.validated()
        let names = Set(checked?.points.map(\.name) ?? [])
        for name in ["A", "B", "C", "D", "E", "F", "G", "H"] {
            #expect(names.contains(name))
        }
        func at(_ name: String) -> Vector3? {
            checked?.points.first { $0.name == name }.map(\.vector)
        }
        if let d = at("D"), let h = at("H") {
            let step = h - d
            #expect(abs(step.z) < 1e-6)
            #expect(abs(step.y - 3 * step.x) < 1e-6)
        } else {
            #expect(Bool(false))
        }
        let drawn = figure.projectedIllustration(title: "4.1")
        let labels = drawn?.elements.filter { $0.kind == .label || $0.kind == .point }.compactMap(\.text) ?? []
        for name in ["A", "B", "C", "D", "E", "F", "G", "H", "DH"] {
            #expect(labels.contains(name))
        }
        func spot(_ name: String) -> (Double, Double)? {
            guard let element = drawn?.elements.first(where: { $0.text == name }),
                  let x = Double(element.x ?? ""), let y = Double(element.y ?? "") else { return nil }
            return (x, y)
        }
        if let line = spot("DH") {
            for name in ["B", "H", "D"] {
                guard let vertex = spot(name) else { #expect(Bool(false)); continue }
                let dx = vertex.0 - line.0, dy = vertex.1 - line.1
                #expect((dx * dx + dy * dy).squareRoot() >= 0.5)
            }
        } else {
            #expect(Bool(false))
        }
    }


    @Test func anEndpointLabelClearsTheCrossingAndTheAxis() {
        let template = IllustrationTemplate(
            kind: .function,
            f: "4 - exp(3*(x+1)) + x/2",
            xMin: -1.25, xMax: 0.25,
            marks: [
                .init(x: "-1", text: "h(-1) = 5/2 > 0"),
                .init(x: "0", text: "h(0) = 4 - exp(3) < 0"),
            ]
        )
        let compiled = template.compile(language: "Portuguese (Portugal)")
        let axis = compiled.elements.first { element in
            guard element.kind == .arrow, let y = Double(element.y ?? ""), let y2 = Double(element.y2 ?? "") else { return false }
            return abs(y - y2) < 0.02
        }
        let axisY = Double(axis?.y ?? "") ?? 0
        let label = compiled.elements.first { $0.kind == .label && ($0.text?.contains("h(0)") == true) }
        let box = TemplateBuilder.labelBox(
            x: Double(label?.x ?? "") ?? 0, y: Double(label?.y ?? "") ?? 0, text: label?.text ?? "", height: 0.62
        )
        #expect(box.maxY < axisY - 0.05 || box.minY > axisY + 0.05)
        // Value marks are accent points too. The crossing is the one on the axis.
        let crossing = compiled.elements
            .filter { $0.kind == .point && $0.color == "accent" }
            .min { lhs, rhs in
                abs((Double(lhs.y ?? "") ?? 0) - axisY) < abs((Double(rhs.y ?? "") ?? 0) - axisY)
            }
        if let x = Double(crossing?.x ?? ""), let y = Double(crossing?.y ?? "") {
            let outside = x < box.minX - 0.05 || x > box.maxX + 0.05 || y < box.minY - 0.05 || y > box.maxY + 0.05
            #expect(outside)
        } else {
            #expect(Bool(false))
        }
    }

    /// The four lines PDFKit actually produced for MatA635 item 4.1, rebuilt
    /// from the content stream (glyph names and text positions).
    @Test func theGarbledExamOptionsRebuildInReadingOrder() {
        let minus = "\u{2212}"
        let shown = """
        (A) 3x y9 0
        (B) x 03 y+33
        (C) 6x 02 y27
        (D) 2x 06 y15
        """
        let restored = PDFReadingOrder.restoringOptions(in: shown, glyphs: Self.matA635OptionGlyphs())
            .replacingOccurrences(of: " ", with: "")
        #expect(restored.contains("(A)3x\(minus)y\(minus)9=0"))
        #expect(restored.contains("(B)x+3y\(minus)33=0"))
        #expect(restored.contains("(C)6x\(minus)2y+27=0"))
        #expect(restored.contains("(D)2x+6y+15=0"))
        #expect(!restored.contains("y90"))
        #expect(!restored.contains("03y"))
        #expect(!restored.contains("02y"))
        #expect(!restored.contains("06y"))
    }

    /// "(A) …" from the page stream: the label, then each font's codes.
    /// Widths are the font's thousandths; `Td` is from the line origin.
    private static func matA635OptionGlyphs() -> [PDFReadingOrder.Glyph] {
        let italic = PDFReadingOrder.ExamFont(first: 30, names: ["y", "x"], widths: [444, 444])
        let symbolA = PDFReadingOrder.ExamFont(first: 30, names: ["g32", "g16"], widths: [549, 549])
        let timesA = PDFReadingOrder.ExamFont(first: 29, names: ["zero", "nine", "three"], widths: [500, 500, 500])
        let timesB = PDFReadingOrder.ExamFont(first: 30, names: ["zero", "three"], widths: [500, 500])
        let symbolB = PDFReadingOrder.ExamFont(first: 29, names: ["g32", "g16", "g14"], widths: [549, 549, 549])
        let timesC = PDFReadingOrder.ExamFont(first: 28, names: ["zero", "seven", "two", "six"], widths: [500, 500, 500, 500])
        let symbolC = PDFReadingOrder.ExamFont(first: 29, names: ["g32", "g14", "g16"], widths: [549, 549, 549])
        let timesD = PDFReadingOrder.ExamFont(first: 27, names: ["zero", "five", "one", "six", "two"], widths: [500, 500, 500, 500, 500])
        let symbolD = PDFReadingOrder.ExamFont(first: 30, names: ["g32", "g14"], widths: [549, 549])
        let label = PDFReadingOrder.ExamFont(
            widths: [40: 333, 65: 722, 66: 667, 67: 722, 68: 722, 41: 333],
            characters: [40: "(", 41: ")", 65: "A", 66: "B", 67: "C", 68: "D"]
        )
        var machine = PDFReadingOrder.TextMachine()
        func option(_ letter: Int, _ y: Double) {
            machine.beginText()
            machine.setFont(label, size: 1)
            machine.setCharacterSpacing(0)
            machine.setMatrix(10, 0, 0, 10, 92.2, y)
            machine.show([40, letter, 41])
        }
        option(65, 444.31)
        machine.beginText()
        machine.setFont(italic, size: 1)
        machine.setCharacterSpacing(1.152)
        machine.setMatrix(12, 0, 0, 12, 119.273, 444.2796)
        machine.show([31, 30])
        machine.setFont(timesA, size: 1)
        machine.setCharacterSpacing(3.159)
        machine.moveLine(tx: -0.583, ty: 0)
        machine.show([31, 30])
        machine.setCharacterSpacing(0)
        machine.moveLine(tx: 5.154, ty: 0)
        machine.show([29])
        machine.setFont(symbolA, size: 1)
        machine.setCharacterSpacing(1.053)
        machine.moveLine(tx: -3.872, ty: -0.005)
        machine.show([31, 31])
        machine.setCharacterSpacing(0)
        machine.moveLine(tx: 3.096, ty: -0.003)
        machine.show([30])

        option(66, 423.31)
        machine.beginText()
        machine.setFont(italic, size: 1)
        machine.setCharacterSpacing(1.613)
        machine.setMatrix(12, 0, 0, 12, 113.117, 423.2809)
        machine.show([31, 30])
        machine.beginText()
        machine.setFont(timesB, size: 1)
        machine.setCharacterSpacing(1.563)
        machine.setMatrix(12, 0, 0, 12, 130.805, 423.2809)
        machine.show([31, 31])
        machine.beginText()
        machine.setCharacterSpacing(0.958)
        machine.setMatrix(12, 0, 0, 12, 161.555, 423.2809)
        machine.show([31, 30])
        machine.setFont(symbolB, size: 1)
        machine.setCharacterSpacing(1.514)
        machine.moveLine(tx: -3.339, ty: -0.005)
        machine.show([31, 30])
        machine.setCharacterSpacing(0)
        machine.moveLine(tx: 4.021, ty: -0.003)
        machine.show([29])

        option(67, 402.31)
        machine.beginText()
        machine.setFont(italic, size: 1)
        machine.setCharacterSpacing(1.632)
        machine.setMatrix(12, 0, 0, 12, 119.273, 402.2821)
        machine.show([31, 30])
        machine.beginText()
        machine.setFont(timesC, size: 1)
        machine.setCharacterSpacing(1.576)
        machine.setMatrix(12, 0, 0, 12, 112.273, 402.2821)
        machine.show([31, 30])
        machine.setCharacterSpacing(0)
        machine.moveLine(tx: 4.156, ty: 0)
        machine.show([30, 29])
        machine.beginText()
        machine.setMatrix(12, 0, 0, 12, 186.055, 402.2821)
        machine.show([28])
        machine.setFont(symbolC, size: 1)
        machine.setCharacterSpacing(1.532)
        machine.moveLine(tx: -4.867, ty: -0.005)
        machine.show([31, 30])
        machine.setCharacterSpacing(0)
        machine.moveLine(tx: 4.091, ty: -0.003)
        machine.show([29])

        option(68, 381.31)
        machine.beginText()
        machine.setFont(italic, size: 1)
        machine.setCharacterSpacing(1.613)
        machine.setMatrix(12, 0, 0, 12, 119.4921, 381.2834)
        machine.show([31, 30])
        machine.beginText()
        machine.setFont(timesD, size: 1)
        machine.setCharacterSpacing(1.557)
        machine.setMatrix(12, 0, 0, 12, 112.4921, 381.2834)
        machine.show([31, 30])
        machine.setCharacterSpacing(0)
        machine.moveLine(tx: 4.042, ty: 0)
        machine.show([29, 28])
        machine.adjust(-971)
        machine.show([27])
        machine.beginText()
        machine.setFont(symbolD, size: 1)
        machine.setCharacterSpacing(1.514)
        machine.setMatrix(12, 0, 0, 12, 127.8671, 381.2204)
        machine.show([31, 31])
        machine.setCharacterSpacing(0)
        machine.moveLine(tx: 3.956, ty: -0.003)
        machine.show([30])
        return machine.glyphs
    }

    @Test func anIntervalChainStaysOnePieceAndTheConstantStaysInTheFormula() {
        let placed = NoteLayout.placedSize(estimate: (70, 18), reported: (0, 40))
        #expect(placed.width == 70)
        #expect(placed.height == 40)
        let chain = NoteMath.pieces("Em [−1,0] ⊂ ]−∞,3] a função é contínua.")
        #expect(chain.contains { $0.isMath && $0.text.contains("[−1,0]") && $0.text.contains("⊂") && $0.text.contains("]−∞,3]") })
        #expect(chain.contains { !$0.isMath && $0.text.contains("Em") })
        #expect(chain.contains { !$0.isMath && $0.text.contains("função") })
        let used = NoteMath.pieces("usa-se e³ > 4, pois e > 2")
        #expect(used.contains { $0.isMath && $0.text.contains("e³") && $0.text.contains("4") })
        #expect(used.contains { $0.isMath && $0.text.contains(">") && $0.text.contains("2") && !$0.text.contains("³") })
        #expect(used.contains { !$0.isMath && $0.text.contains("pois") })
        #expect(used.contains { !$0.isMath && $0.text.contains("usa-se") })
    }

    @Test func theOriginIsLabelledOnceBesideA() {
        let figure = SpaceFigure(
            points: [
                .init(name: "B", x: 0, y: 6, z: 0),
                .init(name: "C", x: 0, y: 6, z: 4),
                .init(name: "G", x: 6, y: 9, z: 0),
                .init(name: "O", x: 4, y: 5, z: 2),
            ],
            edges: nil,
            line: .init(name: nil, point: [1, 3, 0], direction: [1, 3, 0], through: ["D", "H"], step: nil),
            plane: nil
        )
        let checked = figure.validated()
        #expect(checked?.points.contains { $0.name == "O" } != true)
        let drawn = figure.projectedIllustration(title: "4.1")
        let marks = drawn?.elements.filter { $0.text == "O" } ?? []
        #expect(marks.count == 1)
        #expect(marks.first?.kind == .label)
        func spot(_ name: String) -> (Double, Double)? {
            guard let element = drawn?.elements.first(where: { $0.text == name }),
                  let x = Double(element.x ?? ""), let y = Double(element.y ?? "") else { return nil }
            return (x, y)
        }
        if let origin = spot("O"), let a = figure.stillDrawing()?.dot("A") {
            let dx = origin.0 - a.x, dy = origin.1 - a.y
            let distance = (dx * dx + dy * dy).squareRoot()
            #expect(distance >= 0.3)
            #expect(distance < 1.2)
        } else {
            #expect(Bool(false))
        }
    }

    /// The live 4.1 reply named only D, H and G, so the stage drew those three
    /// inside the grey bounding box and had no A for the origin label.
    @Test func misplacedModelVerticesAreReplacedByBoxCompletion() {
        let figure = SpaceFigure(
            points: [
                .init(name: "A", x: 2, y: 0, z: 0), .init(name: "B", x: 0, y: 6, z: 0),
                .init(name: "C", x: 0, y: 6, z: 4), .init(name: "D", x: 3, y: 0, z: 4),
                .init(name: "E", x: 1, y: 0, z: 0), .init(name: "F", x: 9, y: 3, z: 0),
                .init(name: "G", x: 6, y: 9, z: 0), .init(name: "H", x: 6, y: 9, z: 4),
            ],
            edges: ["BA", "AF"],
            line: .init(name: nil, point: [2, -3, 4], direction: [1, 3, 0], through: ["D", "H"], step: nil),
            plane: nil
        )
        let checked = try? figure.validated()
        let e = checked?.points.first { $0.name == "E" }
        #expect(e != nil)
        #expect(abs((e?.x ?? 0) - 9) < 1e-5)
        #expect(abs((e?.y ?? 0) - 3) < 1e-5)
        #expect(abs((e?.z ?? 0) - 4) < 1e-5)
        #expect((checked?.edges?.count ?? 0) == 12)
    }

    @Test func aBoxNamedByDHGStillDrawsEveryVertexAndOneOrigin() {
        let figure = SpaceFigure(
            points: [
                .init(name: "D", x: 3, y: 0, z: 4),
                .init(name: "H", x: 6, y: 9, z: 4),
                .init(name: "G", x: 6, y: 9, z: 0),
            ],
            edges: nil,
            line: .init(name: nil, point: [2, -3, 4], direction: [1, 3, 0], through: ["D", "H"], step: nil),
            plane: nil
        )
        let checked = figure.validated()
        func at(_ name: String) -> Vector3? {
            checked?.points.first { $0.name == name }.map(\.vector)
        }
        let expected: [String: Vector3] = [
            "A": Vector3(3, 0, 0), "B": Vector3(0, 6, 0), "C": Vector3(0, 6, 4), "D": Vector3(3, 0, 4),
            "E": Vector3(9, 3, 4), "F": Vector3(9, 3, 0), "G": Vector3(6, 9, 0), "H": Vector3(6, 9, 4),
        ]
        for (name, point) in expected {
            guard let got = at(name) else { #expect(Bool(false)); continue }
            #expect(abs(got.x - point.x) < 1e-6)
            #expect(abs(got.y - point.y) < 1e-6)
            #expect(abs(got.z - point.z) < 1e-6)
        }
        #expect(checked?.points.contains { $0.name == "O" } != true)
        #expect((checked?.edges?.count ?? 0) >= 12)
        let drawn = figure.projectedIllustration(title: "4.1")
        let labels = drawn?.elements.filter { $0.kind == .label || $0.kind == .point }.compactMap(\.text) ?? []
        for name in ["A", "B", "C", "D", "E", "F", "G", "H"] {
            #expect(labels.contains(name))
        }
        let origins = drawn?.elements.filter { $0.text == "O" } ?? []
        #expect(origins.count == 1)
        #expect(origins.first?.kind == .label)
        func spot(_ name: String) -> (Double, Double)? {
            guard let element = drawn?.elements.first(where: { $0.text == name }),
                  let x = Double(element.x ?? ""), let y = Double(element.y ?? "") else { return nil }
            return (x, y)
        }
        if let origin = spot("O"), let a = figure.stillDrawing()?.dot("A") {
            let dx = origin.0 - a.x, dy = origin.1 - a.y
            let distance = (dx * dx + dy * dy).squareRoot()
            #expect(distance >= 0.3)
            #expect(distance < 1.2)
        } else {
            #expect(Bool(false))
        }
        // The paid reply can name DH and still send a direction off that edge.
        let namedLine = SpaceFigure(
            points: figure.points,
            edges: nil,
            line: .init(name: nil, point: [0, 0, 1], direction: [0, 0, 1], through: ["D", "H"], step: nil),
            plane: nil
        )
        let namedNames = Set(namedLine.validated()?.points.map(\.name) ?? [])
        for name in ["A", "B", "C", "E", "F"] {
            #expect(namedNames.contains(name))
        }
        // D, H and G fix the box by themselves; a line through none of them changes nothing.
        let loose = SpaceFigure(
            points: figure.points,
            edges: nil,
            line: .init(name: nil, point: [0, 0, 1], direction: [0, 0, 1], through: nil, step: nil),
            plane: nil
        )
        #expect(Set(loose.validated()?.points.map(\.name) ?? []) == Set(expected.keys))
    }

    /// The box is completed from whichever corners and DH line the reply
    /// sends, by one rule: the corners fix B, A and the edges BG and BC up to
    /// what the right angles settle. Data that fits no box, or a family of
    /// boxes, is drawn as sent.
    @Test func aBoxIsCompletedFromAnyCornersThatFixIt() {
        let truth: [String: Vector3] = [
            "A": Vector3(3, 0, 0), "B": Vector3(0, 6, 0), "C": Vector3(0, 6, 4), "D": Vector3(3, 0, 4),
            "E": Vector3(9, 3, 4), "F": Vector3(9, 3, 0), "G": Vector3(6, 9, 0), "H": Vector3(6, 9, 4),
        ]
        func corners(_ names: [String]) -> [SpaceFigure.Vertex] {
            names.map { .init(name: $0, x: truth[$0]!.x, y: truth[$0]!.y, z: truth[$0]!.z) }
        }
        func drawn(_ names: [String], _ line: SpaceFigure.Line?) -> [String: Vector3] {
            let figure = SpaceFigure(points: corners(names), edges: nil, line: line, plane: nil).validated()
            return Dictionary(figure?.points.map { ($0.name, $0.vector) } ?? [], uniquingKeysWith: { first, _ in first })
        }
        func isTheBox(_ points: [String: Vector3]) -> Bool {
            truth.allSatisfy { name, point in points[name].map { ($0 - point).length < 1e-6 } ?? false }
        }
        let dh = SpaceFigure.Line(name: nil, point: [2, -3, 4], direction: [1, 3, 0], through: ["D", "H"], step: nil)
        let vertical = SpaceFigure.Line(name: nil, point: [0, 0, 1], direction: [0, 0, 1], through: ["D", "H"], step: nil)

        #expect(isTheBox(drawn(["B", "C", "G"], dh)))
        #expect(isTheBox(drawn(["C", "G"], nil)))
        #expect(isTheBox(drawn(["C", "G"], dh)))
        #expect(isTheBox(drawn(["D", "H", "G"], nil)))
        // DH ⟂ BC, and BC is vertical here: a vertical DH fits no box.
        #expect(Set(drawn(["B", "C", "G"], vertical).keys) == ["B", "C", "G"])
        // G and H leave the box free to turn about GH.
        #expect(Set(drawn(["G", "H"], nil).keys) == ["G", "H"])
        // A, D, G, H with AD ∦ GH is no box under this naming.
        let skew = SpaceFigure(
            points: [
                .init(name: "A", x: 6, y: 0, z: 0), .init(name: "D", x: 6, y: 0, z: 4),
                .init(name: "G", x: 2, y: 5, z: 1), .init(name: "H", x: 2, y: 5, z: 6),
            ],
            edges: nil, line: nil, plane: nil
        )
        #expect(Set(skew.validated()?.points.map(\.name) ?? []) == ["A", "D", "G", "H"])
    }

    /// Several boxes can hold the same corners; the even one is the exam's.
    @Test func twoBoxesThroughTheSameCornersPickTheEvenOne() {
        let given: [String: Vector3] = ["D": Vector3(3, 0, 4), "H": Vector3(6, 9, 4), "G": Vector3(6, 9, 0)]
        let box = BoxCompletion.complete(given)
        #expect(abs((box?["B"]?.y ?? 0) - 6) < 1e-6)
        #expect(abs((box?["A"]?.x ?? 0) - 3) < 1e-6)
        let random: [String: Vector3] = ["A": Vector3(2, 0, 0), "B": Vector3(0, 5, 0)]
        #expect(BoxCompletion.complete(random) == nil)
    }

    /// The 2.3 notes as they were read on stage: gaps around the formulas,
    /// step 3 split at the approximation, step 4's first word cut to "C…".
    @Test func theLiveNotesKeepTheFormulasBesideTheWords() {
        let defining = "significa que f(x) = −x. Define-se g(x) = f(x) + x e procura-se"
        let defined = NoteMath.pieces(defining)
        #expect(defined.contains { $0.isMath && $0.text.contains("f(x)") && $0.text.contains("−x") })
        #expect(defined.contains { $0.isMath && $0.text.contains("g(x)") && $0.text.contains("f(x)") && $0.text.contains("+ x") })
        #expect(defined.contains { !$0.isMath && $0.text.contains("significa") })
        #expect(defined.contains { !$0.isMath && $0.text.contains("Define-se") })
        #expect(defined.contains { !$0.isMath && $0.text.contains("procura-se") })
        // Each formula gets the width its image reports: no gap after it.
        for formula in defined where formula.isMath {
            let estimate = NoteLayout.pieceSize(text: formula.text, isMath: true, fontSize: 13)
            let image = max(12, estimate.width * 0.45)
            let placed = NoteLayout.placedSize(estimate: estimate, reported: (image, 18), containerWidth: 520)
            #expect(abs(placed.width - image) < 1e-6)
            #expect(placed.height == 18)
        }
        // Wider than the line, a formula shrinks to it instead of running off.
        let wide = NoteLayout.placedSize(estimate: (70, 18), reported: (640, 22), containerWidth: 520)
        #expect(wide.width == 520)

        // Step 3 reads as written: the approximation is its own aside, whole,
        // and 20,09 keeps its decimal comma ("20, 09" is a list).
        let used = "Usa-se e³ > 4 (e³ ≈ 20,09), pois e > 2"
        let pieces = NoteMath.pieces(used)
        #expect(pieces.map(\.text).joined() == used)
        #expect(pieces.filter(\.isMath).map(\.text) == ["e³ > 4", "(e³ ≈ 20,09),", "e > 2"])
        #expect(NoteMath.latex("(e³ ≈ 20,09),").contains("20{,}09"))
        #expect(LatexText.normalized(NoteMath.latex("(e³ ≈ 20,09)")).contains(#"20\decimalcomma 09"#))

        // A word is placed at its own width, so "Como" is never cut to "C…".
        let conclusion = "Como g(0) < 0 < g(−1), o teorema de Bolzano garante um zero."
        let ending = NoteMath.pieces(conclusion)
        let first = NoteLayout.items(ending).first
        #expect(first == [NoteMath.Piece(isMath: false, text: "Como")])
        let estimate = NoteLayout.pieceSize(text: "Como", isMath: false, fontSize: 13)
        let ideal = estimate.width + 28
        let placed = NoteLayout.placedSize(estimate: estimate, reported: (ideal, 16), containerWidth: 520)
        #expect(placed.width == ideal)
        #expect(ending.contains { $0.isMath && $0.text.contains("g(0)") && $0.text.contains("g(−1)") })
    }
    /// `-stage` re-renders must hit the saved answer when only the drawing changed.
    @Test func aStageRenderReusesTheSavedAnswer() {
        let question = "4.1. Qual das equações define o plano perpendicular à reta DH?"
        let spaced = "4.1.  Qual das equações\ndefine o plano perpendicular à reta DH?"
        let images = [Data(repeating: 1, count: 120_000), Data(repeating: 2, count: 80_000)]
        let otherImages = [Data(repeating: 1, count: 120_400)]
        let stage = SolutionProvider.cacheIdentity(
            groupText: question, figureNote: nil, images: images, route: .strong,
            model: "anthropic/claude-sonnet-5.5", promptVersion: "22", renderingOnly: true
        )
        let same = SolutionProvider.cacheIdentity(
            groupText: spaced, figureNote: nil, images: otherImages, route: .strong,
            model: "anthropic/claude-sonnet-5.5", promptVersion: "22", renderingOnly: true
        )
        #expect(stage == same)
        let otherModel = SolutionProvider.cacheIdentity(
            groupText: question, figureNote: nil, images: images, route: .strong,
            model: "anthropic/claude-haiku-5.5", promptVersion: "22", renderingOnly: true
        )
        let otherPrompt = SolutionProvider.cacheIdentity(
            groupText: question, figureNote: nil, images: images, route: .strong,
            model: "anthropic/claude-sonnet-5.5", promptVersion: "21", renderingOnly: true
        )
        let otherQuestion = SolutionProvider.cacheIdentity(
            groupText: question + " 4.2.", figureNote: nil, images: images, route: .strong,
            model: "anthropic/claude-sonnet-5.5", promptVersion: "22", renderingOnly: true
        )
        #expect(stage != otherModel)
        #expect(stage != otherPrompt)
        #expect(stage != otherQuestion)
        let legacy = SolutionProvider.cacheIdentity(
            groupText: question, figureNote: nil, images: images, route: .strong, renderingOnly: false
        )
        let legacyOtherImages = SolutionProvider.cacheIdentity(
            groupText: question, figureNote: nil, images: otherImages, route: .strong, renderingOnly: false
        )
        #expect(legacy != legacyOtherImages)
        #expect(legacy != stage)
    }
}
