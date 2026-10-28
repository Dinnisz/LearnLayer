//
//  QuestionClassifier.swift
//  LearnLayer
//

import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// One cheap call to the fast model: what kind of question this is.
/// A failure, bad JSON, or a timeout is `nil`, and the caller uses the strong model.
enum QuestionClassifier {
    #if DEBUG
    /// Tests substitute the network. Return nil to simulate a failure.
    static var mock: ((String) async -> RouteDecision.Classification?)?
    #endif

    static let timeout: TimeInterval = 20
    static let maxTokens = 180

    /// `raw` is the model's text, kept even when the JSON cannot be read.
    static func classify(groupText: String, images: [Data]) async throws -> (classification: RouteDecision.Classification?, raw: String) {
        #if DEBUG
        if let mock {
            let value = await mock(groupText)
            return (value, value?.raw ?? "")
        }
        #endif
        if ExplanationProvider.usesMock { return (nil, "") }
        guard AIGateway.hasCredentials() else { return (nil, "") }
        // The same question asked about again (the mascot's next turn, a reopened panel) keeps its
        // verdict, and a call already on its way is shared instead of sent a second time.
        let key = groupText + "\u{1F}" + QuestionImageCache.digest(images)
        if let verdict = verdicts[key] { return verdict }
        if let pending = pendingVerdicts[key] { return try await pending.value }
        let pending = Task { try await ask(groupText: groupText, images: images) }
        pendingVerdicts[key] = pending
        defer { pendingVerdicts[key] = nil }
        let verdict = try await pending.value
        // A failed reading is not kept: asking again may work.
        if verdict.classification != nil { verdicts[key] = verdict }
        return verdict
    }

    private typealias Verdict = (classification: RouteDecision.Classification?, raw: String)
    private static var verdicts: [String: Verdict] = [:]
    private static var pendingVerdicts: [String: Task<Verdict, Error>] = [:]

    #if DEBUG
    static func resetForTesting() {
        verdicts = [:]
        pendingVerdicts = [:]
    }
    #endif

    private static func ask(groupText: String, images: [Data]) async throws -> Verdict {
        let apiKey = KeychainStore.openRouterKey ?? ""
        let pictures = thumbnails(for: images, text: groupText)
        if pictures == nil { return (nil, "") }
        let clipped = String(groupText.prefix(3500))
        do {
            let content = try await OpenRouterClient(apiKey: apiKey, model: AISettings.defaultModel)
                .briefJSON(
                    system: systemPrompt, user: clipped, images: pictures ?? [],
                    schemaName: "classify", schema: schema, maxTokens: maxTokens, timeout: timeout
                )
            return (parse(content), content)
        } catch {
            if OpenRouterClient.isBlocked(error) || OpenRouterClient.isSignedOut(error) { throw error }
            return (nil, "")
        }
    }

    /// The model's JSON, or nil when the kind is missing or not one of the four.
    static func parse(_ content: String) -> RouteDecision.Classification? {
        RouteDecision.Classification.parsed(from: ToolCallMarkup.jsonObject(in: content) ?? content)
    }

    /// Text when the crop has a paragraph. One small picture when it does not.
    /// Nil when there is nothing to send.
    private static func thumbnails(for images: [Data], text: String) -> [Data]? {
        let letters = text.filter(\.isLetter).count
        if letters >= 80 { return [] }
        guard let first = images.first, let small = thumbnail(first) else { return letters >= 12 ? [] : nil }
        return [small]
    }

    private static func thumbnail(_ data: Data) -> Data? {
        #if canImport(AppKit)
        PageImage.thumbnail(data, maxPixels: 512)
        #else
        nil
        #endif
    }

    private static let systemPrompt = """
    Classify one exam question. Do not solve it. Reply with JSON only.
    kind is exactly one of reading, calculation, figure_data, mixed.
    reading: the student interprets, comments on, or recalls a text. A year, a line \
    number, a coin value, "n.º", a picture of a manuscript or painting, or true/false \
    statements (I, II, III, IV, V) about a text are still reading.
    calculation: an equation, a numeric result to compute, or a unit to use.
    figure_data: the answer depends on values read from a graph, circuit, diagram, or table.
    mixed: both a calculation and a text.
    needs_strong is false for reading, including true/false statements about a text. \
    Set needs_strong true only when the student must calculate or read values from a \
    figure, graph, diagram, or table. If you set it true, the reason must contain \
    the word "calculation" or "figure".
    reason is one short sentence, with no solution.
    """

    private static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["kind", "needs_strong", "reason"],
        "properties": [
            "kind": ["type": "string", "enum": ["reading", "calculation", "figure_data", "mixed"]],
            "needs_strong": ["type": "boolean"],
            "reason": ["type": "string"],
        ],
    ]
}
