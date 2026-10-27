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

    /// The language the opener is said in: the explanation's.
    enum Language: String, Sendable, CaseIterable {
        case pt, en
        var locale: String { self == .pt ? "pt-PT" : "en-US" }
    }

    /// English when the student spoke English, or (for words too short to tell) when the subject
    /// is English or the app runs in English. Portuguese otherwise.
    static func language(of transcript: String, subject: String? = nil, appLanguage: String = Locale.preferredLanguages.first ?? "pt-PT") -> Language {
        let text = fold(transcript)
        let pt = hasWord(text, ptMarkers), en = hasWord(text, enMarkers)
        if en && !pt { return .en }
        if pt && !en { return .pt }
        let subjectText = fold(subject ?? "")
        if subjectText.contains("ingles") || subjectText.contains("english") { return .en }
        return appLanguage.lowercased().hasPrefix("en") ? .en : .pt
    }

    private static let ptMarkers = [
        "explica", "explica-me", "explique", "ponto", "passo", "pista", "dica", "percebi", "entendi", "porque", "que", "qual", "como",
        "nao", "isto", "isso", "e", "o", "da", "ola", "tu", "es", "estas", "pergunta", "exercicio", "outra", "melhor", "voce", "teu", "nome",
    ]
    private static let enMarkers = [
        "explain", "point", "step", "hint", "clue", "understand", "why", "what", "how", "which", "this", "question",
        "exercise", "another", "better", "your", "name", "let", "lets", "the", "is", "don", "didn", "it", "give", "you", "hi", "hello", "are", "s",
    ]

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
    static func intent(of transcript: String, questionText: String = "", language: Language = .pt) -> Intent? {
        let text = fold(transcript)
        guard text.contains(where: \.isLetter) else { return nil }
        if let step = StepRequest.parse(transcript) { return .step(step) }
        if language == .en {
            if contains(text, enHintWords) { return .hint }
            if contains(text, enAgainWords) { return .explainAgain }
            if contains(text, ["explain"]) { return .explain }
            if isQuestion(text, interrogatives: enInterrogatives),
               aboutExercise(text, questionText: questionText, words: enExerciseWords, stop: enStopWords) { return .question }
            return nil
        }
        if contains(text, hintWords) { return .hint }
        if contains(text, againWords) { return .explainAgain }
        if contains(text, explainWords) { return .explain }
        if isQuestion(text, interrogatives: interrogatives),
           aboutExercise(text, questionText: questionText, words: exerciseWords, stop: stopWords) { return .question }
        return nil
    }

    /// The line to say for `transcript`, or nil for no opener. `variant` rotates the wording.
    static func line(for transcript: String, questionText: String = "", variant: Int = 0, language: Language = .pt) -> String? {
        guard let intent = intent(of: transcript, questionText: questionText, language: language) else { return nil }
        return line(for: intent, variant: variant, language: language)
    }

    static func line(for intent: Intent, variant: Int = 0, language: Language = .pt) -> String {
        let options: [String]
        if language == .en {
            switch intent {
            case .step(.number(let n)): options = ["Let's go to point \(n).", "Right, point \(n).", "OK, point \(n)."]
            case .step(.last): options = ["Let's go to the last point.", "Right, the last point.", "OK, the last point."]
            case .hint: options = ["Here's just a hint.", "Let me give you a hint.", "Just a hint, then."]
            case .explainAgain: options = ["Let me explain it another way.", "Let's try it another way.", "Let me put it differently."]
            case .explain: options = ["Let's take a look.", "Let's get into it.", "So, let's see."]
            case .question: options = ["Good question, let's see.", "Good question.", "Let's look at that."]
            }
            return options[((variant % options.count) + options.count) % options.count]
        }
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
    static func allLines(for intent: Intent, language: Language = .pt) -> [String] {
        (0..<3).map { line(for: intent, variant: $0, language: language) }
    }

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

    private static let enHintWords = ["hint", "clue", "nudge"]
    private static let enAgainWords = [
        "explain better", "explain it better", "don't understand", "dont understand", "didn't get", "didnt get",
        "don't get", "dont get", "another way", "explain again", "explain it again", "differently", "still confused",
    ]
    private static let enInterrogatives = ["why", "how", "what", "which", "where", "when", "what if", "is it", "does", "do i", "can i"]
    private static let enExerciseWords = [
        "exercise", "question", "answer", "solution", "formula", "equation", "step", "point", "graph", "figure",
        "angle", "option", "calculat", "value", "result", "function", "derivative", "limit", "vector", "force",
        "velocity", "speed", "acceleration", "mass", "energy", "reaction", "ion", "concentration", "triangle",
        "area", "volume", "unit", "sign", "slope", "term", "minus", "plus",
    ]
    private static let enStopWords: Set<String> = [
        "what", "your", "name", "this", "that", "with", "from", "have", "about", "they", "there", "where", "which",
        "when", "doing", "today", "like", "favourite", "favorite", "time", "weather", "are", "you",
    ]

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_PT"))
            .replacingOccurrences(of: "-", with: " ")
    }

    /// Whole words: "is" is not found in "mais".
    private static func hasWord(_ text: String, _ words: [String]) -> Bool {
        let tokens = Set(text.split { !$0.isLetter }.map(String.init))
        return words.contains { tokens.contains(fold($0)) }
    }

    private static func contains(_ text: String, _ words: [String]) -> Bool {
        words.contains { text.contains(fold($0)) }
    }

    private static func isQuestion(_ text: String, interrogatives: [String]) -> Bool {
        if text.contains("?") { return true }
        return interrogatives.contains { text.hasPrefix($0 + " ") || text.contains(" " + $0 + " ") }
    }

    private static func words(_ text: String, stop: Set<String>) -> Set<String> {
        Set(text.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count >= 4 && !stop.contains($0) })
    }

    private static func aboutExercise(_ text: String, questionText: String, words exercise: [String], stop: Set<String>) -> Bool {
        if exercise.contains(where: { text.contains($0) }) { return true }
        // A symbol or number from the exercise: "o que é o x0?", "porque 9,8?"
        if text.contains(where: \.isNumber) && !questionText.isEmpty { return true }
        return !words(text, stop: stop).isDisjoint(with: words(fold(questionText), stop: stop))
    }
}

extension VoiceTutorOpener {
    /// Steps whose "Vamos ao ponto N." lines are recorded in the premium voice.
    static let recordedSteps = 1...8

    /// Every opener line that ships as a premium clip: each intent's three variants.
    static var recordedLines: [String] { recordedLines(language: .pt) }

    static func recordedLines(language: Language) -> [String] {
        var intents: [Intent] = recordedSteps.map { .step(.number($0)) }
        intents += [.step(.last), .hint, .explainAgain, .explain, .question]
        var seen: Set<String> = []
        return intents.flatMap { allLines(for: $0, language: language) }.filter { seen.insert($0).inserted }
    }

    /// The bundled clip's file name (no extension) for `line`: "opener-vamos-ao-ponto-2".
    static func clipName(for line: String, language: Language) -> String {
        let name = clipName(for: line)
        return language == .pt ? name : name.replacingOccurrences(of: "opener-", with: "opener-\(language.rawValue)-")
    }

    static func clipName(for line: String) -> String {
        let folded = line.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_PT"))
        let slug = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) && $0.isASCII ? String($0) : "-" }.joined()
        let parts = slug.split(separator: "-").filter { !$0.isEmpty }
        return "opener-" + parts.joined(separator: "-")
    }
}

/// Opener lines recorded once in the premium pt-PT voice (Joana, ElevenLabs Flash v2.5) and
/// shipped in the app bundle, so the opener sounds like the answer that follows. No key is
/// needed to play them and none is ever bought at run time.
nonisolated enum OpenerClips {
    /// The voice and model the bundled clips were made with.
    static let voice = "nJ5NFqyKb8kn9JBPmo6i"
    static let model = "elevenlabs/eleven-flash-v2.5"

    /// English openers are Kokoro "af_heart" (local, free), the app's English voice: bundled
    /// as AAC in OpenerClips/en and played whatever the speech settings are.
    static func englishClip(for line: String, bundle: Bundle = .main) -> Data? {
        guard let url = bundle.url(forResource: VoiceTutorOpener.clipName(for: line, language: .en), withExtension: "m4a") else { return nil }
        return try? Data(contentsOf: url)
    }

    static func clip(for line: String, voice: String, bundle: Bundle = .main) -> Data? {
        guard voice == Self.voice else { return nil }
        guard let url = bundle.url(forResource: VoiceTutorOpener.clipName(for: line), withExtension: "mp3") else { return nil }
        return try? Data(contentsOf: url)
    }
}
