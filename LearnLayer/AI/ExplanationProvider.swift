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
        if usesMock {
            try await Task.sleep(for: .seconds(0.6))
            guard let mock = ExplanationScript.loadMock() else { throw CocoaError(.fileReadCorruptFile) }
            return mock
        }
        guard let key = KeychainStore.openRouterKey, !key.isEmpty else { throw Failure.missingKey }
        let client = OpenRouterClient(apiKey: key, model: AISettings.model)
        return try await client.explanation(
            equation: equation.text,
            context: equation.context,
            language: AISettings.studentLanguage
        )
    }
}
