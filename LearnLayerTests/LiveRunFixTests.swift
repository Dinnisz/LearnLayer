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
}
