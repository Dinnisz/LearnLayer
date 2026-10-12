import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct FigureTopicTests {
    @Test func complexFromTheQuestionWords() {
        #expect(FigureTopic.detect(in: "Determine o afixo do número complexo z.") == .complex)
        #expect(FigureTopic.detect(in: "Represente z no plano complexo.") == .complex)
    }

    @Test func spaceFromAnOxyzFrame() {
        #expect(FigureTopic.detect(in: "No referencial o.n. Oxyz, considere o plano.") == .space)
        #expect(FigureTopic.detect(in: "A reta r passa por (1, 0, −2) e (0, 1, 3).") == .space)
    }

    @Test func monotonyAndContinuity() {
        #expect(FigureTopic.detect(in: "Estude a monotonia e os extremos relativos de f.") == .monotony)
        #expect(FigureTopic.detect(in: "Mostre que f é contínua em x = 3.") == .continuity)
    }

    @Test func noMatchIsNil() {
        #expect(FigureTopic.detect(in: "Calcule o valor de 2 + 2.") == nil)
    }

    @Test func trigonometryAndForces() {
        #expect(FigureTopic.detect(in: "No círculo trigonométrico, represente o ângulo de π/3.") == .unitCircle)
        #expect(FigureTopic.detect(in: "Determine o seno e o cosseno do ângulo α.") == .unitCircle)
        #expect(FigureTopic.detect(in: "Um corpo desce um plano inclinado com atrito.") == .inclinedPlane)
        #expect(FigureTopic.detect(in: "Represente as forças que atuam no corpo sobre a rampa.") == .inclinedPlane)
    }

    @Test func aFunctionGraphIsAFunctionTopic() {
        #expect(FigureTopic.detect(in: "Esboce o gráfico da função f definida por f(x) = x^2 - 1.") == .function)
        #expect(FigureTopic.detect(in: "Estude a monotonia da função f.") == .monotony)
    }

    @Test func complexStillWinsOverATrigonometricForm() {
        #expect(FigureTopic.detect(in: "O número complexo z = e^{iθ} tem módulo 1.") == .complex)
    }

    @Test func aTemplateIsDrawnUnlessTheExamAlreadyPrintsTheCurve() {
        let parabola = "Na figura está representada parte do gráfico da função f, uma parábola."
        #expect(FigureTopic.examPrintsCurve(parabola))
        #expect(FigureTopic.shouldDraw(topic: .function, modelAsked: true, questionText: parabola, subjectAllows: true, diagramAid: false) == false)
        #expect(FigureTopic.shouldDraw(topic: .complex, modelAsked: false, questionText: "Determine z².", subjectAllows: true, diagramAid: false))
        #expect(FigureTopic.shouldDraw(topic: .unitCircle, modelAsked: false, questionText: "Represente no círculo trigonométrico.", subjectAllows: true, diagramAid: false))
        #expect(FigureTopic.shouldDraw(topic: .inclinedPlane, modelAsked: false, questionText: "O corpo está sobre o plano inclinado.", subjectAllows: true, diagramAid: false))
        #expect(FigureTopic.shouldDraw(topic: .function, modelAsked: false, questionText: "Esboce o gráfico de f.", subjectAllows: true, diagramAid: false))
        #expect(FigureTopic.shouldDraw(topic: nil, modelAsked: true, questionText: "Um circuito simples.", subjectAllows: true, diagramAid: false))
        #expect(FigureTopic.shouldDraw(topic: .function, modelAsked: true, questionText: "f(x) = x.", subjectAllows: false, diagramAid: true) == false)
        #expect(FigureTopic.examPrintsCurve("Na figura está representado um circuito.") == false)
    }
}
