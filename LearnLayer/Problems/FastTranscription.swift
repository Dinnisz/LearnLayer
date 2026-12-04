//
//  FastTranscription.swift
//  LearnLayer
//

import Foundation
import OSLog

private let fastLog = Logger(subsystem: "si.learnlayer.LearnLayer", category: "QuestionReading")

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
    static let promptVersion = "fq5"

    // Timing knobs. A question's blocks fit well inside `maxTokens`; `timeout` is the first request's own limit
    // (short, so a stalled provider leaves time for the retry elsewhere), `placeholderLimit` how long the soft
    // placeholder waits before the crop stands in, and the most that request and its retry take together.
    static let maxTokens = 1200
    static let timeout: TimeInterval = 6
    static let placeholderLimit: TimeInterval = 12
    /// Pictures sent larger than this (long side, pixels) are scaled down first, as JPEG at `imageQuality`.
    static let maxImagePixels: CGFloat = 1000
    static let imageQuality: CGFloat = 0.7
    /// How many questions of a page are read ahead at once (`prefetch`).
    static let prefetchWidth = 2

    /// Debug evaluations switch the race off to time the solve's own transcription.
    nonisolated(unsafe) static var isEnabled = true

    /// Tests: stands in for the network call. Returns the reply's text.
    nonisolated(unsafe) static var fetcher: (([Data]) async throws -> String)?

    private static let cache = DiskCache<QuestionTranscription>(fileName: "fast-questions.json", maxEntries: 200)
    private static var failed: Set<String> = []
    /// Questions whose reading ahead failed (`QuestionReading.isPrereading`): not read ahead again, but a click still
    /// asks once, so a hiccup while the PDF was read ahead never leaves the question as its crop.
    private static var failedAhead: Set<String> = []
    /// Questions whose reading was set aside and asked for once more, and that answer set aside too: a click on them
    /// again is not charged for a third reading the check would set aside as well (until the app quits).
    private static var rejectedAgain: Set<String> = []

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
        failedAhead = []
        rejectedAgain = []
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
        #if DEBUG
        if bypassesCache {
            guard let content = try? await reply(for: images), let found = transcription(fromContent: content), isKeepable(found) else { return nil }
            return found
        }
        #endif
        if let saved = saved(for: key) { return saved }
        let ahead = QuestionReading.isPrereading
        guard !failed.contains(key), !(ahead && failedAhead.contains(key)) else { return nil }
        do {
            let found = try await cache.script(for: key) {
                let content = try await reply(for: images)
                guard let found = transcription(fromContent: content), isKeepable(found) else { throw Failure.unusable }
                return found
            }
            return found
        } catch {
            if ahead { failedAhead.insert(key) } else { failed.insert(key) }
            #if DEBUG
            print("Fast transcription failed: \(error.localizedDescription)")
            #endif
            return nil
        }
    }

    /// The reading already kept for `images` (memory or disk), without asking anything; nil when there is none.
    static func cachedTranscription(for images: [Data]) -> QuestionTranscription? {
        guard !images.isEmpty else { return nil }
        #if DEBUG
        if bypassesCache { return nil }
        #endif
        return saved(for: key(for: images))
    }

    /// A reading to keep and show: usable, and all its maths typeset (`RenderedQuestion.untypesetMath`).
    static func isKeepable(_ found: QuestionTranscription) -> Bool {
        found.isUsable && RenderedQuestion.untypesetMath(in: found) == nil
    }

    /// The reading kept under `key`; one kept before its maths was checked, and that can't be typeset, is dropped.
    private static func saved(for key: String) -> QuestionTranscription? {
        guard let found = cache.cachedScript(for: key) else { return nil }
        guard isKeepable(found) else {
            cache.remove(key)
            return nil
        }
        return found
    }

    /// Keeps an accepted reading of `images` that did not come from the fast model (the Mac's, read ahead), under the
    /// key a click looks up first, so the click finds it at once.
    static func store(_ found: QuestionTranscription, for images: [Data]) {
        guard !images.isEmpty, isKeepable(found) else { return }
        #if DEBUG
        if bypassesCache { return }
        #endif
        cache.store(found, for: key(for: images))
    }

    /// The reading of `images` if the caller `accepts` it (the clicked part, the numbers the Mac read); one it sets
    /// aside is asked for once more, in what is left of `placeholderLimit` (at least `minimumRetry`), and that
    /// answer, if accepted, is saved in its place. Nil when neither is accepted. A question whose second answer was
    /// set aside as well is not asked again (`rejectedAgain`): the same picture reads the same way.
    static func transcription(for images: [Data], accepting accepts: (QuestionTranscription) -> Bool) async -> QuestionTranscription? {
        let start = Date()
        guard let found = await transcription(for: images) else { return nil }
        if accepts(found) { return found }
        let id = key(for: images)
        if rejectedAgain.contains(id) {
            fastLog.info("not asked again: its reading was set aside twice")
            return nil
        }
        let left = placeholderLimit - Date().timeIntervalSince(start)
        guard left >= minimumRetry, let content = try? await reply(for: images, within: left) else { return nil }
        guard let again = transcription(fromContent: content), isKeepable(again), accepts(again) else {
            rejectedAgain.insert(id)
            return nil
        }
        #if DEBUG
        if bypassesCache { return again }
        #endif
        cache.store(again, for: id)
        return again
    }

    /// Whether a question's placeholder gives way to its crop: the session ended without a reading (failed, no
    /// key), or `placeholderLimit` has gone by since it was shown.
    static func placeholderGivesWay(elapsed: TimeInterval, sessionEnded: Bool) -> Bool {
        sessionEnded || elapsed >= placeholderLimit
    }

    /// The least time worth asking again in, when the first reading was set aside.
    static let minimumRetry: TimeInterval = 3

    #if DEBUG
    /// `-timeReadNoCache`: every reading is asked for, none kept or taken from the cache.
    nonisolated(unsafe) static var bypassesCache = false
    #endif

    enum Failure: LocalizedError {
        case unusable
        var errorDescription: String? { "The fast reading had no question in it." }
    }

    /// Reads the questions of a page ahead of a click, `prefetchWidth` at a time, into the cache a click reads
    /// from: one already read, failed or on its way is not asked again, and a click on one still coming joins it.
    static func prefetch(_ imageSets: [[Data]]) async {
        guard isAvailable else { return }
        var seen: Set<String> = []
        let pending = imageSets.filter { images in
            let key = key(for: images)
            return !images.isEmpty && seen.insert(key).inserted && saved(for: key) == nil
                && !failed.contains(key) && !failedAhead.contains(key)
        }
        await QuestionReading.$isPrereading.withValue(true) {
            for start in stride(from: 0, to: pending.count, by: prefetchWidth) {
                await withTaskGroup(of: Void.self) { group in
                    for images in pending[start..<min(start + prefetchWidth, pending.count)] {
                        group.addTask { _ = await transcription(for: images) }
                    }
                }
            }
        }
    }

    /// The pictures as sent: none larger than `maxImagePixels`.
    static func fitted(_ images: [Data]) -> [Data] {
        images.map { PageImage.fitted($0, maxPixels: maxImagePixels, quality: imageQuality) }
    }

    private static func reply(for images: [Data], within limit: TimeInterval = placeholderLimit) async throws -> String {
        let images = fitted(images)
        if let fetcher { return try await fetcher(images) }
        var key: String { KeychainStore.openRouterKey ?? "" }
        #if DEBUG
        // A scripted transport never touches the Keychain.
        var client = OpenRouterClient(apiKey: OpenRouterClient.transportOverride == nil ? key : "", model: model)
        #else
        var client = OpenRouterClient(apiKey: key, model: model)
        #endif
        client.usesLocalKey = true
        let asking = client
        return try await firstWholeQuestion { onContent in try await asking.fastQuestion(images: images, within: limit, onContent: onContent) }
    }

    /// The reply of `call` (which streams to its `onContent`) as soon as its "question" array has closed, or the
    /// whole reply if that comes first. The call itself runs to its end either way, so its cost is still counted.
    static func firstWholeQuestion(_ call: @escaping (_ onContent: @escaping (String) -> Void) async throws -> String) async throws -> String {
        let gate = ReplyGate()
        return try await withCheckedThrowingContinuation { continuation in
            gate.continuation = continuation
            Task { @MainActor in
                do {
                    let content = try await call { partial in
                        if let closed = closedQuestion(in: partial) { gate.finish(.success(closed)) }
                    }
                    gate.finish(.success(content))
                } catch {
                    gate.finish(.failure(error))
                }
            }
        }
    }

    /// The streamed reply so far, when its "question" array (or the bare array) has closed: the JSON to read.
    static func closedQuestion(in partial: String) -> String? {
        let text = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasSuffix("]") || text.hasSuffix("}") else { return nil }
        return [text, text + "}"].first { transcription(fromContent: $0) != nil }
    }

    /// Resumes its continuation once: the first of the closed array and the whole reply.
    private final class ReplyGate {
        var continuation: CheckedContinuation<String, Error>?
        func finish(_ result: Result<String, Error>) {
            guard let continuation else { return }
            self.continuation = nil
            continuation.resume(with: result)
        }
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
        text = withLatexEscapesRepaired(text)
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
        return QuestionTranscription(blocks: QuestionTranscription.cleanedPictureReading(blocks))
    }

    /// A LaTeX command the model wrote with one backslash where JSON has an escape of that letter («\frac» is a form
    /// feed and «rac», «\times» a tab and «imes»): its backslash doubled, so the command survives the JSON. CDI sheet
    /// 1(f) came back as «rac{rac{x}{x+1}}{x-1}». A real escape («\n» before a word) is left as it is.
    static func withLatexEscapesRepaired(_ text: String) -> String {
        text.replacingOccurrences(of: latexEscape, with: #"\\\\$1"#, options: .regularExpression)
    }

    private static let latexEscape = #"(?<!\\)\\((?:f(?:rac|orall)|b(?:eta|inom|ar|egin|oxed|igg?[lr]?|mod)|n(?:eq|abla|ot|eg|leq|geq)|r(?:ight|ho|angle|ceil|floor|m)|t(?:imes|heta|ext(?:bf|rm)?|an|anh|au|o|op|frac|ilde|riangle))(?![A-Za-z]))"#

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
    a line that is not printed there. Transcribe only the question: a section heading ("Secção II"), a marks \
    table, instructions or the next question that the picture also shows are not part of it. No Markdown: no \
    **bold**, no # headings, no | tables |; plain text, with $…$ only where the format below allows it. Keep every word exactly as printed, in its language: a Portuguese \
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

/// A wait bounded by the clock: `run` gives up on its work (cancelling it) once `limit` has gone by, or once
/// `firstContent` has with no word of the reply yet, and throws a timeout then, without waiting for the work
/// to notice. A request's own timeout does not do this: any byte (a keep-alive comment too) restarts it.
nonisolated enum FastDeadline {
    final class Progress: @unchecked Sendable {
        private let lock = NSLock()
        private var saw = false
        var sawContent: Bool {
            get { lock.withLock { saw } }
            set { lock.withLock { saw = newValue } }
        }
    }

    static func expired(elapsed: TimeInterval, sawContent: Bool, limit: TimeInterval, firstContent: TimeInterval?) -> Bool {
        if elapsed >= limit { return true }
        guard let firstContent, !sawContent else { return false }
        return elapsed >= firstContent
    }

    /// The clock is watched off the main actor: a busy main thread does not hold back the timeout.
    /// `now` is that clock, in seconds; tests give it one they move themselves.
    static func run<T>(
        limit: TimeInterval, firstContent: TimeInterval?, tick: Duration = .milliseconds(100),
        now: @escaping @Sendable () -> TimeInterval = { Date().timeIntervalSinceReferenceDate },
        _ work: @escaping (Progress) async throws -> T
    ) async throws -> T {
        let progress = Progress()
        let start = now()
        let gate = Gate<T>()
        return try await withCheckedThrowingContinuation { continuation in
            gate.open(continuation)
            let task = Task {
                do { gate.finish(.success(try await work(progress))) } catch { gate.finish(.failure(error)) }
            }
            gate.watch(Task.detached {
                while !Task.isCancelled {
                    try? await Task.sleep(for: tick)
                    guard !Task.isCancelled, gate.isOpen else { return }
                    if expired(elapsed: now() - start, sawContent: progress.sawContent, limit: limit, firstContent: firstContent) {
                        task.cancel()
                        gate.finish(.failure(URLError(.timedOut)))
                        return
                    }
                }
            })
        }
    }

    private final class Gate<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T, Error>?
        private var watcher: Task<Void, Never>?

        var isOpen: Bool { lock.withLock { continuation != nil } }

        func open(_ continuation: CheckedContinuation<T, Error>) {
            lock.withLock { self.continuation = continuation }
        }

        /// A watcher that comes after the work has finished is stopped at once.
        func watch(_ task: Task<Void, Never>) {
            let finished = lock.withLock { () -> Bool in
                watcher = task
                return continuation == nil
            }
            if finished { task.cancel() }
        }

        func finish(_ result: Result<T, Error>) {
            let (ready, watcher) = lock.withLock { () -> (CheckedContinuation<T, Error>?, Task<Void, Never>?) in
                defer { continuation = nil }
                return (continuation, self.watcher)
            }
            watcher?.cancel()
            ready?.resume(with: result)
        }
    }
}
