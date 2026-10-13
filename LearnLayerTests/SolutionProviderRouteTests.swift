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
        #expect(route("Who wrote the Principia?", subject: "MACS") == .strong)
        #expect(route("Who wrote the Principia?", subject: "Philosophie") == .fast)
    }

    /// HistA623 / Fil714 went strong because a year, "n.º", a cited figure, or an
    /// empty crop is not a calculation. A reading subject stays on the fast model
    /// unless the text itself is an equation or a unit.
    @Test func aReadingSubjectStaysFastWhenThePageHasYearsOrAFigure() {
        let history = "Explica o impacto da revolução de 1820, a partir do documento n.º 2."
        #expect(route(history, figure: true, subject: "História A") == .fast)
        #expect(route(history, figure: true, subject: "History A") == .fast)
        #expect(route(history, figure: true) == .strong)
        #expect(route("Comente as linhas 3-5 do texto.", subject: "História A") == .fast)
        #expect(route("The class average rose by 12%.", subject: "History") == .fast)
        #expect(route("", subject: "Filosofia") == .fast)
        #expect(route("", subject: "Philosophy") == .fast)
        #expect(route("   ", subject: "فلسفة") == .fast)
        #expect(route("Describe the painting in the figure.", figure: true, subject: "Philosophy") == .fast)
        #expect(route("Calcula 2+3.", subject: "História A") == .strong)
        #expect(route("Determine a distância, 5 km.", subject: "History A") == .strong)
        #expect(route("Calcule a energia libertada na reação, em kJ.", subject: "Filosofia") == .strong)
        #expect(route("Explain how plants use CO₂.", subject: "Philosophy") == .strong)
        #expect(route("Who wrote the Principia?", subject: "Mathematics A") == .strong)
    }

    @Test func evalSubjectComesFromTheItemOrThePdfName() {
        #expect(ExamFileSubject.inferred(fromFileName: "HistA623.pdf") == "History A")
        #expect(ExamFileSubject.inferred(fromFileName: "Fil714.pdf") == "Philosophy")
        #expect(ExamFileSubject.inferred(fromFileName: "MatA635.pdf") == "Mathematics A")
        #expect(ExamFileSubject.inferred(fromFileName: "MACS11.pdf") == "MACS")
        #expect(ExamFileSubject.inferred(fromFileName: "profile.pdf") == nil)
        #expect(ExamFileSubject.resolve(explicit: "Filosofia", pdfName: "MatA635.pdf") == "Filosofia")
        #expect(ExamFileSubject.resolve(explicit: "  ", pdfName: "HistA623.pdf") == "History A")
        #expect(ExamFileSubject.resolve(explicit: nil, pdfName: "Fil714") == "Philosophy")

        let essay = "Explica o impacto da revolução de 1820, a partir do documento n.º 2."
        let history = ExamFileSubject.resolve(explicit: nil, pdfName: "HistA623.pdf")
        #expect(route(essay, figure: true, subject: history) == .fast)
        let philosophy = ExamFileSubject.resolve(explicit: nil, pdfName: "Fil714.pdf")
        #expect(route("", subject: philosophy) == .fast)
        let math = ExamFileSubject.resolve(explicit: nil, pdfName: "MatA635.pdf")
        #expect(route(essay, subject: math) == .strong)
        let named = ExamFileSubject.resolve(explicit: "Philosophy", pdfName: "MatA635.pdf")
        #expect(route(essay, subject: named) == .fast)
    }

    /// The Mac run of HistA623 item 1 and Fil714 item 3: the detected subjects are
    /// the Portuguese names, and the page carries a manuscript illustration.
    /// The exam header's decree and phase must not count as arithmetic.
    @Test func histA623AndFil714WithAManuscriptStayFast() {
        let history = """
        EXAME FINAL NACIONAL DO ENSINO SECUNDÁRIO
        Prova Escrita de História A
        11.º Ano de Escolaridade
        Decreto-Lei n.º 55/2018, de 6 de julho
        Prova 623/1.ª Fase
        1. Explica o impacto da revolução de 1820, a partir do documento n.° 2.
        Lei n.º 46/86. O texto e/ou a imagem.
        """
        let historyDecision = RouteDecision.decide(groupText: history, dependsOnFigure: true, subject: "História A")
        #expect(historyDecision.needsStrongModel == false)
        #expect(historyDecision.reason == "reading subject, illustration")
        #expect(route(history, figure: true, subject: "História A") == .fast)
        #expect(SolutionProvider.routeReason(dependsOnFigure: true, groupText: history, subject: "História A") == "reading subject, illustration")

        let philosophy = """
        Prova Escrita de Filosofia
        Decreto-Lei n.º 55/2018, de 6 de julho
        Prova 714/1.ª Fase
        3. Comenta a tese do autor a partir do texto.
        """
        let philosophyDecision = RouteDecision.decide(groupText: philosophy, dependsOnFigure: true, subject: "Filosofia")
        #expect(philosophyDecision.needsStrongModel == false)
        #expect(philosophyDecision.reason == "reading subject, illustration")
        #expect(route(philosophy, figure: true, subject: "Filosofia") == .fast)
        #expect(route("", figure: true, subject: "História A") == .fast)
        #expect(route("", figure: true, subject: "Filosofia") == .fast)

        let graph = "Determina o valor a partir do gráfico."
        #expect(route(graph, figure: true, subject: "História A") == .strong)
        #expect(RouteDecision.decide(groupText: graph, dependsOnFigure: true, subject: "História A").reason == "reading subject, figure data")
        #expect(route("Calcula 2/3.", subject: "Filosofia") == .strong)
        #expect(route("A temperatura é 20 °C.", subject: "História A") == .strong)
        #expect(route("Explain how plants use CO₂.", subject: "Filosofia") == .strong)
        let footnote = "Explica a revolução¹ a partir do manuscrito."
        #expect(route(footnote, figure: true, subject: "História A") == .fast)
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
