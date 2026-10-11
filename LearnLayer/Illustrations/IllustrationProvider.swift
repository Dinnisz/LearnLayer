//
//  IllustrationProvider.swift
//  LearnLayer
//

import Foundation

extension DiskCache where Value == Illustration {
    static let illustrations = DiskCache(fileName: "illustrations.json", maxEntries: 100)
}

/// Gets the illustration of an exam question part from the fast model, once:
/// it is saved. One the app can't draw (an unknown name, a broken
/// expression) is asked for again, then given up.
enum IllustrationProvider {
    enum Failure: LocalizedError {
        case notDrawable

        var errorDescription: String? { String(localized: "Couldn’t draw this one.") }
    }

    static func key(groupText: String, label: String) -> String {
        DiskCache<Illustration>.key(for: IllustrationPrompt.version, groupText, label)
    }

    static func cached(groupText: String, label: String) -> Illustration? {
        DiskCache<Illustration>.illustrations.cachedScript(for: key(groupText: groupText, label: label))
    }

    static func illustration(groupText: String, part: ProblemSolution.Part, figure: String?) async throws -> Illustration {
        // Laid out again on every read, so a saved template follows the app's layout.
        try await DiskCache<Illustration>.illustrations.script(for: key(groupText: groupText, label: part.label)) {
            if ExplanationProvider.usesMock, let sample = Illustration.loadSamples().first { return sample }
            guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw ExplanationProvider.Failure.missingKey }
            let client = OpenRouterClient(apiKey: apiKey, model: AISettings.defaultModel)
            let language = SolutionProvider.language(of: groupText)
            for _ in 0..<2 {
                let illustration = try await client.illustration(
                    groupText: groupText, part: part, figure: figure, language: language
                ).compilingTemplate(language: language)
                if CompiledIllustration(illustration).isDrawable { return illustration }
            }
            throw Failure.notDrawable
        }.compilingTemplate(language: SolutionProvider.language(of: groupText))
    }
}
