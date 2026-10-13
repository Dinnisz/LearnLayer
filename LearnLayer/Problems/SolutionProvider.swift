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

    /// Which model solves a question first. The fast model when the text is
    /// positively a reading question, and for a history, philosophy or language
    /// subject (including "História A" and "Filosofia") unless the text itself
    /// is a calculation or asks for data from a graph. A manuscript illustration
    /// on those papers stays fast. With no subject, a figure, a digit, a formula,
    /// or an unreadable crop starts on the stronger model. A fast answer that
    /// fails `ChoiceCheck` or is not valid JSON is escalated. The model's own
    /// confidence is not.
    /// `sendsMaterial` and `isMultipleChoiceWithPages` do not pick the model.
    static func route(
        dependsOnFigure: Bool, sendsMaterial _: Bool, isMultipleChoiceWithPages _: Bool,
        groupText: String = "", subject: String? = nil
    ) -> SolverRoute {
        decision(dependsOnFigure: dependsOnFigure, groupText: groupText, subject: subject).needsStrongModel ? .strong : .fast
    }

    /// Why `route` chose the fast or the strong model. Printed by `-evalPapers`.
    static func routeReason(
        dependsOnFigure: Bool, groupText: String = "", subject: String? = nil
    ) -> String {
        decision(dependsOnFigure: dependsOnFigure, groupText: groupText, subject: subject).reason
    }

    private static func decision(
        dependsOnFigure: Bool, groupText: String, subject: String?
    ) -> RouteDecision.Outcome {
        #if DEBUG
        if let routeOverride {
            return RouteDecision.Outcome(needsStrongModel: routeOverride == .strong, reason: "override \(routeOverride.rawValue)")
        }
        #endif
        return RouteDecision.decide(groupText: groupText, dependsOnFigure: dependsOnFigure, subject: subject)
    }

    /// True when the fast model should not be the first to answer.
    static func needsStrongModel(_ text: String, dependsOnFigure: Bool = false, subject: String? = nil) -> Bool {
        RouteDecision.needsStrongModel(groupText: text, dependsOnFigure: dependsOnFigure, subject: subject)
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
