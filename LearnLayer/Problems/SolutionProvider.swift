//
//  SolutionProvider.swift
//  LearnLayer
//

import Foundation
import NaturalLanguage

extension DiskCache where Value == ProblemSolution {
    static let solutions = DiskCache(fileName: "solutions.json", maxEntries: 100)
}

/// Gets the worked solution for a group of exam questions: the fast model
/// first, then, if its physics checks don't all pass, the stronger model,
/// whose answer replaces it in the cache. Uses the mock file in tests.
/// Which model solves a question first.
enum SolverRoute: String {
    case fast, strong
}

enum SolutionProvider {
    /// Keyed by the pages sent too, so a change to which pages go with a
    /// question isn't hidden by an answer saved before it.
    static func key(for groupText: String, figureNote: String?, images: [Data] = [], route: SolverRoute = .fast) -> String {
        DiskCache<ProblemSolution>.key(
            for: (ExplanationProvider.usesMock ? "mock-" : "") + ProblemPrompt.version + route.rawValue, groupText, figureNote ?? "",
            images.isEmpty ? "" : DiskCache<ProblemSolution>.key(for: images.map { String($0.count) }.joined(separator: ","))
        )
    }

    #if DEBUG
    /// The paper evaluation's repeated runs ask the models every time.
    static var bypassCache = false
    /// The paper evaluation can force one route (`-route fast|strong`).
    static var routeOverride: SolverRoute?
    /// `-items`: each question is asked afresh once per run, then saved as
    /// usual, so the parts of one group share that answer as in the reader.
    static var refreshesOnce = false
    private static var refreshed: Set<String> = []

    /// One model's own solution, straight from the pages (no transcription step).
    static func directSolution(groupText: String, labels: [String], images: [Data], model: String) async throws -> ProblemSolution {
        try await request(groupText: groupText, labels: labels, figureNote: nil, images: images, model: model)
    }
    #endif

    static func cached(groupText: String, figureNote: String?, images: [Data] = [], route: SolverRoute = .fast) -> ProblemSolution? {
        #if DEBUG
        if bypassCache { return nil }
        if refreshesOnce, !refreshed.contains(key(for: groupText, figureNote: figureNote, images: images, route: route)) { return nil }
        #endif
        return DiskCache<ProblemSolution>.solutions.cachedScript(for: key(for: groupText, figureNote: figureNote, images: images, route: route))
    }

    /// Which model solves a question first. The stronger model when the
    /// question depends on a figure or on a document printed elsewhere, is
    /// multiple choice read from a page, or is a kind the fast model gets
    /// wrong even with no figure: a calculation, complex numbers, a long
    /// maths item, a chemical equilibrium, or a select/match of several
    /// statements. The fast model otherwise, escalating when its checks fail.
    static func route(
        dependsOnFigure: Bool, sendsMaterial: Bool, isMultipleChoiceWithPages: Bool, groupText: String = ""
    ) -> SolverRoute {
        #if DEBUG
        if let routeOverride { return routeOverride }
        #endif
        if dependsOnFigure || sendsMaterial || isMultipleChoiceWithPages || needsStrongModel(groupText) { return .strong }
        return .fast
    }

    /// True when the fast model should not be the first to answer. Read from
    /// the question's words, before any model is called.
    static func needsStrongModel(_ text: String) -> Bool {
        let folded = text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        if FigureTopic.detect(in: text) == .complex { return true }
        if isChemicalEquilibrium(folded) { return true }
        if isSelectOrMatch(folded) { return true }
        if isLongMaths(text, folded: folded) { return true }
        if isNumericCalculation(folded) { return true }
        return false
    }

    private static func isChemicalEquilibrium(_ folded: String) -> Bool {
        let phrases = [
            "equilibrio quimico", "chemical equilibrium", "equilibre chimique",
            "constante de equilibrio", "equilibrium constant", "constante d'equilibre",
            "le chatelier", "quociente da reacao", "reaction quotient",
            "grau de dissociacao", "grau de ionizacao",
        ]
        if phrases.contains(where: { folded.contains($0) }) { return true }
        let constant = folded.range(of: #"\b(kc|ka|kb|kw|kp)\b"#, options: .regularExpression) != nil
        let chemistry = ["mol", "concentrac", "acido", "base", "ph", "tampao", "reagente", "equilibrio"]
            .contains { folded.contains($0) }
        return constant && chemistry
    }

    private static func isSelectOrMatch(_ folded: String) -> Bool {
        let asksForChoice = folded.range(
            of: #"\b(selecione|seleciona|selecionar|escolha|escolher|assinale|assinala|select|choose)\b"#,
            options: .regularExpression
        ) != nil
        let statements = folded.contains("afirmac") || folded.contains("statement")
            || folded.range(of: #"\b(i,\s*ii|i e ii|ii e iii|i, ii e iii)\b"#, options: .regularExpression) != nil
        if asksForChoice && statements { return true }
        if asksForChoice && (folded.contains("unica opcao") || folded.contains("opcao correta") || folded.contains("opcoes corretas")
            || folded.contains("select the correct") || folded.contains("which of the following statements")) {
            return true
        }
        if folded.contains("select the correct") || folded.contains("which of the following statements") { return true }
        let matching = [
            "faca corresponder", "faca a correspondencia", "associe cada", "associar cada",
            "emparelhe", "emparelhar", "match each", "faites correspondre",
        ]
        if matching.contains(where: { folded.contains($0) }) { return true }
        let columns = (folded.contains("coluna a") && folded.contains("coluna b"))
            || (folded.contains("column a") && folded.contains("column b"))
        return columns
    }

    private static func isLongMaths(_ original: String, folded: String) -> Bool {
        if folded.range(of: #"\b[fg]\s*\(\s*x\s*\)\s*="#, options: .regularExpression) != nil { return true }
        let markers = [
            "funcao", "derivad", "integral", "limite", "probabilidad", "sucessao", "matriz",
            "vetor", "vector", "logaritm", "exponencial", "trigonometr", "polinomio", "assintot", "primitiv",
        ]
        let hits = markers.reduce(0) { $0 + (folded.contains($1) ? 1 : 0) }
        if hits >= 2 { return true }
        if folded.contains("mostre que") && hits >= 1 { return true }
        return hits >= 1 && original.count >= 700 && folded.contains("=")
    }

    private static func isNumericCalculation(_ folded: String) -> Bool {
        if folded.range(of: #"\b(calcule|calcula|calcular|calculate|calculation)\b"#, options: .regularExpression) != nil {
            return true
        }
        if folded.contains("algarismos significativos") || folded.contains("significant figures") { return true }
        if folded.contains("apresente o resultado") || folded.contains("apresente os resultados") { return true }
        return folded.range(of: #"\bdetermine o valor\b"#, options: .regularExpression) != nil
    }

    /// The first solution (or the saved one), from the route's model: the
    /// stronger one reads the pages itself; the fast one gets the pages too.
    /// With `onPartial`, the reply is streamed and each piece of it passed on
    /// as it arrives (the reply so far, raw JSON).
    static func solution(
        groupText: String, labels: [String], figureNote: String?, images: [Data], route: SolverRoute,
        onPartial: ((String) -> Void)? = nil
    ) async throws -> ProblemSolution {
        let key = key(for: groupText, figureNote: figureNote, images: images, route: route)
        let fetch: () async throws -> ProblemSolution = {
            let model = route == .fast ? AISettings.defaultModel : images.isEmpty ? AISettings.strongModel : AISettings.figureModel
            if let onPartial {
                return try await streamedRequest(groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: model, onPartial: onPartial)
            }
            return try await request(groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: model)
        }
        #if DEBUG
        if bypassCache { return try await fetch() }
        if refreshesOnce, !refreshed.contains(key) {
            let solution = try await fetch()
            refreshed.insert(key)
            DiskCache<ProblemSolution>.solutions.store(solution, for: key)
            return solution
        }
        #endif
        return try await DiskCache<ProblemSolution>.solutions.script(for: key, fetch: fetch)
    }

    /// A practice variant of one part, from the fast model.
    static func variant(groupText: String, label: String, asks: String, formula: String, avoiding: [String]) async throws -> ProblemVariant {
        guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw ExplanationProvider.Failure.missingKey }
        return try await OpenRouterClient(apiKey: apiKey, model: AISettings.defaultModel)
            .variant(groupText: groupText, label: label, asks: asks, formula: formula, avoiding: avoiding, language: language(of: groupText))
    }

    /// Re-solves with the stronger model and saves that instead.
    static func confirmedSolution(groupText: String, labels: [String], figureNote: String?, images: [Data], route: SolverRoute = .fast) async throws -> ProblemSolution {
        let model = images.isEmpty ? AISettings.strongModel : AISettings.figureModel
        let solution = try await request(groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: model)
        DiskCache<ProblemSolution>.solutions.store(solution, for: key(for: groupText, figureNote: figureNote, images: images, route: route))
        return solution
    }

    /// Streamed; when the stream breaks off or ends unreadable, asked once
    /// more the plain way.
    private static func streamedRequest(
        groupText: String, labels: [String], figureNote: String?, images: [Data], model: String, onPartial: @escaping (String) -> Void
    ) async throws -> ProblemSolution {
        guard !ExplanationProvider.usesMock else {
            return try await request(groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: model)
        }
        guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw ExplanationProvider.Failure.missingKey }
        do {
            return try await OpenRouterClient(apiKey: apiKey, model: model)
                .streamedSolution(groupText: groupText, labels: labels, figureNote: figureNote, images: images,
                                  language: language(of: groupText), onContent: onPartial)
                .solution
        } catch OpenRouterClient.Failure.stream(let reason) {
            #if DEBUG
            print("Stream failed (\(reason)); asking without streaming.")
            #endif
        } catch let error as URLError where error.code != .cancelled {
            #if DEBUG
            print("Stream failed (\(error.code)); asking without streaming.")
            #endif
        }
        try Task.checkCancellation()
        return try await request(groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: model)
    }

    private static func request(groupText: String, labels: [String], figureNote: String?, images: [Data], model: String) async throws -> ProblemSolution {
        if ExplanationProvider.usesMock {
            try await Task.sleep(for: .seconds(0.5))
            guard let url = Bundle.main.url(forResource: "MockSolution", withExtension: "json"),
                  let data = try? Data(contentsOf: url)
            else { throw CocoaError(.fileReadCorruptFile) }
            return try JSONDecoder().decode(ProblemSolution.self, from: data)
        }
        guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw ExplanationProvider.Failure.missingKey }
        return try await OpenRouterClient(apiKey: apiKey, model: model)
            .solution(groupText: groupText, labels: labels, figureNote: figureNote, images: images, language: language(of: groupText))
            .solution
    }

    /// Explanations follow the document's language and keep its notation.
    static func language(of text: String) -> String {
        guard let language = NLLanguageRecognizer.dominantLanguage(for: text) else { return AISettings.studentLanguage }
        if language == .portuguese { return "Portuguese (Portugal)" }
        return Locale(identifier: "en").localizedString(forLanguageCode: language.rawValue) ?? AISettings.studentLanguage
    }
}
