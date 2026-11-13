//
//  ModelPrice.swift
//  LearnLayer
//

import Foundation

/// OpenRouter list prices, in US dollars per million tokens (October 2026).
/// A reply with no reported cost is priced from these, so `-costCap` still
/// counts it. Unknown models use Sonnet 5.5, the app's strong model, rather
/// than zero. `:batch` variants are half the list price.
enum ModelPrice {
    struct Rate {
        var inputPerMillion: Double
        var outputPerMillion: Double
        var cacheReadPerMillion: Double
    }

    static func estimate(
        model: String, promptTokens: Int, completionTokens: Int, cachedTokens: Int, totalTokens: Int
    ) -> Double {
        let rate = rate(for: model)
        let prompt = max(promptTokens, 0)
        var completion = max(completionTokens, 0)
        let total = max(totalTokens, 0)
        // Tokens the split doesn't name (reasoning, or a total with no split)
        // are priced as output, so they cannot slip under the cap.
        if total > prompt + completion {
            completion += total - prompt - completion
        }
        let cached = min(max(cachedTokens, 0), prompt)
        let fresh = prompt - cached
        return (Double(fresh) * rate.inputPerMillion
            + Double(cached) * rate.cacheReadPerMillion
            + Double(completion) * rate.outputPerMillion) / 1_000_000
    }

    static func rate(for model: String) -> Rate {
        let id = model.lowercased()
        let match = rates.first { id.contains($0.key) }?.rate ?? sonnet55
        guard id.contains(":batch") else { return match }
        return Rate(
            inputPerMillion: match.inputPerMillion / 2,
            outputPerMillion: match.outputPerMillion / 2,
            cacheReadPerMillion: match.cacheReadPerMillion / 2
        )
    }

    /// True when the table has a rate for this id, rather than the Sonnet fallback.
    static func knows(_ model: String) -> Bool {
        let id = model.lowercased()
        return rates.contains { id.contains($0.key) }
    }

    private static let sonnet55 = Rate(inputPerMillion: 2, outputPerMillion: 10, cacheReadPerMillion: 0.10)

    /// Longest key first, so `claude-sonnet-5` does not win over `claude-sonnet-5.5`.
    private static let rates: [(key: String, rate: Rate)] = [
        ("claude-opus-4.1", Rate(inputPerMillion: 15, outputPerMillion: 75, cacheReadPerMillion: 1.5)),
        ("claude-opus-4.8", Rate(inputPerMillion: 5, outputPerMillion: 25, cacheReadPerMillion: 0.5)),
        ("claude-opus-4.7", Rate(inputPerMillion: 5, outputPerMillion: 25, cacheReadPerMillion: 0.5)),
        ("claude-opus-4.6", Rate(inputPerMillion: 5, outputPerMillion: 25, cacheReadPerMillion: 0.5)),
        ("claude-opus-4.5", Rate(inputPerMillion: 5, outputPerMillion: 25, cacheReadPerMillion: 0.5)),
        ("claude-opus-5.5", Rate(inputPerMillion: 4, outputPerMillion: 20, cacheReadPerMillion: 0.2)),
        ("claude-opus-5", Rate(inputPerMillion: 5, outputPerMillion: 25, cacheReadPerMillion: 0.5)),
        ("claude-sonnet-4.5", Rate(inputPerMillion: 3, outputPerMillion: 15, cacheReadPerMillion: 0.3)),
        ("claude-sonnet-5.5", sonnet55),
        ("claude-sonnet-5", Rate(inputPerMillion: 2, outputPerMillion: 10, cacheReadPerMillion: 0.2)),
        ("glm-5.3-flashx", Rate(inputPerMillion: 0.37, outputPerMillion: 1.25, cacheReadPerMillion: 0.37)),
        ("glm-5.3-prime", Rate(inputPerMillion: 2.8, outputPerMillion: 8.8, cacheReadPerMillion: 2.8)),
        ("glm-5.3-flash", Rate(inputPerMillion: 0.0052, outputPerMillion: 0.1985, cacheReadPerMillion: 0.0052)),
        ("glm-5.3", Rate(inputPerMillion: 0.7, outputPerMillion: 2.2, cacheReadPerMillion: 0.7)),
        ("deepseek-v4.1-flash", Rate(inputPerMillion: 0.045, outputPerMillion: 0.50, cacheReadPerMillion: 0.045)),
        ("qwen3.8-flash", Rate(inputPerMillion: 0.15, outputPerMillion: 0.47, cacheReadPerMillion: 0.15)),
        ("qwen3.7-flash", Rate(inputPerMillion: 0.03, outputPerMillion: 0.13, cacheReadPerMillion: 0.03)),
        ("qwen3.7-plus", Rate(inputPerMillion: 0.32, outputPerMillion: 1.28, cacheReadPerMillion: 0.32)),
        ("gemini-3.8-flash", Rate(inputPerMillion: 0.825, outputPerMillion: 4.125, cacheReadPerMillion: 0.2)),
        ("gemini-3.5-flash-lite", Rate(inputPerMillion: 0.3, outputPerMillion: 2.5, cacheReadPerMillion: 0.1)),
        ("gpt-6-luna", Rate(inputPerMillion: 0.1, outputPerMillion: 0.5, cacheReadPerMillion: 0.05)),
        ("minimax-m3.1-flash", Rate(inputPerMillion: 0.15, outputPerMillion: 0.6, cacheReadPerMillion: 0.15)),
        ("claude-haiku-4.5", Rate(inputPerMillion: 1, outputPerMillion: 5, cacheReadPerMillion: 0.1)),
        ("claude-haiku-5.5", Rate(inputPerMillion: 0.10, outputPerMillion: 0.50, cacheReadPerMillion: 0.01)),
    ].sorted { $0.key.count > $1.key.count }
}
