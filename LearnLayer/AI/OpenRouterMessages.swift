//
//  OpenRouterMessages.swift
//  LearnLayer
//

import Foundation

/// How OpenRouter chat bodies are built (prompt caching, images, JSON rule).
enum OpenRouterMessages {
    /// Anthropic models on OpenRouter: cache the long static system prompt.
    static func cachesSystemPrompt(model: String) -> Bool {
        let name = model.lowercased()
        return name.contains("anthropic/") || name.contains("claude")
    }

    static func systemContent(system: String, model: String, jsonOnlyRule: String) -> Any {
        guard cachesSystemPrompt(model: model) else {
            return system + "\n\n" + jsonOnlyRule
        }
        return [
            ["type": "text", "text": system, "cache_control": ["type": "ephemeral"]],
            ["type": "text", "text": "\n\n" + jsonOnlyRule],
        ] as [[String: Any]]
    }

    static func userContent(text: String, images: [Data]) -> Any {
        guard !images.isEmpty else { return text }
        return ([["type": "text", "text": text]] as [[String: Any]])
            + images.map { ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + $0.base64EncodedString()]] }
    }
}
