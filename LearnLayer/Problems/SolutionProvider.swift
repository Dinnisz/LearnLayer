//
//  SolutionProvider.swift
//  LearnLayer
//

import Foundation
import NaturalLanguage

extension DiskCache where Value == ProblemSolution {
    static let solutions = DiskCache(fileName: "solutions.json", maxEntries: 100)
}

extension DiskCache where Value == Bool {
    /// Solutions the stronger model wrote after the first one failed or went untested,
    /// so reopening the question never pays for the same escalation twice.
    static let escalatedAnswers = DiskCache(fileName: "escalated-answers.json", maxEntries: 300)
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
    /// `-stage` keys on the question, the model and the prompt version, so a
    /// render-only build reuses the saved answer instead of paying again.
    static func key(for groupText: String, figureNote: String?, images: [Data] = [], route: SolverRoute = .fast) -> String {
        cacheIdentity(groupText: groupText, figureNote: figureNote, images: images, route: route, renderingOnly: stageReusesSavedAnswer)
    }

    /// True while a `-stage` re-render should hit an answer saved before this build.
    static var stageReusesSavedAnswer: Bool {
        ProcessInfo.processInfo.arguments.contains("-stage")
    }

    /// `renderingOnly` drops the page-image sizes. Those change when only the
    /// drawing code changes, and they were what made `-stage` miss the cache.
    static func cacheIdentity(
        groupText: String, figureNote: String?, images: [Data] = [], route: SolverRoute = .fast,
        model: String? = nil, promptVersion: String = ProblemPrompt.version, renderingOnly: Bool,
        language: TutorLanguage = .current
    ) -> String {
        // B's answers are its own: an A answer on disk must not stand in for one.
        let routing = ModelRouting.config == .cheapFirst ? "-B" : ""
        let prefix = (ExplanationProvider.usesMock ? "mock-" : "") + promptVersion + routing
        if renderingOnly {
            let modelName = model ?? modelName(route: route, hasImages: !images.isEmpty)
            return DiskCache<ProblemSolution>.key(
                for: prefix, modelName, stageQuestion(groupText), figureNote ?? ""
            )
        }
        let imagesKey = QuestionImageCache.digest(images)
        // The answer is written in the Settings language: switched, a saved one in the other language is not reused.
        return DiskCache<ProblemSolution>.key(for: prefix + route.rawValue + "-" + language.rawValue, groupText, figureNote ?? "", imagesKey)
    }

    /// The model `route` actually calls. A figure page uses the figure model.
    static func modelName(route: SolverRoute, hasImages: Bool) -> String {
        if route == .fast { return AISettings.defaultModel }
        return hasImages ? AISettings.figureModel : AISettings.strongModel
    }

    /// Whitespace the extractor inserts is not a different question.
    static func stageQuestion(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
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
        if refreshesOnce, !stageReusesSavedAnswer,
           !refreshed.contains(key(for: groupText, figureNote: figureNote, images: images, route: route)) { return nil }
        #endif
        if let saved = stored(groupText: groupText, figureNote: figureNote, images: images, route: route) { return saved }
        if stageReusesSavedAnswer {
            let other: SolverRoute = route == .fast ? .strong : .fast
            if let saved = stored(groupText: groupText, figureNote: figureNote, images: images, route: other) {
                DiskCache<ProblemSolution>.solutions.store(saved, for: key(for: groupText, figureNote: figureNote, images: images, route: route))
                return saved
            }
        }
        return nil
    }

    private static func stored(groupText: String, figureNote: String?, images: [Data], route: SolverRoute) -> ProblemSolution? {
        let primary = key(for: groupText, figureNote: figureNote, images: images, route: route)
        if let saved = DiskCache<ProblemSolution>.solutions.cachedScript(for: primary) { return saved }
        guard stageReusesSavedAnswer else { return nil }
        let legacy = cacheIdentity(
            groupText: groupText, figureNote: figureNote, images: images, route: route, renderingOnly: false
        )
        guard legacy != primary, let saved = DiskCache<ProblemSolution>.solutions.cachedScript(for: legacy) else { return nil }
        DiskCache<ProblemSolution>.solutions.store(saved, for: primary)
        return saved
    }

    /// The route a saved answer for this question was made on, so opening it again does not
    /// ask the classifier a second time. Nil when no answer is saved. A question saved on both
    /// routes (the classifier changed its mind) opens on the strong one.
    static func savedRoute(groupText: String, figureNote: String?, images: [Data] = []) -> SolverRoute? {
        for route in [SolverRoute.strong, .fast]
        where cached(groupText: groupText, figureNote: figureNote, images: images, route: route) != nil {
            return route
        }
        return nil
    }

    /// The model that solves a question, after the cheap classifier. An obvious
    /// equation or unit, garbled text, near-identical choices, or a math, physics,
    /// chemistry, biology, or geology subject is strong and skips the call.
    /// A failed classification is strong. Fast when the classifier
    /// says reading, including a reading item it flagged `needs_strong`, unless
    /// that reason cites a calculation or figure data. A comparison of two texts
    /// skips the classifier. A fast answer that fails `ChoiceCheck`, quotes lines
    /// without naming them, says the excerpt is missing, or is not valid JSON is
    /// escalated once.
    static func classifiedRoute(
        groupText: String, images: [Data], subject: String?, flags: CostFlags = .standard
    ) async throws -> RouteDecision.Outcome {
        #if DEBUG
        if let routeOverride {
            return RouteDecision.Outcome(
                needsStrongModel: routeOverride == .strong, reason: "override \(routeOverride.rawValue)", kind: "unclassified"
            )
        }
        #endif
        if let hard = RouteDecision.hardOverride(groupText: groupText) { return hard }
        let named = subject?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let named, !named.isEmpty, RouteDecision.subjectPushesStrong(named) {
            return RouteDecision.Outcome(needsStrongModel: true, reason: "quantitative subject", kind: "unclassified")
        }
        if flags.skipsClassifierForKnownSubject, let known = RouteDecision.knownSubject(named) {
            return known
        }
        let classified = try await QuestionClassifier.classify(groupText: groupText, images: images)
        var outcome = RouteDecision.decide(classification: classified.classification, subject: subject)
        if !classified.raw.isEmpty { outcome.classifierJSON = classified.raw }
        return outcome
    }

    /// The first solution (or the saved one), from the route's model: the
    /// stronger one reads the pages itself; the fast one gets the pages too.
    /// With `onPartial`, the reply is streamed and each piece of it passed on
    /// as it arrives (the reply so far, raw JSON).
    static func solution(
        groupText: String, labels: [String], figureNote: String?, images: [Data], route: SolverRoute,
        subject: String? = nil, onPartial: ((String) -> Void)? = nil
    ) async throws -> ProblemSolution {
        let key = key(for: groupText, figureNote: figureNote, images: images, route: route)
        let choice = firstChoice(route: route, images: images, subject: subject)
        let fetch: () async throws -> ProblemSolution = {
            // Another student's confirmed answer to the same text, when the shared cache is on.
            if let shared = await SharedAnswerCache.lookup(
                ProblemSolution.self, kind: .solution, question: SharedAnswerCache.scoped(groupText, labels: labels),
                language: language(of: groupText)
            ) {
                return shared
            }
            if let onPartial {
                let area = ModelRouting.area(of: subject)
                let streamed: (@escaping (String) -> Void, @escaping () -> Void) async throws -> ProblemSolution = { pass, thinking in
                    try await streamedRequest(
                        groupText: groupText, labels: labels, figureNote: figureNote, images: images,
                        model: choice.model, reasoningBudget: choice.reasoningBudget, route: route, area: area,
                        onPartial: pass, onThinking: thinking
                    )
                }
                // Sonnet is the fallback, so only a cheaper model is given up on.
                guard choice.model != AISettings.strongModel else { return try await streamed(onPartial, {}) }
                return try await withFirstTextDeadline(ModelRouting.firstTextDeadline, onPartial: onPartial, run: streamed)
            }
            return try await request(
                groupText: groupText, labels: labels, figureNote: figureNote, images: images,
                model: choice.model, reasoningBudget: choice.reasoningBudget, route: route, area: ModelRouting.area(of: subject)
            )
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
        // An answer saved before the parts were cut back may still hold other questions.
        return try await DiskCache<ProblemSolution>.solutions.script(for: key, fetch: fetch).restricted(to: labels)
    }

    /// The model (and thinking budget) that writes the first answer. A figure
    /// model set in Settings still wins for a figure page.
    static func firstChoice(route: SolverRoute, images: [Data], subject: String?) -> ModelRouting.Choice {
        if ModelRouting.config == .current, route == .strong, !images.isEmpty, AISettings.figureModel != AISettings.strongModel {
            return ModelRouting.Choice(model: AISettings.figureModel, reasoningBudget: nil)
        }
        return ModelRouting.choice(route: route, area: ModelRouting.area(of: subject), hasFigure: !images.isEmpty)
    }

    private final class FirstTextFlags {
        var arrived = false
        var expired = false
    }

    /// No text from the model within `firstTextDeadline`.
    struct NoTextInTime: LocalizedError {
        var errorDescription: String? { "The model took too long to start answering." }
    }

    /// Runs `run`, cancelling it when nothing has arrived after `seconds`;
    /// that throws `NoTextInTime`, which the caller answers with Sonnet.
    /// Thinking counts as arriving: the LearnLayer API may answer with a thinking model (Haiku) where the
    /// app asked for one that writes at once, and its first words then come after 20–30 s of thought.
    static func withFirstTextDeadline<T>(
        _ seconds: TimeInterval, onPartial: @escaping (String) -> Void,
        run: @escaping (@escaping (String) -> Void, @escaping () -> Void) async throws -> T
    ) async throws -> T {
        let flags = FirstTextFlags()
        let work = Task {
            try await run({ content in flags.arrived = true; onPartial(content) }, { flags.arrived = true })
        }
        let watchdog = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, !flags.arrived else { return }
            flags.expired = true
            work.cancel()
        }
        defer { watchdog.cancel() }
        do {
            return try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
        } catch {
            if flags.expired, !flags.arrived { throw NoTextInTime() }
            throw error
        }
    }

    /// A practice variant of one part, from the fast model.
    static func variant(groupText: String, label: String, asks: String, formula: String, avoiding: [String]) async throws -> ProblemVariant {
        let client = try routedClient(model: AISettings.defaultModel, reasoningBudget: nil, images: [], route: nil, area: nil)
        return try await client
            .variant(groupText: groupText, label: label, asks: asks, formula: formula, avoiding: avoiding, language: language(of: groupText))
    }

    /// Re-solves with the stronger model and saves that instead. `chosen` overrides the
    /// model (B's cheaper "Explain better"); `firstModel` is the one that wrote the answer being checked.
    static func confirmedSolution(
        groupText: String, labels: [String], figureNote: String?, images: [Data], route: SolverRoute = .fast,
        model chosen: String? = nil, after firstModel: String? = nil
    ) async throws -> ProblemSolution {
        let model = chosen ?? escalationModel(hasImages: !images.isEmpty, after: firstModel)
        let saved = key(for: groupText, figureNote: figureNote, images: images, route: route)
        // Closing and reopening a question while this runs would ask the stronger model twice.
        let id = saved + "|" + model
        if let running = confirmations[id] { return try await running.value }
        let running = Task {
            let solution = try await OpenRouterClient.$continuesExplanation.withValue(true) {
                try await request(groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: model)
            }
            DiskCache<ProblemSolution>.solutions.store(solution, for: saved)
            DiskCache<Bool>.escalatedAnswers.store(true, for: saved)
            return solution
        }
        confirmations[id] = running
        defer { confirmations[id] = nil }
        return try await running.value
    }

    /// Stronger-model passes that are on their way, by question and model.
    private static var confirmations: [String: Task<ProblemSolution, Error>] = [:]

    /// True when the saved answer for this question is the stronger model's second pass.
    static func wasEscalated(groupText: String, figureNote: String?, images: [Data], route: SolverRoute) -> Bool {
        DiskCache<Bool>.escalatedAnswers.cachedScript(for: key(for: groupText, figureNote: figureNote, images: images, route: route)) == true
    }

    /// The model a failed or untested answer goes to. A figure page keeps the figure model
    /// from Settings, unless that is the model that just answered: asking it twice
    /// (Gemini, then Gemini) pays twice for the same mistake.
    static func escalationModel(hasImages: Bool, after firstModel: String?, figureModel: String = AISettings.figureModel) -> String {
        guard hasImages, figureModel != firstModel else { return AISettings.strongModel }
        return figureModel
    }

    /// Streamed; when the stream breaks off or ends unreadable, asked once
    /// more the plain way.
    private static func streamedRequest(
        groupText: String, labels: [String], figureNote: String?, images: [Data], model: String, reasoningBudget: Int? = nil,
        route: SolverRoute? = nil, area: ModelRouting.Area? = nil, onPartial: @escaping (String) -> Void,
        onThinking: @escaping () -> Void = {}
    ) async throws -> ProblemSolution {
        guard !ExplanationProvider.usesMock else {
            return try await request(
                groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: model, reasoningBudget: reasoningBudget
            )
        }
        let client = try routedClient(model: model, reasoningBudget: reasoningBudget, images: images, route: route, area: area)
        do {
            return try await client
                .streamedSolution(groupText: groupText, labels: labels, figureNote: figureNote, images: images,
                                  language: language(of: groupText), onContent: onPartial, onThinking: onThinking)
                .solution.restricted(to: labels)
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
        return try await request(
            groupText: groupText, labels: labels, figureNote: figureNote, images: images, model: model, reasoningBudget: reasoningBudget
        )
    }

    private static func request(
        groupText: String, labels: [String], figureNote: String?, images: [Data], model: String, reasoningBudget: Int? = nil,
        route: SolverRoute? = nil, area: ModelRouting.Area? = nil
    ) async throws -> ProblemSolution {
        if ExplanationProvider.usesMock {
            try await Task.sleep(for: .seconds(0.5))
            guard let url = Bundle.main.url(forResource: "MockSolution", withExtension: "json"),
                  let data = try? Data(contentsOf: url)
            else { throw CocoaError(.fileReadCorruptFile) }
            return try JSONDecoder().decode(ProblemSolution.self, from: data)
        }
        let client = try routedClient(model: model, reasoningBudget: reasoningBudget, images: images, route: route, area: area)
        return try await client
            .solution(groupText: groupText, labels: labels, figureNote: figureNote, images: images, language: language(of: groupText))
            .solution.restricted(to: labels)
    }

    private static func routedClient(
        model: String, reasoningBudget: Int?, images: [Data], route: SolverRoute?, area: ModelRouting.Area?
    ) throws -> OpenRouterClient {
        var client = OpenRouterClient(apiKey: try AIGateway.requireCredential(), model: model, reasoningBudget: reasoningBudget)
        client.routeArea = area?.rawValue
        client.routeName = route?.rawValue
        if route != nil { client.routeHasFigure = !images.isEmpty }
        return client
    }

    /// Explanations are in the language Settings chose (English or European Portuguese),
    /// whatever the document's language; they keep its notation.
    static func language(of text: String) -> String {
        TutorLanguage.current.promptName
    }
}
