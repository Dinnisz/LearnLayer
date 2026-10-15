import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct SolutionProviderRouteTests {
    #if DEBUG
    private final class CallCount: @unchecked Sendable { var value = 0 }
    #endif
    private func reading(_ reason: String = "commentary") -> RouteDecision.Classification {
        RouteDecision.Classification(kind: "reading", needsStrong: false, reason: reason)
    }

    @Test func fastOnlyWhenTheClassifierSaysReading() {
        let essay = "Explica o impacto da revolução de 1820, a partir do documento n.º 2."
        let fast = RouteDecision.decide(classification: reading("commentary on a text"), subject: "História A")
        #expect(fast.needsStrongModel == false)
        #expect(fast.kind == "reading")
        #expect(fast.reason == "commentary on a text")

        #expect(RouteDecision.decide(classification: reading(), subject: "Filosofia").needsStrongModel == false)
        #expect(RouteDecision.decide(classification: nil, subject: "História A").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: nil, subject: "História A").reason == "classifier failed")

        let calculation = RouteDecision.Classification(kind: "calculation", needsStrong: true, reason: "a numeric result")
        #expect(RouteDecision.decide(classification: calculation, subject: "História A").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: calculation, subject: "História A").kind == "calculation")

        let figure = RouteDecision.Classification(kind: "figure_data", needsStrong: true, reason: "read the graph")
        #expect(RouteDecision.decide(classification: figure).kind == "figure_data")
        let mixed = RouteDecision.Classification(kind: "mixed", needsStrong: false, reason: "both")
        #expect(RouteDecision.decide(classification: mixed).needsStrongModel == true)
        let flagged = RouteDecision.Classification(kind: "reading", needsStrong: true, reason: "unsure")
        #expect(RouteDecision.decide(classification: flagged, subject: "Filosofia").needsStrongModel == false)
        let statements = RouteDecision.Classification(kind: "reading", needsStrong: true, reason: "afirmações I a V sobre o texto")
        #expect(RouteDecision.decide(classification: statements, subject: "Português").needsStrongModel == false)
        let cited = RouteDecision.Classification(kind: "reading", needsStrong: true, reason: "a calculation is required")
        #expect(RouteDecision.decide(classification: cited, subject: "Filosofia").needsStrongModel == true)
        let figureReason = RouteDecision.Classification(kind: "reading", needsStrong: true, reason: "ler o gráfico")
        #expect(RouteDecision.decide(classification: figureReason).needsStrongModel == true)

        #expect(RouteDecision.hardOverride(groupText: essay) == nil)
        #expect(RouteDecision.decide(classification: reading(), subject: nil).needsStrongModel == false)
        _ = essay
    }

    @Test func anEquationOrAUnitSkipsTheClassifierAndIsStrong() {
        #expect(RouteDecision.hardOverride(groupText: "Resolve 2x + 5 = 11.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "计算 \\int_0^1 x^2 \\, dx")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Simplifica x² + 1.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Explain how plants use CO₂.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "On donne P(A) = 0,3.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "On donne P(A).") == nil)
        #expect(RouteDecision.hardOverride(groupText: "f(x)")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Estuda f'(x) = 0.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Calcula x^2 + 1.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Resolve 2x.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Simplifica x2 + 1.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Determine a distância, 5 km.")?.reason == "unit")
        #expect(RouteDecision.hardOverride(groupText: "Calcule a energia libertada, em kJ.")?.reason == "unit")
        #expect(RouteDecision.hardOverride(groupText: "A temperatura é 20 °C.")?.reason == "unit")
        let history = "Decreto-Lei n.º 55/2018. Prova 623/1.ª Fase. Linhas 23 a 27. O valor da moeda em 1820."
        #expect(RouteDecision.hardOverride(groupText: history) == nil)
    }

    @Test func aSubjectCanForceStrongAndNeverFast() {
        let commentary = reading()
        #expect(RouteDecision.decide(classification: commentary, subject: "Mathematics").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: commentary, subject: "Matemática A").reason == "quantitative subject")
        #expect(RouteDecision.decide(classification: commentary, subject: "数学").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: commentary, subject: "Física").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: commentary, subject: "Química").needsStrongModel == true)
        // Biology and Geology: a reading item stays fast, anything else is strong.
        #expect(RouteDecision.decide(classification: commentary, subject: "Biology and Geology").needsStrongModel == false)
        #expect(RouteDecision.decide(classification: commentary, subject: "Biologia e Geologia").reason != "quantitative subject")
        #expect(RouteDecision.decide(classification: commentary, subject: "Geologia").needsStrongModel == false)
        let calculation = RouteDecision.Classification(kind: "calculation", needsStrong: true, reason: "numeric")
        #expect(RouteDecision.decide(classification: calculation, subject: "Biologia e Geologia").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: nil, subject: "Biologia e Geologia").needsStrongModel == true)
        #expect(RouteDecision.decide(classification: commentary, subject: "História A").needsStrongModel == false)
        #expect(RouteDecision.decide(classification: commentary, subject: "Filosofia").needsStrongModel == false)
        #expect(RouteDecision.decide(classification: nil, subject: "History A").needsStrongModel == true)
    }

    @Test func theClassifierJsonIsStrict() {
        let parsed = QuestionClassifier.parse(#"{"kind":"reading","needs_strong":false,"reason":"commentary"}"#)
        #expect(parsed?.kind == "reading")
        #expect(parsed?.needsStrong == false)
        #expect(parsed?.reason == "commentary")
        #expect(parsed?.raw == #"{"kind":"reading","needs_strong":false,"reason":"commentary"}"#)
        #expect(QuestionClassifier.parse("not json") == nil)
        #expect(QuestionClassifier.parse(#"{"kind":"essay","needs_strong":false,"reason":"x"}"#) == nil)
        #expect(QuestionClassifier.parse(#"{"kind":"reading","reason":"x"}"#) == nil)
        #expect(QuestionClassifier.parse("```json\n{\"kind\":\"figure_data\",\"needs_strong\":true,\"reason\":\"graph\"}\n```")?.kind == "figure_data")
    }

    #if DEBUG
    @Test func aMockedClassifierChoosesTheRoute() async {
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        let history = "Explica o impacto da revolução de 1820, linhas 3-5, decreto 55/2018."
        let reading = try? await SolutionProvider.classifiedRoute(groupText: history, images: [], subject: "História A")
        #expect(reading?.needsStrongModel == false)
        #expect(reading?.kind == "reading")
        #expect(reading?.reason == "commentary on a text")

        let philosophy = try? await SolutionProvider.classifiedRoute(groupText: "Comenta a tese do autor.", images: [], subject: "Filosofia")
        #expect(philosophy?.kind == "reading")

        let calls = CallCount()
        QuestionClassifier.mock = { _ in
            calls.value += 1
            return RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary")
        }
        let equation = try? await SolutionProvider.classifiedRoute(groupText: "Resolve 2x + 5 = 11.", images: [], subject: "História A")
        #expect(equation?.reason == "equation")
        #expect(calls.value == 0)
        let port2 = "Compare o ambiente do mercado do peixe em Memorial do Convento (linhas 11 a 16) com o ambiente do mercado da Praça da Figueira em O Ano da Morte de Ricardo Reis (linhas 23 a 27), com base em duas sensações distintas captadas nos dois excertos."
        let comparison = try? await SolutionProvider.classifiedRoute(groupText: port2, images: [], subject: "Português")
        #expect(comparison?.reason == "two texts")
        #expect(calls.value == 0)
        let science = try? await SolutionProvider.classifiedRoute(groupText: "Quem escreveu isto?", images: [], subject: "Mathematics A")
        #expect(science?.reason == "quantitative subject")
        #expect(calls.value == 0)

        QuestionClassifier.mock = { _ in nil }
        let failed = try? await SolutionProvider.classifiedRoute(groupText: "Comente o texto.", images: [], subject: "Filosofia")
        #expect(failed?.needsStrongModel == true)
        #expect(failed?.reason == "classifier failed")
    }
    #endif

    @Test func aFastAnswerThatOnlyPointsAtLinesEscalates() {
        let weak = "devem comparar-se duas sensações identificadas nas linhas 23 a 27"
        #expect(ReadingAnswerCheck.needsEscalation(answer: weak, hasOptions: false))
        let named = "Devem comparar-se o alívio de chegar a casa e a angústia do silêncio, nas linhas 23 a 27."
        #expect(!ReadingAnswerCheck.needsEscalation(answer: named, hasOptions: false))
        let quoted = "«um frio na alma» e «o calor da casa» (linhas 23 a 27)"
        #expect(!ReadingAnswerCheck.needsEscalation(answer: quoted, hasOptions: false))
        #expect(ReadingAnswerCheck.needsEscalation(answer: "Não.", hasOptions: false))
        #expect(!ReadingAnswerCheck.needsEscalation(answer: "C", hasOptions: true))
        #expect(!ReadingAnswerCheck.needsEscalation(answer: "The writer presents loneliness as a chosen exile.", hasOptions: false))
    }

    /// Port 2 named the lines and was long enough to pass the line check, but
    /// told the student to identify and compare instead of naming the sensations.
    @Test func aFastAnswerThatTellsTheStudentToWorkEscalates() {
        let identify = "O aluno deve identificar as sensações do sujeito nas linhas 23 a 27 e o modo como elas se transformam no final do excerto."
        #expect(ReadingAnswerCheck.needsEscalation(answer: identify, hasOptions: false))
        let compare = "Deve comparar-se o que surge nas linhas 23 a 27 com o que o sujeito sente depois, ao longo de todo o excerto apresentado."
        #expect(ReadingAnswerCheck.needsEscalation(answer: compare, hasOptions: false))
        let named = "Devem comparar-se o alívio de chegar a casa e a angústia do silêncio, nas linhas 23 a 27."
        #expect(!ReadingAnswerCheck.needsEscalation(answer: named, hasOptions: false))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "The student should look at the contrast between arriving home and the anguish of silence.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "You should identify the two feelings in lines 23 to 27 and how they change by the end.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "El alumno debe señalar el contraste entre el alivio y la angustia a lo largo del texto.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "L'élève doit relever le contraste entre le soulagement et l'angoisse dans l'extrait.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "Der Schüler soll den Gegensatz zwischen Erleichterung und Angst im Text nennen.",
            hasOptions: false
        ))
        #expect(!ReadingAnswerCheck.needsEscalation(answer: "C", hasOptions: true))
    }

    /// An open question that asks for two sensations, or three examples, needs that many named items.
    @Test func anOpenQuestionThatAsksForItemsNeedsThatMany() {
        let sensations = "Identifica duas sensações presentes nas linhas 23 a 27."
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "O texto apresenta duas sensações.",
            hasOptions: false,
            question: sensations
        ))
        #expect(!ReadingAnswerCheck.needsEscalation(
            answer: "O alívio de chegar a casa e a angústia do silêncio.",
            hasOptions: false,
            question: sensations
        ))
        let imagery = "Give three examples of imagery."
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "The poem uses imagery.",
            hasOptions: false,
            question: imagery
        ))
        #expect(!ReadingAnswerCheck.needsEscalation(
            answer: "The cold, the house, and the silence.",
            hasOptions: false,
            question: imagery
        ))
        #expect(!ReadingAnswerCheck.needsEscalation(
            answer: "The writer presents loneliness as a chosen exile.",
            hasOptions: false,
            question: "Explain the theme."
        ))
    }

    /// Port 2 told the student the comparison should be based on two sensations
    /// that were not in the excerpt, and named none of them.
    @Test func aFastAnswerThatSaysTheExcerptIsMissingEscalates() {
        let dodge = "a comparação deve basear-se em duas sensações distintas captadas nessas linhas, que não se encontram no excerto fornecido para leitura nesta transcrição."
        #expect(ReadingAnswerCheck.needsEscalation(answer: dodge, hasOptions: false))
        let asked = "Compare o ambiente do mercado do peixe em Memorial do Convento (linhas 11 a 16) com o ambiente do mercado da Praça da Figueira em O Ano da Morte de Ricardo Reis (linhas 23 a 27), com base em duas sensações distintas."
        #expect(ReadingAnswerCheck.needsEscalation(answer: dodge, hasOptions: false, question: asked))
        let named = "No mercado do peixe as vendedeiras gritam e cheira a peixe; na Praça da Figueira ouve-se um estrondo e cheira a couve e a sangue."
        #expect(!ReadingAnswerCheck.needsEscalation(answer: named, hasOptions: false, question: asked))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "The sensations are not in the excerpt the question names, so they cannot be listed from these lines.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "Those lines are not in the provided text, so the comparison cannot name either sensation.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "The description of the market is not available in the pages sent with this question.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "O excerto pedido não está disponível nesta transcrição, por isso as sensações ficam por identificar.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "El contraste no se encuentra en el fragmento enviado con la pregunta.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "Le passage demandé ne figure pas dans l'extrait fourni pour cette question.",
            hasOptions: false
        ))
        #expect(ReadingAnswerCheck.needsEscalation(
            answer: "Die beschriebenen Sinneseindrücke stehen nicht im Text, der mit der Frage geschickt wurde.",
            hasOptions: false
        ))
        #expect(!ReadingAnswerCheck.needsEscalation(answer: "C", hasOptions: true))
    }

    /// Comparing two excerpts, or naming pages 2 and 3, uses the strong model and both pages.
    @Test func aComparisonAcrossTwoTextsGoesStrongAndSendsBothPages() {
        let port2 = "Na descrição dos ambientes representados nos dois excertos, ganham relevo os estímulos sensoriais. Compare o ambiente do mercado do peixe em Memorial do Convento (linhas 11 a 16) com o ambiente do mercado da Praça da Figueira em O Ano da Morte de Ricardo Reis (linhas 23 a 27), com base em duas sensações distintas captadas pelos sentidos, relativamente a cada um desses ambientes."
        #expect(RouteDecision.hardOverride(groupText: port2)?.needsStrongModel == true)
        #expect(RouteDecision.hardOverride(groupText: port2)?.reason == "two texts")
        // Item 2 is printed on PDF page 3. Memorial is on page 2.
        #expect(PassagePages.indexesToSend(questionIndex: 2, pageCount: 16, text: port2) == [1, 2])
        #expect(RouteDecision.hardOverride(groupText: "Compare Text A (lines 1 to 4) with Text B (lines 10 to 14).")?.reason == "two texts")
        #expect(RouteDecision.hardOverride(groupText: "Comparez le texte A (lignes 1 à 4) avec le texte B (lignes 10 à 14).")?.reason == "two texts")
        let oneExcerpt = "Releia o primeiro parágrafo do excerto extraído de Memorial do Convento. Explicite o dilema com o qual Baltasar se debate, tendo em conta tanto a sua condição física como a sua condição económica."
        #expect(RouteDecision.hardOverride(groupText: oneExcerpt) == nil)
        #expect(PassagePages.indexesToSend(questionIndex: 2, pageCount: 16, text: oneExcerpt) == [2])
        let sameText = "No excerto compreendido entre «Ricardo Reis rodeou a praça» (linha 27) e «sombra e humidade» (linha 34), o narrador privilegia o ponto de vista de Ricardo Reis."
        #expect(RouteDecision.hardOverride(groupText: sameText) == nil)
        let sameExcerpt = "Compare as linhas 11 a 16 com as linhas 23 a 27 do mesmo excerto."
        #expect(RouteDecision.hardOverride(groupText: sameExcerpt) == nil)
        #expect(PassagePages.referencedPageNumbers(in: "Leia as páginas 2 e 3 antes de responder.") == [2, 3])
        #expect(PassagePages.indexesToSend(questionIndex: 2, pageCount: 16, text: "Veja as páginas 2 e 3.") == [1, 2])
        #expect(PassagePages.referencedPageNumbers(in: "Duração da Prova: 120 minutos. 14 Páginas") == [])
        #expect(PassagePages.referencedPageNumbers(in: "linhas 11 a 16 e linhas 23 a 27") == [])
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

    /// Choice markers, plural suffixes, and a degree read as "o" are not equations.
    /// f(x), 2x, and x^2 still are, and they never reach the classifier.
    #if DEBUG
    @Test func choiceMarkersAndDegreeMarksReachTheClassifier() async {
        let calls = CallCount()
        QuestionClassifier.mock = { _ in
            calls.value += 1
            return RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        let samples = [
            "g (A)",
            "g(A)",
            "desde que essa ação (A) seja",
            "Estado (A)",
            "Estado(A)",
            "nomeadamente (A)",
            "nomeadamente(A)",
            "ocorre (A) (B) (C) (D)",
            "o(s)",
            "gráfico(s)",
            "função(ões)",
            "aluno(es)",
            "carta(as)",
            "livro(os)",
            "20o N",
            "latitude 20º N",
            "Prova 623/1.ª Fase",
            "f(s)",
        ]
        for sample in samples {
            let before = calls.value
            #expect(RouteDecision.hardOverride(groupText: sample) == nil, "counted as an equation: \(sample)")
            let route = try? await SolutionProvider.classifiedRoute(groupText: sample, images: [], subject: "Filosofia")
            #expect(route?.needsStrongModel == false, "\(sample)")
            #expect(calls.value == before + 1, "classifier skipped: \(sample)")
        }
        let formulas = ["f(x)", "Resolve 2x + 1.", "Calcula x^2.", "Simplifica x² + 1."]
        for formula in formulas {
            let before = calls.value
            #expect(RouteDecision.hardOverride(groupText: formula)?.reason == "equation", "\(formula)")
            let route = try? await SolutionProvider.classifiedRoute(groupText: formula, images: [], subject: "Filosofia")
            #expect(route?.reason == "equation", "\(formula)")
            #expect(calls.value == before, "classifier ran for \(formula)")
        }
    }

    @Test func aReadingFlagStillUsesTheFastModel() async {
        let raw = #"{"kind":"reading","needs_strong":true,"reason":"true or false statements I to V about the text"}"#
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(
                kind: "reading", needsStrong: true,
                reason: "true or false statements I to V about the text", raw: raw
            )
        }
        defer { QuestionClassifier.mock = nil }
        let route = try? await SolutionProvider.classifiedRoute(
            groupText: "Classifica as afirmações I, II, III, IV e V.", images: [], subject: "Português"
        )
        #expect(route?.needsStrongModel == false)
        #expect(route?.kind == "reading")
        #expect(route?.classifierJSON == raw)

        let cited = #"{"kind":"reading","needs_strong":true,"reason":"needs a calculation"}"#
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "reading", needsStrong: true, reason: "needs a calculation", raw: cited)
        }
        let strong = try? await SolutionProvider.classifiedRoute(
            groupText: "Classifica as afirmações e calcula.", images: [], subject: "Português"
        )
        #expect(strong?.needsStrongModel == true)
        #expect(strong?.classifierJSON == cited)
    }

    @Test func readingWithReadableTextStaysOnTheFastModel() async {
        let calls = CallCount()
        QuestionClassifier.mock = { _ in
            calls.value += 1
            return RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        let essays = [
            "Comente a atitude do sujeito poético no excerto, fundamentando a sua resposta.",
            "Explique, numa frase, o que é a fotossíntese.",
            "Determine o tema principal do texto.",
            "Name the organelle that produces ATP.",
            "Which statement is correct? A) Paris B) Rome C) Cairo",
            "O equilíbrio químico desloca-se no sentido previsto por Le Chatelier.",
            "Selecione a única opção que permite obter uma afirmação correta. I e II.",
            "Faça corresponder cada elemento da coluna A a um elemento da coluna B.",
            "Répondez en citant l'auteur du texte.",
        ]
        for essay in essays {
            #expect(RouteDecision.hardOverride(groupText: essay) == nil, "\(essay)")
            let route = try? await SolutionProvider.classifiedRoute(groupText: essay, images: [], subject: nil)
            #expect(route?.needsStrongModel == false, "\(essay)")
        }
        #expect(calls.value == essays.count)
    }

    @Test func theSameReadingStaysFastInAnyLanguage() async {
        let essays = [
            "Explain how the writer presents the theme of loneliness.",
            "Explica las causas de la Revolución francesa.",
            "Répondez à la question en vous appuyant sur le texte.",
            "Fasse den Text in drei Sätzen zusammen.",
            "请根据短文回答：作者的观点是什么？",
            "اشرح الفكرة الرئيسية للنص في فقرة واحدة.",
        ]
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        for essay in essays {
            #expect(RouteDecision.hardOverride(groupText: essay) == nil, "\(essay)")
            let route = try? await SolutionProvider.classifiedRoute(groupText: essay, images: [], subject: nil)
            #expect(route?.needsStrongModel == false, "expected fast: \(essay)")
        }
    }

    /// An empty crop or a failed classification is strong. A figure is strong only
    /// when the classifier calls it figure data. A reading label keeps a painting fast.
    @Test func aFigureOrUnreadableTextStartsOnTheStrongModel() async {
        #expect(RouteDecision.hardOverride(groupText: "") == nil)
        #expect(RouteDecision.hardOverride(groupText: "7.") == nil)
        #expect(RouteDecision.hardOverride(groupText: "12") == nil)
        #expect(RouteDecision.decide(classification: nil).reason == "classifier failed")
        let figure = RouteDecision.Classification(kind: "figure_data", needsStrong: true, reason: "read the graph")
        #expect(RouteDecision.decide(classification: figure, subject: "História A").needsStrongModel == true)
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "a manuscript")
        }
        defer { QuestionClassifier.mock = nil }
        let painting = try? await SolutionProvider.classifiedRoute(
            groupText: "Describe the painting in the figure.", images: [], subject: "Philosophy"
        )
        #expect(painting?.needsStrongModel == false)
        QuestionClassifier.mock = { _ in nil }
        let unreadable = try? await SolutionProvider.classifiedRoute(groupText: "7.", images: [], subject: "Filosofia")
        #expect(unreadable?.needsStrongModel == true)
        #expect(unreadable?.reason == "classifier failed")
    }

    @Test func aFormulaMissingFromTheTextStillLooksLikeMath() async {
        #expect(RouteDecision.hardOverride(groupText: "Calcule a energia libertada na reação, em kJ.")?.reason == "unit")
        #expect(RouteDecision.hardOverride(groupText: "Determine o valor da velocidade do bloco, em m/s.")?.reason == "unit")
        #expect(RouteDecision.hardOverride(groupText: "Explain how plants use CO₂.")?.reason == "equation")
        let calls = CallCount()
        QuestionClassifier.mock = { _ in
            calls.value += 1
            return RouteDecision.Classification(kind: "calculation", needsStrong: true, reason: "a numeric result")
        }
        defer { QuestionClassifier.mock = nil }
        let prose = [
            "Determine o afixo do número complexo z.",
            "Estude a função f quanto à monotonia.",
            "Calcule a constante de equilíbrio Kc à temperatura T.",
        ]
        for text in prose {
            #expect(RouteDecision.hardOverride(groupText: text) == nil, "\(text)")
            let route = try? await SolutionProvider.classifiedRoute(groupText: text, images: [], subject: nil)
            #expect(route?.needsStrongModel == true, "\(text)")
            #expect(route?.kind == "calculation", "\(text)")
        }
        #expect(calls.value == prose.count)
        let before = calls.value
        let unit = try? await SolutionProvider.classifiedRoute(groupText: "Calcule a energia, em kJ.", images: [], subject: nil)
        #expect(unit?.reason == "unit")
        #expect(calls.value == before)
    }

    /// A year, a line number, or a percent is not a calculation. A unit still is.
    @Test func anyDigitInTheStemOrTheOptionsStartsOnTheStrongModel() async {
        let prose = [
            "Comente as linhas 3-5 do texto.",
            "The army marched in 1944.",
            "What is 2+3? A) 4 B) 5 C) 6",
            "Nenne 3 Beispiele.",
            "The class average rose by 12%.",
            "Der Wert ist 3,5.",
        ]
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        for text in prose {
            #expect(RouteDecision.hardOverride(groupText: text) == nil, "\(text)")
            let route = try? await SolutionProvider.classifiedRoute(groupText: text, images: [], subject: "História A")
            #expect(route?.needsStrongModel == false, "\(text)")
        }
        #expect(RouteDecision.hardOverride(groupText: "The army marched 5 km in 1944.")?.reason == "unit")
        #expect(RouteDecision.hardOverride(groupText: "Un tren recorre 5 km en 2 h.")?.reason == "unit")
    }

    @Test func formulasAndProbabilityStartOnTheStrongModel() async {
        let equations = [
            "Determine o afixo do número complexo z = 1 + i.",
            "Considere a função f, de domínio ℝ, definida por f(x) = x^2 * exp(-x).",
            "已知 f(x)=x^{2}+1，求 f'(x)。",
            "计算 \\int_0^1 x^2 \\, dx",
            "احسب 2x + 3 = 11",
            "Calcula el límite de (x^2 - 1)/(x - 1) cuando x tiende a 1.",
            "Gegeben ist s = 1/2 at^2. Bestimme die Beschleunigung.",
            "On donne P(A) = 0,3. Calculer P(non A).",
            "Simplifica x² + 1.",
        ]
        for text in equations {
            #expect(RouteDecision.hardOverride(groupText: text)?.reason == "equation", "\(text)")
        }
        let sums = ["Compute 2 - 3.", "求２＋３的值。", "احسب ٢+٣", "محاسبه کنید: ۵+۳", "मान ज्ञात कीजिए: २+३"]
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "calculation", needsStrong: true, reason: "a numeric result")
        }
        defer { QuestionClassifier.mock = nil }
        for text in sums {
            #expect(RouteDecision.hardOverride(groupText: text) == nil, "\(text)")
            let route = try? await SolutionProvider.classifiedRoute(groupText: text, images: [], subject: nil)
            #expect(route?.kind == "calculation", "\(text)")
        }
    }

    @Test func aSubjectCanForceTheStrongModelAndNeverTheFastOne() async {
        let calls = CallCount()
        QuestionClassifier.mock = { _ in
            calls.value += 1
            return RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        let quantitative = ["Mathematics", "Matemática", "数学", "Física", "Física e Química A", "MACS", "Química"]
        for subject in quantitative {
            let before = calls.value
            let route = try? await SolutionProvider.classifiedRoute(groupText: "Who wrote the Principia?", images: [], subject: subject)
            #expect(route?.needsStrongModel == true, "\(subject)")
            #expect(route?.reason == "quantitative subject", "\(subject)")
            #expect(calls.value == before, "\(subject)")
        }
        let readingSubjects = ["History", "História A", "Philosophie", "English", "Biology and Geology", "Biologia e Geologia", "Biologie", "Geologia"]
        for subject in readingSubjects {
            let route = try? await SolutionProvider.classifiedRoute(groupText: "Who wrote the Principia?", images: [], subject: subject)
            #expect(route?.needsStrongModel == false, "\(subject)")
        }
        #expect(calls.value == readingSubjects.count)
        QuestionClassifier.mock = { _ in nil }
        let history = try? await SolutionProvider.classifiedRoute(groupText: "Who wrote the Principia?", images: [], subject: "History")
        #expect(history?.needsStrongModel == true)
        let equation = try? await SolutionProvider.classifiedRoute(groupText: "Resolve 2x + 5 = 11.", images: [], subject: "History")
        #expect(equation?.reason == "equation")
    }

    @Test func aReadingSubjectStaysFastWhenThePageHasYearsOrAFigure() async {
        let history = "Explica o impacto da revolução de 1820, a partir do documento n.º 2."
        #expect(RouteDecision.hardOverride(groupText: history) == nil)
        #expect(RouteDecision.decide(classification: nil, subject: "História A").needsStrongModel == true)
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        for subject in ["História A", "History A", "Filosofia", "Philosophy", "فلسفة"] {
            let route = try? await SolutionProvider.classifiedRoute(groupText: history, images: [Data([1, 2, 3])], subject: subject)
            #expect(route?.needsStrongModel == false, "\(subject)")
            #expect(route?.kind == "reading", "\(subject)")
        }
        let empty = try? await SolutionProvider.classifiedRoute(groupText: "", images: [], subject: "Filosofia")
        #expect(empty?.needsStrongModel == false)
        let painting = try? await SolutionProvider.classifiedRoute(
            groupText: "Describe the painting in the figure.", images: [], subject: "Philosophy"
        )
        #expect(painting?.needsStrongModel == false)
        #expect(RouteDecision.hardOverride(groupText: "Calcula 2/3.") == nil)
        #expect(RouteDecision.hardOverride(groupText: "Determine a distância, 5 km.")?.reason == "unit")
        #expect(RouteDecision.hardOverride(groupText: "Calcule a energia libertada na reação, em kJ.")?.reason == "unit")
        #expect(RouteDecision.hardOverride(groupText: "Explain how plants use CO₂.")?.reason == "equation")
        let math = try? await SolutionProvider.classifiedRoute(groupText: history, images: [], subject: "Mathematics A")
        #expect(math?.reason == "quantitative subject")
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "figure_data", needsStrong: true, reason: "read the graph")
        }
        let graph = try? await SolutionProvider.classifiedRoute(
            groupText: "Determina o valor a partir do gráfico.", images: [], subject: "História A"
        )
        #expect(graph?.needsStrongModel == true)
        #expect(graph?.kind == "figure_data")
        let footnote = "Explica a revolução¹ a partir do manuscrito."
        #expect(RouteDecision.hardOverride(groupText: footnote) == nil)
    }

    @Test func histA623AndFil714WithAManuscriptStayFast() async {
        let history = """
        EXAME FINAL NACIONAL DO ENSINO SECUNDÁRIO
        Prova Escrita de História A
        11.º Ano de Escolaridade
        Decreto-Lei n.º 55/2018, de 6 de julho
        Prova 623/1.ª Fase
        1. Explica o impacto da revolução de 1820, a partir do documento n.° 2.
        Lei n.º 46/86. O texto e/ou a imagem. nomeadamente (A)
        latitude 20o N
        """
        let philosophy = """
        Prova Escrita de Filosofia
        Decreto-Lei n.º 55/2018, de 6 de julho
        Prova 714/1.ª Fase
        3. Comenta a tese do autor a partir do texto. g (A)
        8. desde que essa ação (A) seja legítima.
        9. O Estado (A) não pode.
        """
        #expect(RouteDecision.hardOverride(groupText: history) == nil)
        #expect(RouteDecision.hardOverride(groupText: philosophy) == nil)
        let calls = CallCount()
        QuestionClassifier.mock = { _ in
            calls.value += 1
            return RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        let historyRoute = try? await SolutionProvider.classifiedRoute(groupText: history, images: [Data([9])], subject: "História A")
        #expect(historyRoute?.needsStrongModel == false)
        #expect(historyRoute?.kind == "reading")
        #expect(historyRoute?.reason == "commentary on a text")
        let philosophyRoute = try? await SolutionProvider.classifiedRoute(groupText: philosophy, images: [Data([9])], subject: "Filosofia")
        #expect(philosophyRoute?.needsStrongModel == false)
        #expect(philosophyRoute?.kind == "reading")
        let biology = """
        ocorre (A) (B) (C) (D)
        o(s) gráfico(s) função(ões)
        11. Assinale a opção correta.
        """
        let biologyRoute = try? await SolutionProvider.classifiedRoute(
            groupText: biology, images: [], subject: "Biology and Geology"
        )
        #expect(biologyRoute?.needsStrongModel == false)
        #expect(biologyRoute?.kind == "reading")
        #expect(calls.value == 3)
    }

    @Test func extraPagesDoNotMakeAReadingQuestionStrong() async {
        QuestionClassifier.mock = { _ in
            RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        let essay = "Explain how the writer presents the theme of loneliness."
        let route = try? await SolutionProvider.classifiedRoute(groupText: essay, images: [Data([0x01]), Data([0x02])], subject: "English")
        #expect(route?.needsStrongModel == false)
        #expect(route?.kind == "reading")
    }

    @Test func garbledSymbolsAndSimilarChoicesSkipTheClassifier() async {
        let calls = CallCount()
        QuestionClassifier.mock = { _ in
            calls.value += 1
            return RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary on a text")
        }
        defer { QuestionClassifier.mock = nil }
        let fil3 = #"P, P Q R R" /"#
        let symbols = try? await SolutionProvider.classifiedRoute(groupText: fil3, images: [], subject: "Filosofia")
        #expect(symbols?.needsStrongModel == true)
        #expect(symbols?.reason == "garbled text")
        let fil8 = """
        (A) determinada pelo dever
        (B) conforme ao dever
        """
        let choices = try? await SolutionProvider.classifiedRoute(groupText: fil8, images: [], subject: "Filosofia")
        #expect(choices?.needsStrongModel == true)
        #expect(choices?.reason == "similar options")
        #expect(calls.value == 0)
        let biology = try? await SolutionProvider.classifiedRoute(
            groupText: "Name the organelle that produces ATP.", images: [], subject: "Biology and Geology"
        )
        #expect(biology?.needsStrongModel == false)
        #expect(biology?.kind == "reading")
        #expect(calls.value == 1)
    }
    #endif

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
        #expect(RouteDecision.decide(classification: reading(), subject: history).needsStrongModel == false)
        let philosophy = ExamFileSubject.resolve(explicit: nil, pdfName: "Fil714.pdf")
        #expect(RouteDecision.decide(classification: reading(), subject: philosophy).needsStrongModel == false)
        #expect(RouteDecision.decide(classification: nil, subject: philosophy).needsStrongModel == true)
        let math = ExamFileSubject.resolve(explicit: nil, pdfName: "MatA635.pdf")
        #expect(RouteDecision.decide(classification: reading(), subject: math).needsStrongModel == true)
        #expect(RouteDecision.decide(classification: reading(), subject: math).reason == "quantitative subject")
        let named = ExamFileSubject.resolve(explicit: "Philosophy", pdfName: "MatA635.pdf")
        #expect(RouteDecision.decide(classification: reading(), subject: named).needsStrongModel == false)
        #expect(RouteDecision.hardOverride(groupText: essay) == nil)
    }

    @Test func garbledLogicSymbolsAndNearIdenticalOptionsGoStrong() {
        let fil3 = #"P, P Q R R" /"#
        #expect(RouteDecision.hardOverride(groupText: fil3)?.needsStrongModel == true)
        #expect(RouteDecision.hardOverride(groupText: fil3)?.reason == "garbled text")
        let wrapped = "3. Selecione a fórmula lógica.\n(A) \(fil3)\n(B) o texto apresenta a tese do autor sobre a moral"
        #expect(RouteDecision.hardOverride(groupText: wrapped)?.reason == "garbled text")

        let fil8 = """
        (A) determinada pelo dever
        (B) conforme ao dever
        """
        #expect(RouteDecision.hardOverride(groupText: fil8)?.needsStrongModel == true)
        #expect(RouteDecision.hardOverride(groupText: fil8)?.reason == "similar options")
        #expect(fil8.contains("determinada pelo dever"))
        #expect(fil8.contains("conforme ao dever"))

        let distinct = """
        (A) o alívio de chegar a casa
        (B) a angústia do silêncio
        """
        #expect(RouteDecision.hardOverride(groupText: distinct) == nil)
        #expect(RouteDecision.hardOverride(groupText: "desde que essa ação (A) seja") == nil)
        #expect(RouteDecision.hardOverride(groupText: "ocorre (A) (B) (C) (D)") == nil)
        #expect(RouteDecision.decide(classification: reading(), subject: "Biology and Geology").needsStrongModel == false)
        #expect(RouteDecision.decide(classification: reading(), subject: "Biologia e Geologia").kind == "reading")
        #expect(!RouteDecision.subjectPushesStrong("Geologia"))
        #expect(!RouteDecision.subjectPushesStrong("Biologie"))
        #expect(RouteDecision.subjectPushesStrong("Química"))
        #expect(!RouteDecision.subjectPushesStrong("Filosofia"))
        #expect(!RouteDecision.subjectPushesStrong("História A"))
    }

    @Test func figureLabelsAreNotEquationsAndPHIsACalculation() {
        let faults = """
        6. A figura mostra duas falhas, identificadas por A e 2A.
        Explique a formação da falha 2A a partir do esquema.
        """
        #expect(RouteDecision.hardOverride(groupText: faults) == nil)
        #expect(RouteDecision.hardOverride(groupText: "latitude 20o N") == nil)
        #expect(RouteDecision.hardOverride(groupText: "Resolve 2x + 5 = 11.")?.reason == "equation")
        #expect(RouteDecision.hardOverride(groupText: "Simplifica x2 + 1.")?.reason == "equation")

        let ph = """
        5.1. Calcule o pH da solução.
        (A) o pH da solução aumenta
        (B) o pH da solução diminui
        """
        let route = RouteDecision.hardOverride(groupText: ph)
        #expect(route?.needsStrongModel == true)
        #expect(route?.kind == "calculation")
        #expect(route?.reason == "calculation")

        let reading = """
        (A) determinada pelo dever
        (B) conforme ao dever
        """
        #expect(RouteDecision.hardOverride(groupText: reading)?.reason == "similar options")
        #expect(RouteDecision.hardOverride(groupText: reading)?.kind == "reading")
    }
}
