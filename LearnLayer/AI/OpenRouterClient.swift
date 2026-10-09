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
        case emptyReply
        case unreadableReply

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
    }

    func explanation(equation: String, context: String, history: String, language: String) async throws -> ExplanationScript {
        try await explanationWithUsage(equation: equation, context: context, history: history, language: language).script
    }

    /// The script plus what OpenRouter reports it cost, in US dollars (used by the evaluation).
    func explanationWithUsage(
        equation: String, context: String, history: String, language: String
    ) async throws -> (script: ExplanationScript, cost: Double?) {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("LearnLayer", forHTTPHeaderField: "X-Title")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model,
            "temperature": 0.3,
            "usage": ["include": true],
            "max_tokens": 1000,
            "messages": [
                ["role": "system", "content": ExplanationPrompt.system(language: language)],
                ["role": "user", "content": ExplanationPrompt.user(equation: equation, context: context, history: history)],
            ],
            "response_format": [
                "type": "json_schema",
                "json_schema": ["name": "explanation", "strict": true, "schema": ExplanationPrompt.schema],
            ],
        ])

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
        guard let content = completion.choices.first?.message.content, !content.isEmpty else { throw Failure.emptyReply }
        return try script(fromContent: content)
    }

    /// Decodes the model's JSON, tolerating a Markdown code fence around it.
    static func script(fromContent content: String) throws -> ExplanationScript {
        guard let start = content.firstIndex(of: "{"), let end = content.lastIndex(of: "}") else {
            throw Failure.unreadableReply
        }
        do {
            return try JSONDecoder().decode(ExplanationScript.self, from: Data(content[start...end].utf8))
        } catch {
            throw Failure.unreadableReply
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
