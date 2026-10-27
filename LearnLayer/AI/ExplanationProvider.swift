//
//  ExplanationProvider.swift
//  LearnLayer
//

import Foundation
import PDFKit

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
        try await script(
            equationText: equation.text, context: equation.context, studyAction: studyAction, model: model,
            documentName: equation.page.document?.documentURL?.lastPathComponent, page: equation.pageIndex
        )
    }

    /// Already explained before? Returns at once without a request.
    static func cachedScript(for equation: Equation, studyAction: EquationStudyAction? = nil, model: String) -> ExplanationScript? {
        let token = usesMock ? "" : preparedPlan(equationText: equation.text, studyAction: studyAction).cacheToken
        return ExplanationCache.shared.cachedScript(for: cacheKey(
            equationText: equation.text, context: equation.context, studyAction: studyAction, model: model, planToken: token
        ))
    }

    /// Starts fetching quietly while the pointer rests on an equation, so the
    /// click that usually follows finds the answer ready (or on its way).
    static func prefetch(equationText: String, context: String) {
        guard !usesMock, KeychainStore.hasOpenRouterKey else { return }
        Task { _ = try? await script(equationText: equationText, context: context, model: AISettings.model) }
    }

    static func script(
        equationText: String, context: String, studyAction: EquationStudyAction? = nil, model: String,
        documentName: String? = nil, page: Int? = nil
    ) async throws -> ExplanationScript {
        let parsed = studyAction == nil ? nil : ParsedStandaloneMath.parse(equationText)
        let prepared = usesMock ? nil : preparedPlan(equationText: equationText, studyAction: studyAction)
        let key = cacheKey(equationText: equationText, context: context, studyAction: studyAction, model: model, planToken: prepared?.cacheToken ?? "")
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
        let plan = prepared ?? preparedPlan(equationText: equationText, studyAction: studyAction)
        return try await ExplanationCache.shared.script(for: key) {
            let script = try await OpenRouterClient(apiKey: apiKey, model: model)
                .explanation(
                    equation: equationText, context: context, history: "", language: language,
                    study: studyAction, parsed: parsed, plan: plan.promptBlock
                )
            let encoded = (try? JSONEncoder().encode(script)).flatMap { String(data: $0, encoding: .utf8) }
            let kind: ExplanationKind = studyAction == nil ? .formula : .exercise
            MemoryStore.shared.record(QuestionRecord(
                text: equationText,
                documentName: documentName,
                page: page,
                concepts: [ConceptSlug.make(equationText)],
                kind: kind,
                language: language,
                explanationJSON: encoded,
                area: ConceptSlug.area(StudyStore.shared.currentSubject ?? "")
            ))
            return script
        }
    }

    /// Reads memory and habits before the request. The model fills the plan; it does not choose it.
    static func preparedPlan(equationText: String, studyAction: EquationStudyAction?) -> ExplanationPlan {
        let kind: ExplanationKind = studyAction == nil ? .formula : .exercise
        return MemoryStore.shared.plan(
            question: equationText,
            kind: kind,
            area: ConceptSlug.area(StudyStore.shared.currentSubject ?? ""),
            concept: ConceptSlug.make(equationText),
            utterance: equationText,
            examDate: StudyStore.shared.examDate,
            usesVoice: AppPreferences.standard.voiceEnabled
        )
    }

    /// The plan for any text, for the parts of the app that explain without a formula request.
    static func plan(for text: String, kind: ExplanationKind) -> ExplanationPlan {
        MemoryStore.shared.plan(
            question: text,
            kind: kind,
            area: ConceptSlug.area(StudyStore.shared.currentSubject ?? ""),
            concept: ConceptSlug.make(text),
            utterance: text,
            examDate: StudyStore.shared.examDate,
            usesVoice: AppPreferences.standard.voiceEnabled
        )
    }

    private static func cacheKey(equationText: String, context: String, studyAction: EquationStudyAction?, model: String, planToken: String = "") -> String {
        ExplanationCache.key(
            for: (usesMock ? "mock-" : "") + ExplanationPrompt.version, model, AISettings.studentLanguage,
            studyAction?.rawValue ?? "", planToken, equationText, context
        )
    }
}
