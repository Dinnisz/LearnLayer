//
//  ExplanationProvider.swift
//  LearnLayer
//

import Foundation

/// Gets the JSON of steps for an equation: from OpenRouter, or from the mock
/// file when the app is launched with `-useMockExplanation` (or `-selfTest`,
/// unless `-liveExplanation` is also given).
enum ExplanationProvider {
    enum Failure: LocalizedError {
        case missingKey

        var errorDescription: String? {
            String(localized: "Add your OpenRouter API key in Settings.")
        }
    }

    static var usesMock: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-useMockExplanation")
            || (arguments.contains("-selfTest") && !arguments.contains("-liveExplanation"))
    }

    static func script(for equation: Equation, studyAction: EquationStudyAction? = nil, model: String) async throws -> ExplanationScript {
        try await script(equationText: equation.text, context: equation.context, studyAction: studyAction, model: model)
    }

    /// Already explained before? Returns at once without a request.
    static func cachedScript(for equation: Equation, studyAction: EquationStudyAction? = nil, model: String) -> ExplanationScript? {
        ExplanationCache.shared.cachedScript(for: cacheKey(
            equationText: equation.text, context: equation.context, studyAction: studyAction, model: model
        ))
    }

    /// Starts fetching quietly while the pointer rests on an equation, so the
    /// click that usually follows finds the answer ready (or on its way).
    static func prefetch(equationText: String, context: String) {
        guard !usesMock, KeychainStore.hasOpenRouterKey else { return }
        Task { _ = try? await script(equationText: equationText, context: context, model: AISettings.model) }
    }

    static func script(equationText: String, context: String, studyAction: EquationStudyAction? = nil, model: String) async throws -> ExplanationScript {
        let parsed = studyAction == nil ? nil : ParsedStandaloneMath.parse(equationText)
        let key = cacheKey(equationText: equationText, context: context, studyAction: studyAction, model: model)
        if usesMock {
            // Through the cache too, so tests cover it; mock entries have their own keys.
            return try await ExplanationCache.shared.script(for: key) {
                try await Task.sleep(for: .seconds(0.6))
                guard let mock = ExplanationScript.loadMock() else { throw CocoaError(.fileReadCorruptFile) }
                return mock
            }
        }
        guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw Failure.missingKey }
        let language = AISettings.studentLanguage
        let store = StudyStore.shared
        let history = store.recentHistory(subject: store.currentSubject)
        return try await ExplanationCache.shared.script(for: key) {
            try await OpenRouterClient(apiKey: apiKey, model: model)
                .explanation(
                    equation: equationText, context: context, history: history, language: language,
                    study: studyAction, parsed: parsed
                )
        }
    }

    private static func cacheKey(equationText: String, context: String, studyAction: EquationStudyAction?, model: String) -> String {
        ExplanationCache.key(
            for: (usesMock ? "mock-" : "") + ExplanationPrompt.version, model, AISettings.studentLanguage,
            studyAction?.rawValue ?? "", equationText, context
        )
    }
}
