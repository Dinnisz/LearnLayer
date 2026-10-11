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
enum SolutionProvider {
    /// Keyed by the pages sent too, so a change to which pages go with a
    /// question isn't hidden by an answer saved before it.
    static func key(for groupText: String, figureNote: String?, images: [Data] = []) -> String {
        DiskCache<ProblemSolution>.key(
            for: (ExplanationProvider.usesMock ? "mock-" : "") + ProblemPrompt.version, groupText, figureNote ?? "",
            images.isEmpty ? "" : DiskCache<ProblemSolution>.key(for: images.map { String($0.count) }.joined(separator: ","))
        )
    }

    #if DEBUG
    /// The paper evaluation's repeated runs ask the models every time.
    static var bypassCache = false

    /// One model's own solution, straight from the pages (no transcription step).
    static func directSolution(groupText: String, labels: [String], images: [Data], model: String) async throws -> ProblemSolution {
        try await request(groupText: groupText, labels: labels, figureNote: nil, images: images, model: model)
    }
    #endif

    static func cached(groupText: String, figureNote: String?, images: [Data] = []) -> ProblemSolution? {
        #if DEBUG
        if bypassCache { return nil }
        #endif
        return DiskCache<ProblemSolution>.solutions.cachedScript(for: key(for: groupText, figureNote: figureNote, images: images))
    }

    /// The fast model's solution (or the saved one).
    static func fastSolution(groupText: String, labels: [String], figureNote: String?, images: [Data], dependsOnFigure: Bool) async throws -> ProblemSolution {
        let key = key(for: groupText, figureNote: figureNote, images: images)
        let fetch: () async throws -> ProblemSolution = {
            guard dependsOnFigure, !images.isEmpty, !ExplanationProvider.usesMock else {
                return try await request(groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: AISettings.defaultModel)
            }
            // Two steps: the figure model only reads the figure (cheap), the
            // fast model solves from that reading. Checks still decide whether
            // the stronger model has to solve it after all.
            let figure = try await transcribe(groupText: groupText, images: images)
            var solution = try await request(
                groupText: groupText + "\n\nThe figure, as transcribed by a careful reader:\n" + figure,
                labels: labels, figureNote: figureNote, images: [], model: AISettings.defaultModel
            )
            solution.figure = figure
            return solution
        }
        #if DEBUG
        if bypassCache { return try await fetch() }
        #endif
        return try await DiskCache<ProblemSolution>.solutions.script(for: key, fetch: fetch)
    }

    /// A practice variant of one part, from the fast model.
    static func variant(groupText: String, label: String, asks: String, formula: String, avoiding: [String]) async throws -> ProblemVariant {
        guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw ExplanationProvider.Failure.missingKey }
        return try await OpenRouterClient(apiKey: apiKey, model: AISettings.defaultModel)
            .variant(groupText: groupText, label: label, asks: asks, formula: formula, avoiding: avoiding, language: language(of: groupText))
    }

    /// Reads the figure(s) with the figure model.
    static func transcribe(groupText: String, images: [Data]) async throws -> String {
        guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw ExplanationProvider.Failure.missingKey }
        return try await OpenRouterClient(apiKey: apiKey, model: AISettings.figureModel)
            .transcribeFigure(questions: groupText, images: images, language: language(of: groupText))
            .figure
    }

    /// Re-solves with the stronger model and saves that instead.
    static func confirmedSolution(groupText: String, labels: [String], figureNote: String?, images: [Data]) async throws -> ProblemSolution {
        let model = images.isEmpty ? AISettings.strongModel : AISettings.figureModel
        let solution = try await request(groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: model)
        DiskCache<ProblemSolution>.solutions.store(solution, for: key(for: groupText, figureNote: figureNote, images: images))
        return solution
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
