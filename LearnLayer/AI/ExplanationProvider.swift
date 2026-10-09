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

    static func script(for equation: Equation) async throws -> ExplanationScript {
        try await script(equationText: equation.text, context: equation.context)
    }

    /// Already explained before? Returns at once without a request.
    static func cachedScript(for equation: Equation) -> ExplanationScript? {
        return ExplanationCache.shared.cachedScript(for: cacheKey(equationText: equation.text, context: equation.context))
    }

    /// Starts fetching quietly while the pointer rests on an equation, so the
    /// click that usually follows finds the answer ready (or on its way).
    static func prefetch(equationText: String, context: String) {
        guard !usesMock, KeychainStore.hasOpenRouterKey else { return }
        Task { _ = try? await script(equationText: equationText, context: context) }
    }

    private static func script(equationText: String, context: String) async throws -> ExplanationScript {
        if usesMock {
            // Through the cache too, so tests cover it; mock entries have their own keys.
            return try await ExplanationCache.shared.script(for: cacheKey(equationText: equationText, context: context)) {
                try await Task.sleep(for: .seconds(0.6))
                guard let mock = ExplanationScript.loadMock() else { throw CocoaError(.fileReadCorruptFile) }
                return mock
            }
        }
        guard let key = KeychainStore.openRouterKey, !key.isEmpty else { throw Failure.missingKey }
        let model = AISettings.model
        let language = AISettings.studentLanguage
        let store = StudyStore.shared
        let history = store.recentHistory(subject: store.currentSubject)
        return try await ExplanationCache.shared.script(for: cacheKey(equationText: equationText, context: context)) {
            try await OpenRouterClient(apiKey: key, model: model)
                .explanation(equation: equationText, context: context, history: history, language: language)
        }
    }

    private static func cacheKey(equationText: String, context: String) -> String {
        ExplanationCache.key(
            for: (usesMock ? "mock-" : "") + ExplanationPrompt.version, AISettings.model, AISettings.studentLanguage, equationText, context
        )
    }
}
