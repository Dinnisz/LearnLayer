import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct SolutionProviderRouteTests {
    @Test func decisionTable() {
        #expect(SolutionProvider.route(dependsOnFigure: true, sendsMaterial: false, isMultipleChoiceWithPages: false) == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: true, isMultipleChoiceWithPages: false) == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: true) == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false) == .fast)
        #expect(SolutionProvider.route(dependsOnFigure: true, sendsMaterial: true, isMultipleChoiceWithPages: true) == .strong)
    }

    @Test func calculationsComplexNumbersAndLongMathsGoToTheStrongModel() {
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: "Determine o afixo do número complexo z = 1 + i.") == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: "Calcule a energia libertada na reação, em kJ.") == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: "Determine o valor da velocidade do bloco, em m/s.") == .strong)
        let study = """
        Considere a função f, de domínio ℝ, definida por f(x) = x^2 * exp(-x).
        Estude a função quanto à monotonia e aos extremos.
        """
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: study) == .strong)
        let long = String(repeating: "A função f tem derivada f'(x) = 2x e o limite pedido é finito. ", count: 12) + "f(x) = x^2."
        #expect(long.count >= 700)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: long) == .strong)
    }

    @Test func chemicalEquilibriumAndSelectOrMatchGoToTheStrongModel() {
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: "Calcule a constante de equilíbrio Kc à temperatura T.") == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: "O equilíbrio químico desloca-se no sentido previsto por Le Chatelier.") == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: "Selecione a única opção que permite obter uma afirmação correta. I e II.") == .strong)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: "Faça corresponder cada elemento da coluna A a um elemento da coluna B.") == .strong)
    }

    @Test func aProseQuestionStaysOnTheFastModel() {
        let comment = "Comente a atitude do sujeito poético no excerto, fundamentando a sua resposta."
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: comment) == .fast)
        #expect(SolutionProvider.route(dependsOnFigure: false, sendsMaterial: false, isMultipleChoiceWithPages: false,
                                       groupText: "Explique, numa frase, o que é a fotossíntese.") == .fast)
        #expect(SolutionProvider.needsStrongModel("Determine o tema principal do texto.") == false)
    }
}
