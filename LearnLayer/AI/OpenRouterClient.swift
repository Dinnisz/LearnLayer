//
//  OpenRouterClient.swift
//  LearnLayer
//

import Foundation

/// Asks an LLM on OpenRouter for the JSON of steps that explains an equation.
struct OpenRouterClient {
    let apiKey: String
    let model: String

    private static let endpoint = URL(string: "https://openrouter.ai/api/v1/chat/completions")!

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
        case cutOff(Int)
        /// A streamed reply that broke off or ended unreadable.
        case stream(String)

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
            }
        }

        /// What came back, for the evaluation report.
        var rawReply: String {
            switch self {
            case .http(_, let message): message
            case .emptyReply(let raw), .unreadableReply(let raw): raw
            case .cutOff(let tokens): "cut off at \(tokens) tokens"
            case .stream(let reason): "stream: \(reason)"
            }
        }
    }

    func explanation(equation: String, context: String, history: String, language: String) async throws -> ExplanationScript {
        try await explanationWithUsage(equation: equation, context: context, history: history, language: language).script
    }

    /// Models that refuse to answer without thinking first; for them the
    /// request leaves reasoning to the model's default.
    private static var reasoningRequired: Set<String> = []

    #if DEBUG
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
    /// `-costCap <dollars>`: this launch stops once its own spend passes it.
    static var costCap: Double?
    /// Tests point this at a temporary file. A unit test otherwise keeps the total in memory.
    static var ledgerFileOverride: URL?
    private static var ledgerStorage = CostLedger()
    private static var ledgerLoaded = false
    private static var runCost = 0.0
    private static var runCalls = 0

    /// Adds one reply. A missing cost is priced from the token counts, never added as zero.
    static func record(_ usage: ReportedUsage, model: String) {
        loadLedgerIfNeeded()
        let billed = usage.billed(for: model)
        ledgerStorage.add(cost: billed, tokens: usage.billedTokens)
        runCost += billed
        runCalls += 1
        itemSpend?.add(cost: billed, tokens: usage.billedTokens)
        if let url = ledgerFileURL {
            ledgerStorage.save(to: url)
        }
        if let cap = costCap, runCost > cap {
            let kept = ledgerFileURL?.path ?? "memory"
            print("Cost cap passed: $\(runCost) > $\(cap) after \(runCalls) calls this run. Lifetime total $\(ledgerStorage.cost) is kept in \(kept).")
            exit(3)
        }
    }

    static func resetLedgerForTesting(fileURL: URL?) {
        ledgerFileOverride = fileURL
        ledgerStorage = CostLedger()
        ledgerLoaded = false
        runCost = 0
        runCalls = 0
        costCap = nil
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
    }

    static func dropLedgerMemoryForTesting() {
        ledgerStorage = CostLedger()
        ledgerLoaded = false
        runCost = 0
        runCalls = 0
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
    #endif
    /// Schemas a provider found too large to enforce strictly; for them the
    /// schema is described in the prompt and plain JSON is asked for instead.
    private static var looseSchemas: Set<String> = ["solution", "illustration"]

    /// The script plus what OpenRouter reports it cost, in US dollars (used by the evaluation).
    func explanationWithUsage(
        equation: String, context: String, history: String, language: String
    ) async throws -> (script: ExplanationScript, cost: Double?) {
        let (content, cost) = try await complete(
            system: ExplanationPrompt.system(language: language),
            user: ExplanationPrompt.user(equation: equation, context: context, history: history),
            schemaName: "explanation", schema: ExplanationPrompt.schema
        )
        return (try Self.script(fromContent: content), cost)
    }

    /// A worked solution for a group of exam questions.
    func solution(
        groupText: String, labels: [String] = [], figureNote: String?, images: [Data] = [], language: String
    ) async throws -> (solution: ProblemSolution, cost: Double?) {
        let (content, cost) = try await complete(
            system: ProblemPrompt.system(language: language),
            user: ProblemPrompt.user(groupText: groupText, labels: labels, figureNote: figureNote),
            images: images,
            // Thinking (for models that require it), cards and checks all come out
            // of this budget; a cut-off answer can't be read at all.
            schemaName: "solution", schema: ProblemPrompt.schema, maxTokens: 16000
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
        onContent: @escaping (String) -> Void
    ) async throws -> (solution: ProblemSolution, cost: Double?) {
        let (content, cost) = try await complete(
            system: ProblemPrompt.system(language: language),
            user: ProblemPrompt.user(groupText: groupText, labels: labels, figureNote: figureNote),
            images: images, schemaName: "solution", schema: ProblemPrompt.schema, maxTokens: 16000, onContent: onContent
        )
        do {
            return (try Self.decode(ProblemSolution.self, fromContent: content), cost)
        } catch {
            throw Failure.stream("ended unreadable: \(error)")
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
    func illustration(groupText: String, part: ProblemSolution.Part, figure: String?, language: String, note: String? = nil) async throws -> Illustration {
        let (content, _) = try await complete(
            system: IllustrationPrompt.system(language: language),
            user: IllustrationPrompt.user(groupText: groupText, part: part, figure: figure) + (note.map { "\n\n" + $0 } ?? ""),
            schemaName: "illustration", schema: IllustrationPrompt.schema, maxTokens: 8000
        )
        return try Self.decode(Illustration.self, fromContent: content)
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

    /// Sends one request with a strict JSON schema and returns the reply's text.
    private func complete(
        system: String, user: String, images: [Data] = [], schemaName: String, schema: [String: Any], maxTokens: Int = 4000,
        onContent: ((String) -> Void)? = nil
    ) async throws -> (content: String, cost: Double?) {
        for _ in 0..<3 {
            do {
                return try await send(
                    system: system, user: user, images: images, schemaName: schemaName, schema: schema, maxTokens: maxTokens, onContent: onContent
                )
            } catch Failure.http(400, let message) where message.localizedCaseInsensitiveContains("reasoning is mandatory") {
                Self.reasoningRequired.insert(model)
            } catch Failure.http(400, let message) where message.localizedCaseInsensitiveContains("grammar is too large")
                || message.localizedCaseInsensitiveContains("schema") && message.localizedCaseInsensitiveContains("too") {
                Self.looseSchemas.insert(schemaName)
            }
        }
        return try await send(
            system: system, user: user, images: images, schemaName: schemaName, schema: schema, maxTokens: maxTokens, onContent: onContent
        )
    }

    private func send(
        system: String, user: String, images: [Data], schemaName: String, schema: [String: Any], maxTokens: Int,
        onContent: ((String) -> Void)? = nil
    ) async throws -> (content: String, cost: Double?) {
        // With a picture of the page, the message carries the text and the image.
        let userContent: Any = images.isEmpty ? user : (
            [["type": "text", "text": user]]
                + images.map { ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + $0.base64EncodedString()]] }
        ) as [[String: Any]]
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 90)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("LearnLayer", forHTTPHeaderField: "X-Title")
        var instructions = system + "\n\n" + Self.jsonOnlyRule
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
            instructions += "\n\nMatch this JSON schema:\n" + described
            body["response_format"] = ["type": "json_object"]
        } else {
            body["response_format"] = [
                "type": "json_schema",
                "json_schema": ["name": schemaName, "strict": true, "schema": schema],
            ]
        }
        body["messages"] = [
            ["role": "system", "content": instructions],
            ["role": "user", "content": userContent],
        ]
        if Self.reasoningRequired.contains(model) {
            // This model must think first: cap that, so the answer itself
            // keeps most of the token budget.
            body["reasoning"] = ["max_tokens": max(1024, min(4000, maxTokens / 4))]
        } else {
            // The answer is short and structured; thinking first only adds
            // delay and eats the token budget.
            body["reasoning"] = ["enabled": false]
        }
        if let onContent {
            body["stream"] = true
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            return try await stream(request, maxTokens: maxTokens, onContent: onContent)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw Failure.http(status: status, message: Self.errorMessage(in: data))
        }
        let usage = ReportedUsage(responseBody: data)
        #if DEBUG
        // A cut-off reply was still billed, so it counts before the throw.
        Self.record(usage, model: model)
        #endif
        if Self.finishReason(in: data) == "length" {
            throw Failure.cutOff(maxTokens)
        }
        return (try Self.content(ofResponse: data), usage.billed(for: model))
    }

    /// Reads a streamed reply (server-sent events): each `data:` line carries
    /// a piece of the content; comments (": OPENROUTER PROCESSING") keep the
    /// connection alive; the last chunk carries the usage.
    private func stream(_ request: URLRequest, maxTokens: Int, onContent: (String) -> Void) async throws -> (content: String, cost: Double?) {
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            var data = Data()
            for try await byte in bytes { data.append(byte) }
            throw Failure.http(status: status, message: Self.errorMessage(in: data))
        }
        struct Chunk: Decodable {
            struct Choice: Decodable {
                struct Delta: Decodable { let content: String? }
                let delta: Delta?
                let finish_reason: String?
            }
            struct ErrorBody: Decodable { let message: String }
            let choices: [Choice]?
            let usage: ReportedUsage?
            let error: ErrorBody?
        }
        var content = "", finish: String?, done = false
        var running = ReportedUsage()
        var toolCallSettled = false
        // A stream that breaks or is rejected was still billed. Count it on the way out.
        defer {
            #if DEBUG
            Self.record(running, model: model)
            #endif
        }
        do {
            for try await line in bytes.lines {
                guard line.hasPrefix("data:") else { continue }
                let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if payload == "[DONE]" { done = true; break }
                guard let chunk = try? JSONDecoder().decode(Chunk.self, from: Data(payload.utf8)) else { continue }
                if let error = chunk.error { throw Failure.stream("error mid-stream: \(error.message)") }
                if let reason = chunk.choices?.first?.finish_reason { finish = reason }
                if let usage = chunk.usage { running.merge(usage) }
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
            if finish == "length" { throw Failure.cutOff(maxTokens) }
            throw Failure.stream("tool-call markup instead of JSON")
        }
        if finish == "length", !toolCallSettled { throw Failure.cutOff(maxTokens) }
        guard done || finish != nil || toolCallSettled else { throw Failure.stream("ended before the reply was finished") }
        guard !content.isEmpty else { throw Failure.stream("empty") }
        return (content, running.billed(for: model))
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
        if error is CancellationError { return false }
        if let urlError = error as? URLError { return NetworkFailure.isRetryable(urlCode: urlError.code) }
        if case Failure.http(let status, _) = error { return NetworkFailure.isRetryable(status: status) }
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
            throw Failure.unreadableReply(String(content.prefix(1500)))
        }
        do {
            return try JSONDecoder().decode(T.self, from: Data(content[start...end].utf8))
        } catch {
            throw Failure.unreadableReply("\(error)\n---\n" + String(content.prefix(1500)))
        }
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
