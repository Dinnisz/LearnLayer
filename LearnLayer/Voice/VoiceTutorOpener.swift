//
//  VoiceTutorOpener.swift
//  LearnLayer
//

import Foundation

/// The few words said the moment a voice turn is sent, chosen here from what the student
/// asked (no model call), so the wait for the reply is not silent. Only for a request that is
/// clearly about the exercise; small talk or anything unclear gets no opener and the mascot
/// stays quiet until the reply.
nonisolated enum VoiceTutorOpener {
    static let locale = "pt-PT"

    enum Intent: Equatable, Sendable {
        /// "explica o ponto 2", "não percebi o passo dois".
        case step(StepRequest)
        /// "dá-me uma pista".
        case hint
        /// "explica melhor", "não percebi".
        case explainAgain
        /// "explica-me", "explica isto".
        case explain
        /// A question about the open exercise.
        case question
    }

    /// The intent of `transcript`, or nil when it is not confidently one of the explanation intents.
    /// `questionText` is the open exercise: a question shares words with it, or names its parts.
    static func intent(of transcript: String, questionText: String = "") -> Intent? {
        let text = fold(transcript)
        guard text.contains(where: \.isLetter) else { return nil }
        if let step = StepRequest.parse(transcript) { return .step(step) }
        if contains(text, hintWords) { return .hint }
        if contains(text, againWords) { return .explainAgain }
        if contains(text, explainWords) { return .explain }
        if isQuestion(text), aboutExercise(text, questionText: questionText) { return .question }
        return nil
    }

    /// The line to say for `transcript`, or nil for no opener. `variant` rotates the wording.
    static func line(for transcript: String, questionText: String = "", variant: Int = 0) -> String? {
        guard let intent = intent(of: transcript, questionText: questionText) else { return nil }
        return line(for: intent, variant: variant)
    }

    static func line(for intent: Intent, variant: Int = 0) -> String {
        let options: [String]
        switch intent {
        case .step(.number(let n)): options = ["Vamos ao ponto \(n).", "Certo, o ponto \(n).", "Olha, o ponto \(n)."]
        case .step(.last): options = ["Vamos ao último ponto.", "Certo, o último ponto.", "Olha, o último ponto."]
        case .hint: options = ["Dou-te só uma pista.", "Vou dar-te uma pista.", "Só uma pista, então."]
        case .explainAgain: options = ["Vou explicar de outra forma.", "Vamos tentar de outra maneira.", "Deixa-me explicar de outro jeito."]
        case .explain: options = ["Vamos lá ver isto.", "Vamos a isto.", "Então vamos ver."]
        case .question: options = ["Boa pergunta, vamos ver.", "Boa pergunta.", "Vamos ver isso."]
        }
        return options[((variant % options.count) + options.count) % options.count]
    }

    /// Every line an opener can say, so their premium clips can be looked up in the cache.
    static func allLines(for intent: Intent) -> [String] { (0..<3).map { line(for: intent, variant: $0) } }

    // MARK: Words

    private static let hintWords = ["pista", "dica", "hint", "so uma ajuda", "um empurrao"]
    private static let againWords = [
        "explica melhor", "explicar melhor", "explique melhor", "nao percebi", "nao entendi", "nao estou a perceber",
        "nao percebo", "outra forma", "outra maneira", "explica outra vez", "explica de novo", "explain better",
    ]
    private static let explainWords = ["explica", "explique", "explicar", "explain"]
    private static let interrogatives = [
        "porque", "porquê", "como", "o que", "que e", "qual", "quais", "quanto", "quanta", "onde", "quando",
        "e se", "sera que", "why", "how", "what",
    ].map(fold)
    /// Words that only come up when talking about an exercise.
    private static let exerciseWords = [
        "exercicio", "pergunta", "questao", "alinea", "resolucao", "resposta", "formula", "equacao", "passo",
        "ponto", "grafico", "figura", "angulo", "opcao", "calcul", "valor", "resultado", "conta", "sinal",
        "derivada", "funcao", "limite", "vetor", "forca", "velocidade", "aceleracao", "massa", "energia",
        "reacao", "ioes", "iao", "concentracao", "soluto", "triangulo", "area", "volume", "unidade", "solucao",
    ]
    private static let stopWords: Set<String> = [
        "para", "como", "porque", "quando", "onde", "qual", "quais", "isto", "isso", "aquilo", "esta", "este",
        "essa", "esse", "teu", "tua", "nome", "voce", "tens", "estas", "esta", "sobre", "entao", "mais", "menos",
        "muito", "pouco", "fazer", "dizer", "ser", "estar", "temos", "tenho", "pode", "podes", "sabes", "gostas",
    ]

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_PT"))
            .replacingOccurrences(of: "-", with: " ")
    }

    private static func contains(_ text: String, _ words: [String]) -> Bool {
        words.contains { text.contains(fold($0)) }
    }

    private static func isQuestion(_ text: String) -> Bool {
        if text.contains("?") { return true }
        return interrogatives.contains { text.hasPrefix($0 + " ") || text.contains(" " + $0 + " ") }
    }

    private static func words(_ text: String) -> Set<String> {
        Set(text.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count >= 4 && !stopWords.contains($0) })
    }

    private static func aboutExercise(_ text: String, questionText: String) -> Bool {
        if exerciseWords.contains(where: { text.contains($0) }) { return true }
        // A symbol or number from the exercise: "o que é o x0?", "porque 9,8?"
        if text.contains(where: \.isNumber) && !questionText.isEmpty { return true }
        return !words(text).isDisjoint(with: words(fold(questionText)))
    }
}
