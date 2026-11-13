//
//  OpenRouterClient.swift
//  LearnLayer
//

import Foundation
import os
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Asks an LLM on OpenRouter for the JSON of steps that explains an equation.
struct OpenRouterClient {
    let apiKey: String
    let model: String
    /// Thinking tokens before the answer (`ModelRouting`); nil turns thinking off.
    var reasoningBudget: Int? = nil
    /// Sent only when the call goes through the LearnLayer API, so the server can enforce the plan.
    var routeArea: String? = nil
    var routeName: String? = nil
    var routeHasFigure: Bool? = nil
    /// Goes to OpenRouter with `apiKey` whatever the gateway would pick (the fast transcription model).
    var usesLocalKey = false
    /// The fast transcription asks the quickest provider first (`tuneForLatency`); its retry, any.
    var sortsByLatency = true

    private static let endpoint = URL(string: "https://openrouter.ai/api/v1/chat/completions")!

    #if DEBUG
    /// Tests: a URLSession with a scripted protocol, and the transport to use in place of the Keychain
    /// key or the signed-in session. Nothing reaches the network while these are set.
    static var sessionOverride: URLSession?
    static var transportOverride: AITransport?
    #endif

    private static var urlSession: URLSession {
        #if DEBUG
        sessionOverride ?? .shared
        #else
        .shared
        #endif
    }

    /// Some providers drop `response_format` on a stream and the model then
    /// writes a tool call (`<invoke name="respond">`) instead of JSON. Say so
    /// in the request, and read that markup back when it happens anyway.
    private static let jsonOnlyRule = """
    Reply with one JSON object only. No Markdown fence, no prose before or after it, and no tool call. \
    Never write <invoke>, <parameter>, <function_calls>, or <function_call>. The first character of the reply is {.
    """

    enum Failure: LocalizedError {
        case http(status: Int, message: String)
        case emptyReply(String)
        case unreadableReply(String)
        /// `finish_reason: length`. `partial` is whatever content came back before the limit; often empty.
        case cutOff(Int, partial: String = "")
        /// A streamed reply that broke off or ended unreadable.
        case stream(String)
        /// `-costCap` would be passed by this call. Nothing was sent.
        case costCap
        /// The LearnLayer API refused the call. `code` is `quota_daily`, `quota_weekly`, `quota_monthly`, `quota_cost`, `spend_kill`, or `rate_limited`.
        case gateway(status: Int, code: String, message: String)
        /// No local evaluation key and no signed-in session.
        case signedOut

        var errorDescription: String? {
            switch self {
            case .http(let status, let message):
                String(localized: "OpenRouter answered with error \(status): \(message)")
            case .emptyReply:
                String(localized: "OpenRouter sent an empty answer.")
            case .unreadableReply:
                String(localized: "The explanation came back in a form LearnLayer can’t read.")
            case .cutOff:
                String(localized: "The explanation was too long and got cut off. Try again.")
            case .stream:
                String(localized: "The explanation came back in a form LearnLayer can’t read.")
            case .costCap:
                String(localized: "The cost cap would be passed by the next call.")
            case .gateway(_, let code, _):
                switch code {
                case "quota_daily":
                    String(localized: "You’ve used today’s credits. They reset at midnight UTC.")
                case "quota_weekly":
                    String(localized: "You’ve used this week’s credits. They reset on Monday at 00:00 UTC.")
                case "quota_monthly", "quota_cost":
                    String(localized: "You’ve used this month’s credits. Upgrade to keep going.")
                case "spend_kill":
                    String(localized: "LearnLayer is paused right now. Try again later.")
                case "rate_limited":
                    String(localized: "Too many attempts. Wait a minute and try again.")
                default:
                    String(localized: "LearnLayer couldn’t complete that request.")
                }
            case .signedOut:
                String(localized: "Sign in to LearnLayer in Settings to get explanations.")
            }
        }

        /// What came back, for the evaluation report.
        var rawReply: String {
            switch self {
            case .http(_, let message): message
            case .emptyReply(let raw), .unreadableReply(let raw): raw
            case .cutOff(let tokens, let partial):
                "finish_reason=length: cut off at \(tokens) tokens, " + (partial.isEmpty ? "content empty" : "content: \(partial)")
            case .stream(let reason): "stream: \(reason)"
            case .costCap: "cost cap"
            case .gateway(let status, let code, let message): "gateway \(status) \(code): \(message)"
            case .signedOut: "signed out"
            }
        }
    }

    /// One allowed call's reservation. Settling it twice does nothing the second time.
    /// Available in release builds so `stream` can take `nil` when no cap is set.
    final class CallHold: @unchecked Sendable {
        private let lock = NSLock()
        private var estimate: Double?
        /// No reservation, used when `-costCap` is not set.
        init() {}
        fileprivate init(estimate: Double) { self.estimate = estimate }
        fileprivate func takeEstimate() -> Double? {
            lock.lock()
            defer { lock.unlock() }
            let value = estimate
            estimate = nil
            return value
        }
    }

    static func isCostCap(_ error: Error) -> Bool {
        if case Failure.costCap = error { return true }
        return false
    }

    static func isQuota(_ error: Error) -> Bool {
        guard case Failure.gateway(_, let code, _) = error else { return false }
        return code == "quota_daily" || code == "quota_weekly" || code == "quota_monthly" || code == "quota_cost" || code == "spend_kill"
    }

    static func isRateLimited(_ error: Error) -> Bool {
        guard case Failure.gateway(_, let code, _) = error else { return false }
        return code == "rate_limited"
    }

    /// A limit, not a wrong answer. Callers stop instead of asking a stronger model.
    static func isBlocked(_ error: Error) -> Bool {
        isCostCap(error) || isQuota(error) || isRateLimited(error)
    }

    static func isSignedOut(_ error: Error) -> Bool {
        if case Failure.signedOut = error { return true }
        return false
    }

    /// Reads a LearnLayer or OpenRouter error body. Gateway codes become `Failure.gateway`.
    static func classifiedFailure(status: Int, data: Data, fromGateway: Bool) -> Failure {
        let parsed = parsedError(in: data)
        guard fromGateway else { return .http(status: status, message: parsed.message) }
        let code = parsed.code ?? ""
        if status == 401 || code == "unauthorized" { return .signedOut }
        return .gateway(status: status, code: code, message: parsed.message)
    }

    private struct ParsedAPIError {
        var code: String?
        var message: String
    }

    private static func parsedError(in data: Data) -> ParsedAPIError {
        struct Body: Decodable {
            struct Detail: Decodable {
                let message: String?
                let code: String?
            }
            let error: Detail?
        }
        if let body = try? JSONDecoder().decode(Body.self, from: data) {
            let message = body.error?.message ?? ""
            return ParsedAPIError(code: body.error?.code, message: message.isEmpty ? errorMessage(in: data) : message)
        }
        return ParsedAPIError(code: nil, message: errorMessage(in: data))
    }

    func explanation(
        equation: String, context: String, history: String, language: String,
        study: EquationStudyAction? = nil, parsed: ParsedStandaloneMath? = nil, plan: String? = nil
    ) async throws -> ExplanationScript {
        try await explanationWithUsage(
            equation: equation, context: context, history: history, language: language, study: study, parsed: parsed, plan: plan
        ).script
    }

    /// Models that refuse to answer without thinking first; for them the
    /// request leaves reasoning to the model's default.
    private static var reasoningRequired: Set<String> = []

    /// Lifetime cost of every launch, reloaded from disk.
    static var ledger: CostLedger {
        loadLedgerIfNeeded()
        return ledgerStorage
    }
    /// What this launch has spent. `-costCap` compares this, not `ledger`.
    static var spentThisRun: Double { runCost }
    /// Calls recorded in this launch.
    static var callsThisRun: Int { runCalls }
    /// The paper evaluation's current item, so a parallel batch can still
    /// say what each question cost.
    @TaskLocal static var itemSpend: ItemSpend?
    /// A follow-up call inside an explanation already under way (hint→solve, lesson, TTS).
    @TaskLocal static var continuesExplanation = false
    /// `-costCap <dollars>`: this launch stops once its own spend passes it.
    static var costCap: Double?
    /// Set when a call was refused, or when a finished call still landed over the cap.
    /// The evaluation writes its report and then exits. `record` does not exit by itself.
    private(set) static var costCapExceeded = false
    /// Estimates held by calls that have been allowed and not yet billed.
    private static var reservedCost = 0.0
    private static let spendLock = NSLock()
    /// Tests point this at a temporary file. A unit test otherwise keeps the total in memory.
    static var ledgerFileOverride: URL?
    private static var ledgerStorage = CostLedger()
    private static var ledgerLoaded = false
    private static var runCost = 0.0
    private static var runCalls = 0

    /// What the next call is priced at before it is sent. High enough that a
    /// run stops under `-costCap`: about 8 000 tokens of prompt, 2 000 more
    /// per page image, and 5 000 tokens of reply. A solution with a page was
    /// billed near $0.07; reserving 2 500 tokens of reply ($0.045) let the
    /// next item start on the change.
    static func estimatedCallCost(model: String, imageCount: Int, maxTokens: Int) -> Double {
        let input = 8_000 + max(imageCount, 0) * 2_000
        let output = min(max(maxTokens, 256), 5_000)
        return ModelPrice.estimate(
            model: model, promptTokens: input, completionTokens: output, cachedTokens: 0, totalTokens: input + output
        )
    }

    /// True when `estimate` does not fit in what this run has left, counting
    /// calls already reserved. Sets the cap flag. Does not hold the estimate:
    /// the call reserves for itself, and this is the check before that call starts.
    static func exceedsCap(_ estimate: Double) -> Bool {
        spendLock.lock()
        defer { spendLock.unlock() }
        guard let cap = costCap else { return false }
        if runCost + reservedCost + estimate > cap {
            costCapExceeded = true
            return true
        }
        return false
    }

    /// Voice turns use a short prompt and a small completion budget; cap stays under \$0.05.
    static func estimatedVoiceTutorCallCost(model: String, maxTokens: Int) -> Double {
        let input = 2_400
        let output = min(max(maxTokens, 128), maxTokens)
        return ModelPrice.estimate(
            model: model, promptTokens: input, completionTokens: output, cachedTokens: 0, totalTokens: input + output
        )
    }

    /// True when `estimate` still fits under the cap, counting calls already
    /// in flight. The estimate stays reserved until `record` or `abandon`.
    static func reserve(estimate: Double) -> CallHold? {
        spendLock.lock()
        defer { spendLock.unlock() }
        guard let cap = costCap else { return CallHold() }
        if runCost + reservedCost + estimate > cap {
            costCapExceeded = true
            return nil
        }
        reservedCost += estimate
        return CallHold(estimate: estimate)
    }

    /// The call was not billed (it failed before a reply). Drops its reservation.
    static func abandon(_ hold: CallHold?) {
        guard let estimate = hold?.takeEstimate() else { return }
        spendLock.lock()
        reservedCost = max(0, reservedCost - estimate)
        spendLock.unlock()
    }

    /// Adds one reply. A missing cost is priced from the token counts, never added as zero.
    /// Does not exit: the caller writes what already finished, then stops.
    /// `served` is the model the reply names. When it is another model than `model`, the
    /// line is written under the served one, a warning is printed, and a missing cost is
    /// priced at the served model's rate. Returns the dollars billed.
    @discardableResult
    static func record(_ usage: ReportedUsage, model: String, served: String? = nil, hold: CallHold? = nil) -> Double {
        loadLedgerIfNeeded()
        let swapped = ServedModel.differs(requested: model, served: served)
        let billed = usage.billed(for: ServedModel.pricing(requested: model, served: served))
        let billedModel = swapped ? (ServedModel.cleaned(served) ?? model) : model
        if swapped {
            let line = ServedModel.warning(requested: model, served: billedModel, cost: billed)
            print(line)
            usageLogger.warning("\(line, privacy: .public)")
        }
        let released = hold?.takeEstimate() ?? 0
        spendLock.lock()
        reservedCost = max(0, reservedCost - released)
        ledgerStorage.add(cost: billed, tokens: usage.billedTokens)
        runCost += billed
        runCalls += 1
        if let cap = costCap, runCost > cap { costCapExceeded = true }
        let snapshot = ledgerStorage
        let url = ledgerFileURL
        spendLock.unlock()
        itemSpend?.add(cost: billed, tokens: usage.billedTokens)
        if let url {
            snapshot.save(to: url)
            UsageLog.append(
                UsageEntry(
                    date: Date(), model: billedModel, cost: billed, tokens: usage.billedTokens,
                    kind: SpeechPrice.isSpeechModel(model) ? UsageEntry.voiceKind : nil,
                    requested: model, served: ServedModel.cleaned(served),
                    inputTokens: usage.promptTokens, outputTokens: usage.completionTokens,
                    mismatch: swapped ? true : nil,
                    estimated: usage.estimated ? true : nil
                ),
                to: UsageLog.fileURL(besideLedger: url)
            )
        }
        return billed
    }

    private static let usageLogger = Logger(subsystem: "LearnLayer", category: "usage")

    static func resetLedgerForTesting(fileURL: URL?) {
        spendLock.lock()
        ledgerFileOverride = fileURL
        ledgerStorage = CostLedger()
        ledgerLoaded = false
        runCost = 0
        runCalls = 0
        reservedCost = 0
        costCap = nil
        costCapExceeded = false
        spendLock.unlock()
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
    }

    static func dropLedgerMemoryForTesting() {
        spendLock.lock()
        ledgerStorage = CostLedger()
        ledgerLoaded = false
        runCost = 0
        runCalls = 0
        reservedCost = 0
        costCapExceeded = false
        spendLock.unlock()
    }

    /// Runs `body` while `record` adds this item's own spend.
    static func tracking<T>(_ spend: ItemSpend, _ body: () async -> T) async -> T {
        await $itemSpend.withValue(spend) { await body() }
    }

    private static var ledgerFileURL: URL? {
        if let ledgerFileOverride { return ledgerFileOverride }
        if isRunningUnitTests { return nil }
        return CostLedger.defaultFileURL
    }

    private static var isRunningUnitTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        if environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil {
            return true
        }
        return ProcessInfo.processInfo.arguments.contains { $0.contains(".xctest") }
    }

    private static func loadLedgerIfNeeded() {
        guard !ledgerLoaded else { return }
        ledgerLoaded = true
        if let url = ledgerFileURL {
            ledgerStorage = CostLedger.load(from: url)
        }
    }
    /// Schemas a provider found too large to enforce strictly; for them the
    /// schema is described in the prompt and plain JSON is asked for instead.
    private static var looseSchemas: Set<String> = ["solution", "illustration"]

    /// The script plus what OpenRouter reports it cost, in US dollars (used by the evaluation).
    func explanationWithUsage(
        equation: String, context: String, history: String, language: String,
        study: EquationStudyAction? = nil, parsed: ParsedStandaloneMath? = nil, plan: String? = nil
    ) async throws -> (script: ExplanationScript, cost: Double?) {
        let (content, cost) = try await complete(
            system: ExplanationPrompt.system(language: language),
            user: ExplanationPrompt.user(equation: equation, context: context, history: history, study: study, parsed: parsed, plan: plan),
            schemaName: "explanation", schema: ExplanationPrompt.schema
        )
        return (try Self.script(fromContent: content), cost)
    }

    /// How long a solution asked without streaming may take. Nothing arrives until the whole answer is
    /// written, and Sonnet thinking over a page image took longer than the 90 s of other calls (CDI3 2025/26
    /// question 2, 8 Nov 2026): the stronger model's second pass then failed and the student got nothing.
    static let plainSolutionTimeout: TimeInterval = 180

    /// A worked solution for a group of exam questions.
    func solution(
        groupText: String, labels: [String] = [], figureNote: String?, images: [Data] = [], language: String
    ) async throws -> (solution: ProblemSolution, cost: Double?) {
        let (content, cost) = try await complete(
            system: ProblemPrompt.system(language: language),
            user: ProblemPrompt.user(groupText: groupText, labels: labels, figureNote: figureNote, transcribing: QuestionTranscription.isRequested(for: images)),
            images: images,
            // Thinking (for models that require it), cards and checks all come out
            // of this budget; a cut-off answer can't be read at all.
            schemaName: "solution", schema: ProblemPrompt.schema, maxTokens: ProblemPrompt.maxTokens(labels: labels),
            reasoningCap: ProblemPrompt.reasoningCap, timeout: Self.plainSolutionTimeout
        )
        return (try Self.decode(ProblemSolution.self, fromContent: content), cost)
    }

    /// The same, streamed: `onContent` gets the reply so far as it arrives
    /// (see `PartialJSON`). A tool-call reply is read back as JSON when it
    /// carries the object, and rejected as soon as it doesn't, so the caller
    /// does not pay for a second request it could have used. Throws
    /// `Failure.stream` when the stream breaks or ends unreadable, so the
    /// caller can ask again without streaming.
    func streamedSolution(
        groupText: String, labels: [String] = [], figureNote: String?, images: [Data] = [], language: String,
        onContent: @escaping (String) -> Void, onThinking: (() -> Void)? = nil
    ) async throws -> (solution: ProblemSolution, cost: Double?) {
        let (content, cost) = try await complete(
            system: ProblemPrompt.system(language: language),
            user: ProblemPrompt.user(groupText: groupText, labels: labels, figureNote: figureNote, transcribing: QuestionTranscription.isRequested(for: images)),
            images: images, schemaName: "solution", schema: ProblemPrompt.schema, maxTokens: ProblemPrompt.maxTokens(labels: labels),
            reasoningCap: ProblemPrompt.reasoningCap, onContent: onContent, onThinking: onThinking
        )
        do {
            return (try Self.decode(ProblemSolution.self, fromContent: content), cost)
        } catch {
            // decode already logged the whole reply. Asking again is the second charge;
            // a repaired card does not reach this catch.
            throw Failure.stream("ended unreadable")
        }
    }

    /// The question's blocks alone, from a small vision model (`FastTranscription`): the reply's text.
    /// With `onContent` it streams; a broken stream is asked once more, whole. A busy or failing provider
    /// (429, 5xx, a timeout) is asked once more at once with OpenRouter's default routing, in what is left
    /// of `limit`. The limits are by the clock (`FastDeadline`): the provider's keep-alive comments reset a
    /// request's own timeout, so a stalled provider would otherwise hold the question for as long as it likes.
    func fastQuestion(
        images: [Data], within limit: TimeInterval = FastTranscription.placeholderLimit, onContent: ((String) -> Void)? = nil
    ) async throws -> String {
        let start = Date()
        func ask(_ client: OpenRouterClient, _ onContent: ((String) -> Void)?, timeout: TimeInterval) async throws -> String {
            try await client.complete(
                system: FastTranscription.system, user: "Transcribe the question in the picture.", images: images,
                schemaName: Self.fastQuestionSchema, schema: FastTranscription.schema,
                maxTokens: FastTranscription.maxTokens, timeout: timeout, onContent: onContent
            ).content
        }
        func attempt(_ client: OpenRouterClient, timeout: TimeInterval, limit: TimeInterval, firstContent: TimeInterval?) async throws -> String {
            try await FastDeadline.run(limit: limit, firstContent: firstContent) { progress in
                guard let onContent else { return try await ask(client, nil, timeout: timeout) }
                do {
                    return try await ask(client, { progress.sawContent = true; onContent($0) }, timeout: timeout)
                } catch Failure.stream {
                    return try await ask(client, nil, timeout: timeout)
                }
            }
        }
        do {
            // No word within `timeout` and the quickest provider is given up for any other; words coming, it has the whole limit.
            return try await attempt(self, timeout: FastTranscription.timeout, limit: limit, firstContent: FastTranscription.timeout)
        } catch where Self.isProviderHiccup(error) {
            let left = limit - Date().timeIntervalSince(start)
            guard left >= 1 else { throw error }
            var anyProvider = self
            anyProvider.sortsByLatency = false
            return try await attempt(anyProvider, timeout: left, limit: left, firstContent: nil)
        }
    }

    #if DEBUG
    /// `-timeRead`: the provider and model that wrote the last streamed reply, as OpenRouter names them.
    nonisolated(unsafe) static var lastStreamProvider: String?
    #endif

    static let fastQuestionSchema = "fastQuestion"

    /// Rate limited, a provider's own error, or no answer in time: another provider may well answer.
    static func isProviderHiccup(_ error: Error) -> Bool {
        if let urlError = error as? URLError { return urlError.code == .timedOut }
        if case Failure.http(let status, _) = error { return status == 429 || (500..<600).contains(status) }
        if case Failure.gateway(let status, _, _) = error { return status == 429 || (500..<600).contains(status) }
        return false
    }

    /// The on-click question reading waits on nothing it can skip: the provider that answers first (`quickest`;
    /// the others still stand behind it), and no thinking (none sent back either), unless the model insists on it.
    static func tuneForLatency(_ body: inout [String: Any], quickest: Bool = true) {
        if quickest { body["provider"] = ["sort": "latency", "allow_fallbacks": true] }
        if var reasoning = body["reasoning"] as? [String: Any], reasoning["enabled"] as? Bool == false {
            reasoning["exclude"] = true
            body["reasoning"] = reasoning
        }
    }

    /// Only a transcription of the figure(s) the questions rely on.
    func transcribeFigure(questions: String, images: [Data], language: String) async throws -> (figure: String, cost: Double?) {
        let (content, cost) = try await complete(
            system: FigureTranscription.system(language: language),
            user: "Questions:\n" + questions,
            images: images,
            schemaName: "figure", schema: FigureTranscription.schema, maxTokens: 5000
        )
        return (try Self.decode(FigureTranscription.Reply.self, fromContent: content).figure, cost)
    }

    /// The same question with new numbers, to practise.
    func variant(groupText: String, label: String, asks: String, formula: String, avoiding: [String], language: String) async throws -> ProblemVariant {
        let (content, _) = try await complete(
            system: VariantPrompt.system(language: language),
            user: VariantPrompt.user(groupText: groupText, label: label, asks: asks, formula: formula, avoiding: avoiding),
            schemaName: "variant", schema: VariantPrompt.schema
        )
        return try Self.decode(ProblemVariant.self, fromContent: content)
    }

    /// An illustration of one exam question part, for the app to draw.
    func illustration(
        groupText: String, part: ProblemSolution.Part, figure: String?, language: String, note: String? = nil, images: [Data] = []
    ) async throws -> Illustration {
        let (content, _) = try await complete(
            system: IllustrationPrompt.system(language: language),
            user: IllustrationPrompt.user(groupText: groupText, part: part, figure: figure) + (note.map { "\n\n" + $0 } ?? ""),
            images: images,
            schemaName: "illustration", schema: IllustrationPrompt.schema, maxTokens: 8000
        )
        return try Self.decode(Illustration.self, fromContent: content)
    }

    /// The system and user text `voiceTutor` sends. Haiku or Sonnet is told the answer will be spoken aloud.
    static func voiceTutorRequest(
        transcript: String, question: String, page: String, subject: String?, language: String,
        questionLabel: String? = nil, workContext: String? = nil, focus: VoiceTutorFocus = .unspecified,
        directive: String? = nil
    ) -> (system: String, user: String) {
        VoiceTutorPrompt.request(
            transcript: transcript, question: question, page: page, subject: subject, language: language,
            questionLabel: questionLabel, workContext: workContext, focus: focus, directive: directive
        )
    }

    /// A spoken explanation and the marks to draw while it is said.
    /// The caller picks Haiku or Sonnet with `VoiceTutorRouting`.
    func voiceTutor(
        transcript: String, question: String, page: String, subject: String?, language: String,
        questionLabel: String? = nil, workContext: String? = nil, focus: VoiceTutorFocus = .unspecified,
        directive: String? = nil, onContent: ((String) -> Void)? = nil
    ) async throws -> VoiceTutorReply {
        let request = Self.voiceTutorRequest(
            transcript: transcript, question: question, page: page, subject: subject, language: language,
            questionLabel: questionLabel, workContext: workContext, focus: focus, directive: directive
        )
        return try await Self.voiceTurn(user: request.user, language: language.lowercased().hasPrefix("english") ? .en : .pt) { user, maxTokens in
            // Only the first call streams: a retry or a continuation is a new JSON, read whole.
            if let onContent, user == request.user {
                do {
                    return try await complete(
                        system: request.system, user: user,
                        schemaName: "voiceTutor", schema: VoiceTutorPrompt.schema, maxTokens: maxTokens, onContent: onContent
                    ).content
                } catch Failure.stream {
                    // A broken stream: ask once more without streaming, as the solution does.
                }
            }
            return try await complete(
                system: request.system, user: user,
                schemaName: "voiceTutor", schema: VoiceTutorPrompt.schema, maxTokens: maxTokens
            ).content
        }
    }

    /// One voice turn: the first call, one retry, and up to `maxContinuations` for a reply cut off
    /// at the token limit. `send` returns the model's content or throws `cutOff` (with what arrived)
    /// or `emptyReply`. Separate from the network so a recorded reply can be replayed.
    static func voiceTurn(
        user: String, language: TutorLanguage = .pt, send: (_ user: String, _ maxTokens: Int) async throws -> String
    ) async throws -> VoiceTutorReply {
        var lastContent = ""
        var lastCut: Int?
        var accumulated: VoiceTutorReply?

        func call(_ text: String, _ maxTokens: Int) async throws -> String {
            do {
                lastCut = nil
                lastContent = try await send(text, maxTokens)
            } catch Failure.cutOff(let tokens, let partial) {
                lastCut = tokens
                lastContent = partial
                throw Failure.cutOff(tokens, partial: partial)
            } catch Failure.emptyReply {
                lastContent = ""
            }
            return lastContent
        }
        func usable(_ content: String) -> VoiceTutorReply? {
            guard let reply = try? VoiceTutorReply.decode(from: content), !reply.spoken.isEmpty else { return nil }
            return reply
        }

        var note: String?
        for _ in 0..<2 {
            do {
                let content = try await call(note.map { user + "\n\n" + $0 } ?? user, VoiceTutorPrompt.initialMaxTokens)
                if let reply = try? VoiceTutorReply.decode(from: content), !reply.isDegenerate { return reply }
                note = VoiceTutorPrompt.retryNote
            } catch Failure.cutOff {
                // Cut off with nothing to speak (the budget went before the answer): ask again, shorter.
                if let partial = usable(lastContent) { accumulated = partial; break }
                note = VoiceTutorPrompt.shortNote
            }
        }
        if accumulated == nil {
            if lastCut == nil, let partial = usable(lastContent) { return partial }
            if let tokens = lastCut { throw Failure.cutOff(tokens, partial: lastContent) }
            throw lastContent.isEmpty
                ? Failure.emptyReply("finish_reason=stop: content empty")
                : Failure.unreadableReply(lastContent)
        }

        for _ in 0..<VoiceTutorPrompt.maxContinuations {
            do {
                let user = user + "\n\n" + VoiceTutorPrompt.continuationUser(partialJSON: lastContent, language: language)
                let content = try await call(user, VoiceTutorPrompt.continuationMaxTokens)
                guard let reply = try? VoiceTutorReply.decode(from: content), !reply.isDegenerate else { return accumulated! }
                return accumulated!.merged(with: reply)
            } catch Failure.cutOff {
                if let partial = usable(lastContent) { accumulated = accumulated!.merged(with: partial) }
            }
        }
        return accumulated!
    }

    /// Whether a graph or a diagram would make this explanation clearer. A short call to the fast model.
    func visualAid(groupText: String, subject: String, part: ProblemSolution.Part, language: String) async throws -> VisualAid {
        let (content, _) = try await complete(
            system: VisualAidPrompt.system(language: language),
            user: VisualAidPrompt.user(groupText: groupText, subject: subject, part: part),
            schemaName: "visual", schema: VisualAidPrompt.schema, maxTokens: 500
        )
        return try Self.decode(VisualAid.self, fromContent: content)
    }

    /// Help with a selected passage.
    func textHelp(passage: String, context: String, image: Data? = nil, language: String) async throws -> TextHelp {
        let (content, _) = try await complete(
            system: TextHelpPrompt.system(language: language),
            user: TextHelpPrompt.user(passage: passage, context: context),
            images: image.map { [$0] } ?? [],
            schemaName: "passage", schema: TextHelpPrompt.schema
        )
        return try Self.decode(TextHelp.self, fromContent: content)
    }

    /// A short JSON call (the question classifier). `timeout` is the request's own limit.
    func briefJSON(
        system: String, user: String, images: [Data], schemaName: String, schema: [String: Any], maxTokens: Int, timeout: TimeInterval
    ) async throws -> String {
        try await complete(
            system: system, user: user, images: images, schemaName: schemaName, schema: schema,
            maxTokens: maxTokens, timeout: timeout
        ).content
    }

    /// `briefJSON`, streamed: `onContent` gets the reply so far as it arrives (see `PartialJSON`).
    /// Throws `Failure.stream` when the stream breaks, so the caller can ask again without streaming.
    func streamedJSON(
        system: String, user: String, images: [Data], schemaName: String, schema: [String: Any], maxTokens: Int, timeout: TimeInterval,
        onContent: @escaping (String) -> Void
    ) async throws -> String {
        try await complete(
            system: system, user: user, images: images, schemaName: schemaName, schema: schema,
            maxTokens: maxTokens, timeout: timeout, onContent: onContent
        ).content
    }

    /// Sends one request with a strict JSON schema and returns the reply's text.
    private func complete(
        system: String, user: String, images: [Data] = [], schemaName: String, schema: [String: Any], maxTokens: Int = 4000,
        reasoningCap: Int? = nil, timeout: TimeInterval = 90, onContent: ((String) -> Void)? = nil,
        onThinking: (() -> Void)? = nil
    ) async throws -> (content: String, cost: Double?) {
        for _ in 0..<3 {
            do {
                return try await send(
                    system: system, user: user, images: images, schemaName: schemaName, schema: schema,
                    maxTokens: maxTokens, reasoningCap: reasoningCap, timeout: timeout, onContent: onContent, onThinking: onThinking
                )
            } catch Failure.http(400, let message) where message.localizedCaseInsensitiveContains("reasoning is mandatory") {
                // Asked again only when the request changes; the same one gets the same refusal.
                guard Self.reasoningRequired.insert(model).inserted else { throw Failure.http(status: 400, message: message) }
            } catch Failure.http(400, let message) where message.localizedCaseInsensitiveContains("grammar is too large")
                || message.localizedCaseInsensitiveContains("schema") && message.localizedCaseInsensitiveContains("too") {
                guard Self.looseSchemas.insert(schemaName).inserted else { throw Failure.http(status: 400, message: message) }
            }
        }
        return try await send(
            system: system, user: user, images: images, schemaName: schemaName, schema: schema,
            maxTokens: maxTokens, reasoningCap: reasoningCap, timeout: timeout, onContent: onContent, onThinking: onThinking
        )
    }

    /// The request's "reasoning" field. `cap` (a solve's) bounds the thinking whichever way it is on.
    static func reasoning(budget: Int?, required: Bool, maxTokens: Int, cap: Int? = nil) -> [String: Any] {
        if let budget, budget > 0 {
            // Chosen for this model: the answer still keeps most of the budget.
            return ["max_tokens": min(budget, maxTokens / 2, cap ?? .max)]
        }
        if required {
            // This model must think first: cap that, so the answer itself
            // keeps most of the token budget. 1 024 is the least a provider accepts.
            return ["max_tokens": max(1024, min(4000, maxTokens / 4, cap ?? .max))]
        }
        // The answer is short and structured; thinking first only adds
        // delay and eats the token budget.
        return ["enabled": false]
    }

    private func send(
        system: String, user: String, images: [Data], schemaName: String, schema: [String: Any], maxTokens: Int,
        reasoningCap: Int? = nil, timeout: TimeInterval = 90, onContent: ((String) -> Void)? = nil,
        onThinking: (() -> Void)? = nil
    ) async throws -> (content: String, cost: Double?) {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("LearnLayer", forHTTPHeaderField: "X-Title")
        var body: [String: Any] = [
            "model": model,
            "temperature": 0.3,
            "usage": ["include": true],
            // Room for the whole JSON; a cut-off reply can't be read at all.
            "max_tokens": maxTokens,
        ]
        if Self.looseSchemas.contains(schemaName) {
            // Too big to enforce: describe it instead, and ask for JSON.
            let described = (try? JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys]))
                .flatMap { String(data: $0, encoding: .utf8) } ?? ""
            body["response_format"] = ["type": "json_object"]
            body["messages"] = [
                ["role": "system", "content": OpenRouterMessages.systemContent(
                    system: system + "\n\nMatch this JSON schema:\n" + described, model: model, jsonOnlyRule: Self.jsonOnlyRule
                )],
                ["role": "user", "content": OpenRouterMessages.userContent(text: user, images: images)],
            ]
        } else {
            body["response_format"] = [
                "type": "json_schema",
                "json_schema": ["name": schemaName, "strict": true, "schema": schema],
            ]
            body["messages"] = [
                ["role": "system", "content": OpenRouterMessages.systemContent(system: system, model: model, jsonOnlyRule: Self.jsonOnlyRule)],
                ["role": "user", "content": OpenRouterMessages.userContent(text: user, images: images)],
            ]
        }
        body["reasoning"] = Self.reasoning(
            budget: reasoningBudget, required: Self.reasoningRequired.contains(model), maxTokens: maxTokens, cap: reasoningCap
        )
        if schemaName == Self.fastQuestionSchema { Self.tuneForLatency(&body, quickest: sortsByLatency) }
        let estimate = schemaName == "voiceTutor"
            ? Self.estimatedVoiceTutorCallCost(model: model, maxTokens: maxTokens)
            : Self.estimatedCallCost(model: model, imageCount: images.count, maxTokens: maxTokens)
        guard let hold = Self.reserve(estimate: estimate) else { throw Failure.costCap }
        defer { Self.abandon(hold) }

        #if DEBUG
        // A scripted transport never touches the Keychain or the saved session.
        let transport: AITransport
        if let forced = Self.transportOverride { transport = forced }
        else if usesLocalKey, !apiKey.isEmpty { transport = AIGateway.localTransport(key: apiKey) }
        else { transport = await AIGateway.transport(passedKey: apiKey, purpose: .chat) }
        #else
        let transport = usesLocalKey && !apiKey.isEmpty
            ? AIGateway.localTransport(key: apiKey) : await AIGateway.transport(passedKey: apiKey, purpose: .chat)
        #endif
        guard !transport.bearer.isEmpty else { throw Failure.signedOut }
        APICallLog.note(schemaName, id: APICallLog.id(for: user), detail: model + (onContent != nil ? " stream" : ""))
        request.url = transport.url
        request.setValue("Bearer \(transport.bearer)", forHTTPHeaderField: "Authorization")
        if transport.kind == .backend {
            if let routeArea { request.setValue(routeArea, forHTTPHeaderField: "X-LearnLayer-Area") }
            if let routeName { request.setValue(routeName, forHTTPHeaderField: "X-LearnLayer-Route") }
            if let routeHasFigure { request.setValue(routeHasFigure ? "1" : "0", forHTTPHeaderField: "X-LearnLayer-Figure") }
            if Self.continuesExplanation { request.setValue("1", forHTTPHeaderField: "X-LearnLayer-Continuation") }
            request.setValue("chat", forHTTPHeaderField: "X-LearnLayer-Purpose")
        }
        let fromGateway = transport.kind == .backend

        if let onContent {
            body["stream"] = true
            request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
            return try await stream(request, maxTokens: maxTokens, hold: hold, fromGateway: fromGateway, onContent: onContent, onThinking: onThinking)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])

        let (data, http) = try await perform(request, fromGateway: fromGateway)
        let status = http.statusCode
        guard (200..<300).contains(status) else {
            throw Self.classifiedFailure(status: status, data: data, fromGateway: fromGateway)
        }
        let usage = ReportedUsage(responseBody: data)
        // A cut-off reply was still billed, so it counts before the throw.
        let billed = Self.record(usage, model: model, served: ReportedUsage.servedModel(responseBody: data), hold: hold)
        if Self.finishReason(in: data) == "length" {
            throw Failure.cutOff(maxTokens, partial: (try? Self.content(ofResponse: data)) ?? "")
        }
        return (try Self.content(ofResponse: data), billed)
    }

    /// Reads a streamed reply (server-sent events): each `data:` line carries
    /// a piece of the content; comments (": OPENROUTER PROCESSING") keep the
    /// connection alive; the last chunk carries the usage.
    /// One attempt, then a single refresh if the LearnLayer API says the access token expired.
    private func perform(_ request: URLRequest, fromGateway: Bool) async throws -> (Data, HTTPURLResponse) {
        var current = request
        var refreshed = false
        while true {
            let (data, response) = try await Self.urlSession.data(for: current)
            let http = (response as? HTTPURLResponse) ?? HTTPURLResponse(url: current.url ?? Self.endpoint, statusCode: 0, httpVersion: nil, headerFields: nil)!
            if http.statusCode == 401, fromGateway, !refreshed, let token = await AIGateway.forceRefresh() {
                refreshed = true
                current.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                continue
            }
            return (data, http)
        }
    }

    /// `onThinking` hears that the model is thinking (reasoning arriving before any text): it is at work, not stalled.
    private func stream(
        _ request: URLRequest, maxTokens: Int, hold: CallHold?, fromGateway: Bool, onContent: (String) -> Void,
        onThinking: (() -> Void)? = nil
    ) async throws -> (content: String, cost: Double?) {
        var current = request
        var refreshed = false
        while true {
            let (bytes, response) = try await Self.urlSession.bytes(for: current)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401, fromGateway, !refreshed, let token = await AIGateway.forceRefresh() {
                refreshed = true
                current.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                continue
            }
            if !(200..<300).contains(status) {
                var data = Data()
                for try await byte in bytes { data.append(byte) }
                throw Self.classifiedFailure(status: status, data: data, fromGateway: fromGateway)
            }
            return try await consume(bytes)
        }

        func consume(_ bytes: URLSession.AsyncBytes) async throws -> (content: String, cost: Double?) {
        struct Chunk: Decodable {
            struct Choice: Decodable {
                struct Delta: Decodable { let content: String?; let reasoning: String? }
                let delta: Delta?
                let finish_reason: String?
            }
            struct ErrorBody: Decodable { let message: String }
            let choices: [Choice]?
            let usage: ReportedUsage?
            let error: ErrorBody?
            let provider: String?
            let model: String?
        }
        var content = "", finish: String?, done = false
        var running = ReportedUsage()
        var served: String?
        var toolCallSettled = false
        // A stream that breaks or is rejected was still billed. Count it on the way out.
        defer {
            // Closed before the usage chunk (the question was whole, or the stream broke): billed all the same.
            if running.cost == nil, running.billedTokens == 0 {
                running = ReportedUsage.estimate(requestBody: request.httpBody, replyCharacters: content.count)
            }
            Self.record(running, model: model, served: served, hold: hold)
        }
        do {
            for try await line in bytes.lines {
                guard line.hasPrefix("data:") else { continue }
                let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if payload == "[DONE]" { done = true; break }
                guard let chunk = try? JSONDecoder().decode(Chunk.self, from: Data(payload.utf8)) else { continue }
                if let error = chunk.error { throw Failure.stream("error mid-stream: \(error.message)") }
                #if DEBUG
                if let provider = chunk.provider { Self.lastStreamProvider = provider + " / " + (chunk.model ?? model) }
                #endif
                if let named = ServedModel.cleaned(chunk.model) { served = named }
                if let reason = chunk.choices?.first?.finish_reason { finish = reason }
                if let usage = chunk.usage { running.merge(usage) }
                if content.isEmpty, let thought = chunk.choices?.first?.delta?.reasoning, !thought.isEmpty { onThinking?() }
                if let piece = chunk.choices?.first?.delta?.content, !piece.isEmpty, !toolCallSettled {
                    content += piece
                    switch StreamedReply.event(for: content) {
                    case .forward:
                        onContent(content)
                    case .hold:
                        break
                    case .json(let json):
                        // The whole answer is in. Keep reading so the usage chunk still arrives.
                        content = json
                        toolCallSettled = true
                        onContent(content)
                    case .reject:
                        // Stop the body here. Waiting it out, then asking again, is the double charge.
                        throw Failure.stream("tool-call markup instead of JSON")
                    }
                }
            }
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure.stream("broke off: \(error.localizedDescription)")
        }
        if !toolCallSettled, case .json(let json) = StreamedReply.event(for: content) {
            content = json
            toolCallSettled = true
        } else if !toolCallSettled, StreamedReply.event(for: content) == .hold {
            // A tool call cut off by the token limit is the usual cut-off, not a second request for the same format.
            if finish == "length" { throw Failure.cutOff(maxTokens, partial: content) }
            throw Failure.stream("tool-call markup instead of JSON")
        }
        if finish == "length", !toolCallSettled { throw Failure.cutOff(maxTokens, partial: content) }
        guard done || finish != nil || toolCallSettled else { throw Failure.stream("ended before the reply was finished") }
        guard !content.isEmpty else { throw Failure.stream("empty") }
        return (content, running.billed(for: ServedModel.pricing(requested: model, served: served)))
        }
    }

    private static func finishReason(in data: Data) -> String? {
        struct Body: Decodable {
            struct Choice: Decodable { let finish_reason: String? }
            let choices: [Choice]?
        }
        return (try? JSONDecoder().decode(Body.self, from: data))?.choices?.first?.finish_reason
    }

    /// Reads the script out of an OpenRouter chat completion response.
    static func script(fromResponse data: Data) throws -> ExplanationScript {
        try script(fromContent: try content(ofResponse: data))
    }

    /// The text of the first choice in a chat completion response.
    static func content(ofResponse data: Data) throws -> String {
        struct Completion: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String? }
                let message: Message
            }
            let choices: [Choice]
        }
        let completion = try JSONDecoder().decode(Completion.self, from: data)
        guard let content = completion.choices.first?.message.content, !content.isEmpty else {
            throw Failure.emptyReply(String(data: data.prefix(1500), encoding: .utf8) ?? "")
        }
        return content
    }

    /// A dropped connection or a gateway error, not a bad answer. `-solve` retries these.
    static func isTransient(_ error: Error) -> Bool {
        if error is CancellationError || isQuota(error) || isRateLimited(error) || isSignedOut(error) { return false }
        if let urlError = error as? URLError { return NetworkFailure.isRetryable(urlCode: urlError.code) }
        if case Failure.http(let status, _) = error { return NetworkFailure.isRetryable(status: status) }
        if case Failure.gateway(let status, _, _) = error { return NetworkFailure.isRetryable(status: status) }
        return false
    }

    static let networkFailurePrefix = NetworkFailure.messagePrefix

    static func isTransientMessage(_ message: String) -> Bool {
        NetworkFailure.isRetryableMessage(message)
    }

    /// Decodes the model's JSON, tolerating a Markdown code fence around it.
    static func script(fromContent content: String) throws -> ExplanationScript {
        try decode(ExplanationScript.self, fromContent: content)
    }

    static func decode<T: Decodable>(_ type: T.Type, fromContent content: String) throws -> T {
        let content = ToolCallMarkup.jsonObject(in: content) ?? content
        guard let start = content.firstIndex(of: "{"), let end = content.lastIndex(of: "}") else {
            logUnreadable(content, reason: "no JSON object")
            throw Failure.unreadableReply(content)
        }
        let slice = String(content[start...end])
        let repaired = SolutionJSON.repaired(slice)
        var attempts = [slice]
        if repaired != slice { attempts.append(repaired) }
        if let closed = PartialJSON.repaired(slice), !attempts.contains(closed) { attempts.append(closed) }
        var lastError: Error?
        for candidate in attempts {
            do {
                return try JSONDecoder().decode(T.self, from: Data(candidate.utf8))
            } catch {
                lastError = error
            }
        }
        logUnreadable(content, reason: String(describing: lastError))
        throw Failure.unreadableReply(content)
    }

    /// The whole reply, not a prefix. A cut at 1500 hid the broken card.
    private static func logUnreadable(_ content: String, reason: String) {
        #if DEBUG
        print("Unreadable solution JSON (\(reason)):\n\(content)")
        #endif
    }

    private static func errorMessage(in data: Data) -> String {
        struct ErrorBody: Decodable {
            struct Detail: Decodable { let message: String }
            let error: Detail
        }
        if let body = try? JSONDecoder().decode(ErrorBody.self, from: data) { return body.error.message }
        return String(data: data.prefix(200), encoding: .utf8) ?? ""
    }
}
