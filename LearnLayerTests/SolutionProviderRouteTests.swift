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

    @Test func readingWithReadableTextStaysOnTheFastModel() {
        #expect(route("Comente a atitude do sujeito poético no excerto, fundamentando a sua resposta.") == .fast)
        #expect(route("Explique, numa frase, o que é a fotossíntese.") == .fast)
        #expect(route("Determine o tema principal do texto.") == .fast)
        #expect(route("Name the organelle that produces ATP.") == .fast)
        #expect(route("Which statement is correct? A) Paris B) Rome C) Cairo") == .fast)
        #expect(route("O equilíbrio químico desloca-se no sentido previsto por Le Chatelier.") == .fast)
        #expect(route("Selecione a única opção que permite obter uma afirmação correta. I e II.") == .fast)
        #expect(route("Faça corresponder cada elemento da coluna A a um elemento da coluna B.") == .fast)
        #expect(route("Répondez en citant l'auteur du texte.") == .fast)
    }

    @Test func theSameReadingStaysFastInAnyLanguage() {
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
    }

    @Test func aFigureOrUnreadableTextStartsOnTheStrongModel() {
        #expect(route("", figure: true) == .strong)
        #expect(route("") == .strong)
        #expect(route("   ") == .strong)
        #expect(route("7.") == .strong)
        #expect(route("12") == .strong)
        #expect(route("Describe the painting in the figure.", figure: true) == .strong)
        #expect(route("Explain how the writer presents the theme of loneliness.", figure: true) == .strong)
    }

    @Test func aFormulaMissingFromTheTextStillLooksLikeMath() {
        #expect(route("Determine o afixo do número complexo z.") == .strong)
        #expect(route("Estude a função f quanto à monotonia.") == .strong)
        #expect(route("Calcule a energia libertada na reação, em kJ.") == .strong)
        #expect(route("Determine o valor da velocidade do bloco, em m/s.") == .strong)
        #expect(route("Calcule a constante de equilíbrio Kc à temperatura T.") == .strong)
        #expect(route("Explain how plants use CO₂.") == .strong)
    }

    @Test func anyDigitInTheStemOrTheOptionsStartsOnTheStrongModel() {
        #expect(route("Comente as linhas 3-5 do texto.") == .strong)
        #expect(route("The army marched 5 km in 1944.") == .strong)
        #expect(route("What is 2+3? A) 4 B) 5 C) 6") == .strong)
        #expect(route("Nenne 3 Beispiele.") == .strong)
        #expect(route("The class average rose by 12%.") == .strong)
        #expect(route("Der Wert ist 3,5.") == .strong)
        #expect(route("Un tren recorre 5 km en 2 h.") == .strong)
    }

    @Test func formulasAndProbabilityStartOnTheStrongModel() {
        #expect(route("Determine o afixo do número complexo z = 1 + i.") == .strong)
        let study = """
        Considere a função f, de domínio ℝ, definida por f(x) = x^2 * exp(-x).
        Estude a função quanto à monotonia e aos extremos.
        """
        #expect(route(study) == .strong)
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
        #expect(route("Simplifica x² + 1.") == .strong)
        #expect(route("Compute 2 - 3.") == .strong)
    }

    @Test func aSubjectCanForceTheStrongModelAndNeverTheFastOne() {
        #expect(route("Who wrote the Principia?") == .fast)
        #expect(route("Who wrote the Principia?", subject: "Mathematics") == .strong)
        #expect(route("Who wrote the Principia?", subject: "History") == .fast)
        #expect(route("Quem escreveu Os Lusíadas?", subject: "Matemática") == .strong)
        #expect(route("谁写了这本书？", subject: "数学") == .strong)
        #expect(route("谁写了这本书？", subject: "历史") == .fast)
        #expect(route("Name the organelle that produces ATP.", subject: "Biology and Geology") == .strong)
        #expect(route("Name the organelle that produces ATP.", subject: "Biologie") == .strong)
        #expect(route("O equilíbrio químico desloca-se no sentido previsto por Le Chatelier.", subject: "Física e Química A") == .strong)
        #expect(route("Explain how the writer presents the theme of loneliness.", subject: "Physics") == .strong)
        #expect(route("Explain how the writer presents the theme of loneliness.", subject: "English") == .fast)
        #expect(route("Resolve 2x + 5 = 11.", subject: "History") == .strong)
    }

    @Test func extraPagesDoNotMakeAReadingQuestionStrong() {
        let essay = "Explain how the writer presents the theme of loneliness."
        #expect(route(essay, material: true) == .fast)
        #expect(route(essay, choices: true) == .fast)
    }

    @Test func aReplyWithoutConfidenceStillDecodes() throws {
        let missing = #"{"subject":"History","parts":[{"label":"1","asks":"Who?"}]}"#
        let omitted = try JSONDecoder().decode(ProblemSolution.self, from: Data(missing.utf8))
        #expect(omitted.confidence == nil)
        #expect(omitted.parts.count == 1)

        let given = #"{"subject":"Math","confidence":0.4,"parts":[{"label":"1"}]}"#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(given.utf8))
        #expect(solution.confidence == 0.4)
    }
}
