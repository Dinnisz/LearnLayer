//
//  FastTranscription.swift
//  LearnLayer
//

import Foundation

/// The question typeset from a cheap, fast vision model, asked at the same time as the solve.
/// The solve writes the same blocks as the first field of its reply, but only after it has read
/// the picture with a larger model; this reply is a few seconds sooner. Whichever comes first is
/// what the student sees (`QuestionSession`), after the same check against the Mac's reading.
///
/// One call per question picture: the answer is kept (in memory and on disk) and a call already
/// on its way is shared, so opening the question again, or twice at once, asks nothing more.
/// A failed call is not repeated either: the solve's own transcription is the fallback.
enum FastTranscription {
    /// Chosen on price and latency among the Qwen vision models on OpenRouter (October 2026).
    static let model = "qwen/qwen3.8-flash"
    static let promptVersion = "fq4"

    /// Debug evaluations switch the race off to time the solve's own transcription.
    nonisolated(unsafe) static var isEnabled = true

    /// Tests: stands in for the network call. Returns the reply's text.
    nonisolated(unsafe) static var fetcher: (([Data]) async throws -> String)?

    private static let cache = DiskCache<QuestionTranscription>(fileName: "fast-questions.json", maxEntries: 200)
    private static var failed: Set<String> = []

    /// The fast model is asked with the app's own key. The LearnLayer API only forwards the models
    /// of the plan (and would swap an unknown one for Sonnet), so a signed-in Release copy leaves this
    /// to the solve until the API lists the model; a Debug build uses its Keychain key whenever it has one.
    static var isAvailable: Bool {
        guard isEnabled, !ExplanationProvider.usesMock else { return false }
        if fetcher != nil { return true }
        #if DEBUG
        if let forced = OpenRouterClient.transportOverride { return forced.kind == .local }
        #endif
        return AIGateway.fastModelUsesLocalKey(
            arguments: ProcessInfo.processInfo.arguments, environment: ProcessInfo.processInfo.environment,
            hasLocalKey: KeychainStore.hasOpenRouterKey, hasSession: SessionStore.hasRefreshToken
        )
    }

    #if DEBUG
    /// Tests: forget what is in memory (a new launch); what is on disk stays.
    static func resetForTesting() {
        failed = []
        cache.resetForTesting()
    }
    #endif

    static func key(for images: [Data]) -> String {
        DiskCache<QuestionTranscription>.key(for: promptVersion, model, QuestionImageCache.digest(images))
    }

    /// The question as the fast model read it, or nil when it could not (no key, offline, an
    /// unreadable reply, nothing in it). Never throws: the caller has the solve to fall back on.
    static func transcription(for images: [Data]) async -> QuestionTranscription? {
        guard !images.isEmpty, isAvailable else { return nil }
        let key = key(for: images)
        if let saved = cache.cachedScript(for: key) { return saved }
        guard !failed.contains(key) else { return nil }
        do {
            let found = try await cache.script(for: key) {
                let content = try await reply(for: images)
                guard let found = transcription(fromContent: content), found.isUsable else { throw Failure.unusable }
                return found
            }
            return found
        } catch {
            failed.insert(key)
            #if DEBUG
            print("Fast transcription failed: \(error.localizedDescription)")
            #endif
            return nil
        }
    }

    /// The reading of `images` if it is of the clicked part (`isOfPart`); one of another part is set aside and the
    /// model asked once more, that answer kept nowhere. Nil when neither is of the part.
    static func transcription(for images: [Data], ofPart isOfPart: (QuestionTranscription) -> Bool) async -> QuestionTranscription? {
        guard let found = await transcription(for: images) else { return nil }
        if isOfPart(found) { return found }
        guard let content = try? await reply(for: images), let again = transcription(fromContent: content),
              again.isUsable, isOfPart(again) else { return nil }
        return again
    }

    enum Failure: LocalizedError {
        case unusable
        var errorDescription: String? { "The fast reading had no question in it." }
    }

    private static func reply(for images: [Data]) async throws -> String {
        if let fetcher { return try await fetcher(images) }
        var key: String { KeychainStore.openRouterKey ?? "" }
        #if DEBUG
        // A scripted transport never touches the Keychain.
        var client = OpenRouterClient(apiKey: OpenRouterClient.transportOverride == nil ? key : "", model: model)
        #else
        var client = OpenRouterClient(apiKey: key, model: model)
        #endif
        client.usesLocalKey = true
        return try await client.fastQuestion(images: images)
    }

    // MARK: Reading the reply

    /// The blocks from the reply: `{"question": [...]}`, or the bare array a model sometimes
    /// writes instead; boxes brought to the app's shares.
    static func transcription(fromContent content: String) -> QuestionTranscription? {
        var text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            text = String(text.drop(while: { $0 != "\n" }))
            if let fence = text.range(of: "```", options: .backwards) { text = String(text[..<fence.lowerBound]) }
        }
        guard let data = text.data(using: .utf8), let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
        let list: [Any]
        if let array = json as? [Any] { list = array }
        else if let object = json as? [String: Any], let array = object["question"] as? [Any] { list = array }
        else { return nil }
        guard let blocksData = try? JSONSerialization.data(withJSONObject: list),
              var blocks = try? JSONDecoder().decode([QuestionTranscription.Block].self, from: blocksData)
        else { return nil }
        for index in blocks.indices {
            blocks[index].box = blocks[index].box.flatMap(Self.share(of:))
            if blocks[index].isFigure { blocks[index].text = nil }
            // A text line that is only maths, written as bare LaTeX with no `$`, is typeset only
            // once it is marked as maths. A formula block is maths already and needs no marks.
            if blocks[index].type == "text", let latex = blocks[index].text?.trimmingCharacters(in: .whitespacesAndNewlines),
               !latex.contains("$"), latex.range(of: #"\\[A-Za-z]+"#, options: .regularExpression) != nil, Self.isOnlyLatex(latex) {
                blocks[index].text = "$" + latex + "$"
            }
        }
        return QuestionTranscription(blocks: blocks)
    }

    /// No words outside the LaTeX commands and their \text{…} pieces: "f(x) = \frac{x}{2}",
    /// not "Seja \alpha o ângulo".
    private static func isOnlyLatex(_ text: String) -> Bool {
        let rest = text.replacingOccurrences(
            of: #"\\(?:text|textbf|mathrm|operatorname|begin|end)\{[^{}]*\}|\\[A-Za-z]+"#, with: "", options: .regularExpression
        )
        return rest.range(of: #"\p{L}{3,}"#, options: .regularExpression) == nil
    }

    /// [x1, y1, x2, y2] (Qwen's own way to give a box, on a 0 to 1000 scale; shares are
    /// tolerated) as [x, y, width, height] shares. Nil when it is not a box.
    static func share(of corners: [Double]) -> [Double]? {
        guard corners.count == 4, corners.allSatisfy(\.isFinite) else { return nil }
        let scale = (corners.max() ?? 0) > 1.5 ? 1000.0 : 1
        let c = corners.map { min(max($0 / scale, 0), 1) }
        guard c[2] > c[0], c[3] > c[1] else { return nil }
        return [c[0], c[1], c[2] - c[0], c[3] - c[1]]
    }

    // MARK: What the model is told

    static let system = """
    You transcribe an exam question from a picture, faithfully and fast. Reply with one JSON object \
    {"question": [...]}: blocks in reading order, each {"type", "text", "box", "caption"}.
    Transcribe only what is in the picture(s), all of it and nothing more: never add a part, an option or \
    a line that is not printed there. Keep every word exactly as printed, in its language: a Portuguese \
    "sen", "arcsen", "tg" or "cotg" stays "sen", "arcsen", "tg", "cotg" (in LaTeX \\operatorname{sen}, \
    \\operatorname{arcsen}), never "sin", "arcsin" or "arcsec".
    - "text": a paragraph, an option ("A) …") or a heading, as printed, in the language it is printed \
    in, with its label. Plain numbers, units and simple symbols (12 m/s, 30°, v₀, x²) are plain \
    Unicode; use $…$ only for what needs typesetting (fractions, roots, integrals, limits, sums, \
    matrices, subscripts, long expressions), as LaTeX, and never write \\text{} in it. Units and \
    Greek letters (kΩ, µF, °, π) are always the Unicode character, never a LaTeX command. Each \
    option ("A.", "B." …) is a block of its own. Never invent or fix anything, and copy every \
    number exactly. \(QuestionTranscription.structureRule)
    - "formula": a display formula on its own line, as LaTeX (no $).
    - "figure": a drawing, circuit, graph, table image or diagram, with NO text (set "text" null); \
    "caption" its printed label or null. An option drawn as a picture is a "figure" with "caption" \
    its letter.
    "box" is where the block is in the picture: [x1, y1, x2, y2], its top-left and bottom-right \
    corners on a 0 to 1000 scale of the picture's width and height from its top-left, tight around \
    it (always set, for figures too). Words printed inside a figure (labels, values) belong to the \
    figure, not to a text block. Do not solve the question.
    """

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["question"],
        "properties": ["question": ["type": "array", "items": QuestionTranscription.blockSchema]],
    ]
}
