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

    enum Failure: LocalizedError {
        case http(status: Int, message: String)
        case emptyReply(String)
        case unreadableReply(String)

        var errorDescription: String? {
            switch self {
            case .http(let status, let message):
                String(localized: "OpenRouter answered with error \(status): \(message)")
            case .emptyReply:
                String(localized: "OpenRouter sent an empty answer.")
            case .unreadableReply:
                String(localized: "The explanation came back in a form LearnLayer can’t read.")
            }
        }

        /// What came back, for the evaluation report.
        var rawReply: String {
            switch self {
            case .http(_, let message): message
            case .emptyReply(let raw), .unreadableReply(let raw): raw
            }
        }
    }

    func explanation(equation: String, context: String, history: String, language: String) async throws -> ExplanationScript {
        try await explanationWithUsage(equation: equation, context: context, history: history, language: language).script
    }

    /// The script plus what OpenRouter reports it cost, in US dollars (used by the evaluation).
    /// Models that refuse to answer without thinking first; for them the
    /// request leaves reasoning to the model's default.
    private static var reasoningRequired: Set<String> = []

    func explanationWithUsage(
        equation: String, context: String, history: String, language: String
    ) async throws -> (script: ExplanationScript, cost: Double?) {
        do {
            return try await send(equation: equation, context: context, history: history, language: language)
        } catch Failure.http(400, let message) where message.localizedCaseInsensitiveContains("reasoning is mandatory") {
            Self.reasoningRequired.insert(model)
            return try await send(equation: equation, context: context, history: history, language: language)
        }
    }

    private func send(
        equation: String, context: String, history: String, language: String
    ) async throws -> (script: ExplanationScript, cost: Double?) {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("LearnLayer", forHTTPHeaderField: "X-Title")
        var body: [String: Any] = [
            "model": model,
            "temperature": 0.3,
            "usage": ["include": true],
            // Room for the whole JSON; a cut-off reply can't be read at all.
            "max_tokens": 4000,
            "messages": [
                ["role": "system", "content": ExplanationPrompt.system(language: language)],
                ["role": "user", "content": ExplanationPrompt.user(equation: equation, context: context, history: history)],
            ],
            "response_format": [
                "type": "json_schema",
                "json_schema": ["name": "explanation", "strict": true, "schema": ExplanationPrompt.schema],
            ],
        ]
        if !Self.reasoningRequired.contains(model) {
            // The answer is short and structured; thinking first only adds
            // delay and eats the token budget.
            body["reasoning"] = ["enabled": false]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw Failure.http(status: status, message: Self.errorMessage(in: data))
        }
        return (try Self.script(fromResponse: data), Self.cost(in: data))
    }

    private static func cost(in data: Data) -> Double? {
        struct Body: Decodable {
            struct Usage: Decodable { let cost: Double? }
            let usage: Usage?
        }
        return (try? JSONDecoder().decode(Body.self, from: data))?.usage?.cost
    }

    /// Reads the script out of an OpenRouter chat completion response.
    static func script(fromResponse data: Data) throws -> ExplanationScript {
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
        return try script(fromContent: content)
    }

    /// Decodes the model's JSON, tolerating a Markdown code fence around it.
    static func script(fromContent content: String) throws -> ExplanationScript {
        guard let start = content.firstIndex(of: "{"), let end = content.lastIndex(of: "}") else {
            throw Failure.unreadableReply(String(content.prefix(1500)))
        }
        do {
            return try JSONDecoder().decode(ExplanationScript.self, from: Data(content[start...end].utf8))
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
