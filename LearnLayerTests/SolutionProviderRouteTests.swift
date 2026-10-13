import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct SolutionProviderRouteTests {
    private func route(_ text: String, figure: Bool = false, subject: String? = nil, material: Bool = false, choices: Bool = false) -> SolverRoute {
        SolutionProvider.route(
            dependsOnFigure: figure, sendsMaterial: material, isMultipleChoiceWithPages: choices,
            groupText: text, subject: subject
        )
    }

    @Test func aFigureWithNoReadableQuestionStartsOnTheStrongModel() {
        #expect(route("", figure: true) == .strong)
        #expect(route("Describe the painting in the figure.", figure: true) == .fast)
    }

    @Test func extraPagesAndChoicesDoNotChooseTheModel() {
        let essay = "Explain how the writer presents the theme of loneliness."
        #expect(route(essay, material: true) == .fast)
        #expect(route(essay, choices: true) == .fast)
        #expect(route("What is 2+3? A) 4 B) 5 C) 6", choices: true) == .strong)
    }

    @Test func formulasUnitsAndProbabilityStartOnTheStrongModel() {
        #expect(route("Determine o afixo do número complexo z = 1 + i.") == .strong)
        #expect(route("Calcule a energia libertada na reação, em kJ.") == .strong)
        #expect(route("Determine o valor da velocidade do bloco, em m/s.") == .strong)
        let study = """
        Considere a função f, de domínio ℝ, definida por f(x) = x^2 * exp(-x).
        Estude a função quanto à monotonia e aos extremos.
        """
        #expect(route(study) == .strong)
        let long = String(repeating: "A função f tem derivada f'(x) = 2x e o limite pedido é finito. ", count: 12) + "f(x) = x^2."
        #expect(long.count >= 700)
        #expect(route(long) == .strong)
        #expect(route("Calcule a constante de equilíbrio Kc à temperatura T.") == .strong)
        #expect(route("Un tren recorre 5 km en 2 h.") == .strong)
        #expect(route("Compute 2 - 3.") == .strong)
        #expect(route("Simplifica x² + 1.") == .strong)
    }

    @Test func proseChoicesAndRangesStayOnTheFastModel() {
        #expect(route("Comente a atitude do sujeito poético no excerto, fundamentando a sua resposta.") == .fast)
        #expect(route("Explique, numa frase, o que é a fotossíntese.") == .fast)
        #expect(route("Determine o tema principal do texto.") == .fast)
        #expect(route("Which statement is correct? A) Paris B) Rome C) Cairo") == .fast)
        #expect(route("Name the organelle that produces ATP.") == .fast)
        #expect(route("Comente as linhas 3-5 do texto.") == .fast)
        #expect(route("The army marched 5 km in 1944.") == .fast)
        #expect(route("O equilíbrio químico desloca-se no sentido previsto por Le Chatelier.") == .fast)
        #expect(route("Selecione a única opção que permite obter uma afirmação correta. I e II.") == .fast)
        #expect(route("Faça corresponder cada elemento da coluna A a um elemento da coluna B.") == .fast)
        #expect(route("Explain how plants use CO₂.") == .fast)
    }

    @Test func theSameFeaturesRouteInAnyLanguage() {
        let essays = [
            "Explain how the writer presents the theme of loneliness.",
            "Explica las causas de la Revolución francesa.",
            "Répondez à la question en vous appuyant sur le texte.",
            "Fasse den Text in drei Sätzen zusammen.",
            "请根据短文回答：作者的观点是什么？",
            "اشرح الفكرة الرئيسية للنص في فقرة واحدة.",
        ]
        for essay in essays {
            #expect(route(essay) == .fast, "expected fast: \(essay)")
        }
        #expect(route("已知 f(x)=x^{2}+1，求 f'(x)。") == .strong)
        #expect(route("计算 \\int_0^1 x^2 \\, dx") == .strong)
        #expect(route("求２＋３的值。") == .strong)
        #expect(route("احسب 2x + 3 = 11") == .strong)
        #expect(route("احسب ٢+٣") == .strong)
        #expect(route("محاسبه کنید: ۵+۳") == .strong)
        #expect(route("मान ज्ञात कीजिए: २+३") == .strong)
        #expect(route("Calcula el límite de (x^2 - 1)/(x - 1) cuando x tiende a 1.") == .strong)
        #expect(route("Gegeben ist s = 1/2 at^2. Bestimme die Beschleunigung.") == .strong)
        #expect(route("On donne P(A) = 0,3. Calculer P(non A).") == .strong)
    }

    @Test func aSubjectNameIsOnlyAHintBesideAQuantity() {
        #expect(route("Who wrote the Principia?", subject: "Mathematics") == .fast)
        #expect(route("Quem escreveu Os Lusíadas?", subject: "Matemática") == .fast)
        #expect(route("谁写了这本书？", subject: "数学") == .fast)
        #expect(route("Nenne 3 Beispiele.", subject: "Mathematik") == .fast)
        #expect(route("Resolve 2x + 5 = 11.", subject: "History") == .strong)
        #expect(route("The class average rose by 12%.", subject: "AP Calculus") == .strong)
        #expect(route("The class average rose by 12%.", subject: "History") == .fast)
        #expect(route("Der Wert ist 3,5.", subject: "Mathematik") == .strong)
        #expect(route("Der Wert ist 3,5.", subject: "Geschichte") == .fast)
    }

    @Test func lowConfidenceOnTheFastRouteEscalates() {
        #expect(SolutionProvider.shouldEscalate(route: .fast, confidence: 0.4))
        #expect(SolutionProvider.shouldEscalate(route: .fast, confidence: 0.59))
        #expect(!SolutionProvider.shouldEscalate(route: .fast, confidence: 0.6))
        #expect(!SolutionProvider.shouldEscalate(route: .fast, confidence: 0.9))
        #expect(!SolutionProvider.shouldEscalate(route: .fast, confidence: nil))
        #expect(!SolutionProvider.shouldEscalate(route: .strong, confidence: 0.2))
    }

    @Test func aReplyWithoutConfidenceStillDecodes() throws {
        let missing = #"{"subject":"History","parts":[{"label":"1","asks":"Who?"}]}"#
        let omitted = try JSONDecoder().decode(ProblemSolution.self, from: Data(missing.utf8))
        #expect(omitted.confidence == nil)
        #expect(omitted.parts.count == 1)

        let given = #"{"subject":"Math","confidence":0.4,"parts":[{"label":"1"}]}"#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(given.utf8))
        #expect(solution.confidence == 0.4)

        let wrongType = #"{"subject":"Math","confidence":"low","parts":[{"label":"1"}]}"#
        let kept = try JSONDecoder().decode(ProblemSolution.self, from: Data(wrongType.utf8))
        #expect(kept.confidence == nil)
        #expect(kept.subject == "Math")
    }
}
