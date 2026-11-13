//
//  ReportedUsage.swift
//  LearnLayer
//

import Foundation

/// Token counts and, when OpenRouter sends one, the dollar cost of one reply.
/// A missing cost is not zero: `billed(for:)` prices the tokens instead.
struct ReportedUsage: Equatable {
    var cost: Double?
    var promptTokens = 0
    var completionTokens = 0
    var cachedTokens = 0
    var totalTokens = 0
    /// True when no count came back (a stream closed before its usage chunk) and the counts are the app's guess.
    var estimated = false

    var billedTokens: Int {
        totalTokens > 0 ? totalTokens : promptTokens + completionTokens
    }

    func billed(for model: String) -> Double {
        if let cost { return cost }
        return ModelPrice.estimate(
            model: model, promptTokens: promptTokens, completionTokens: completionTokens,
            cachedTokens: cachedTokens, totalTokens: billedTokens
        )
    }

    /// A stream closed before its last chunk carries no usage, though the provider still bills it. The prompt is
    /// guessed from the pictures sent (a fast-model reading of one picture is about 1 250 prompt tokens) and the
    /// reply from its length, so the call is not logged as free.
    static func estimate(requestBody: Data?, replyCharacters: Int) -> ReportedUsage {
        let body = requestBody.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let images = body.components(separatedBy: #""type":"image_url""#).count - 1
        let prompt = promptBaseTokens + max(images, 0) * tokensPerImage
        let completion = max(replyCharacters / 3, 1)
        var usage = ReportedUsage(promptTokens: prompt, completionTokens: completion, totalTokens: prompt + completion)
        usage.estimated = true
        return usage
    }

    static let promptBaseTokens = 250
    static let tokensPerImage = 1_000

    /// Later chunks fill in whatever this one carries. A cost-only chunk does not wipe the counts.
    mutating func merge(_ next: ReportedUsage) {
        if let cost = next.cost { self.cost = cost }
        if next.promptTokens > 0 { promptTokens = next.promptTokens }
        if next.completionTokens > 0 { completionTokens = next.completionTokens }
        if next.cachedTokens > 0 { cachedTokens = next.cachedTokens }
        if next.totalTokens > 0 { totalTokens = next.totalTokens }
    }

    init(cost: Double? = nil, promptTokens: Int = 0, completionTokens: Int = 0, cachedTokens: Int = 0, totalTokens: Int = 0) {
        self.cost = cost
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.cachedTokens = cachedTokens
        self.totalTokens = totalTokens
    }

    /// The top-level `model` of a chat-completion body: the model the provider says
    /// answered, which a server may have swapped for the one asked for. Nil when absent.
    static func servedModel(responseBody data: Data) -> String? {
        struct Body: Decodable { let model: String? }
        return ServedModel.cleaned((try? JSONDecoder().decode(Body.self, from: data))?.model)
    }

    /// The `usage` object of a chat-completion body, or an empty count when it isn't there.
    init(responseBody data: Data) {
        struct Body: Decodable { let usage: ReportedUsage? }
        self = (try? JSONDecoder().decode(Body.self, from: data))?.usage ?? ReportedUsage()
    }
}

extension ReportedUsage: Decodable {
    private enum CodingKeys: String, CodingKey {
        case cost, prompt_tokens, completion_tokens, total_tokens, prompt_tokens_details, cache_read_input_tokens
    }

    private enum DetailKeys: String, CodingKey { case cached_tokens }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        cost = Self.flexibleDouble(container, .cost)
        promptTokens = Self.flexibleInt(container, .prompt_tokens)
        completionTokens = Self.flexibleInt(container, .completion_tokens)
        totalTokens = Self.flexibleInt(container, .total_tokens)
        var cached = Self.flexibleInt(container, .cache_read_input_tokens)
        if let details = try? container.nestedContainer(keyedBy: DetailKeys.self, forKey: .prompt_tokens_details) {
            cached = max(cached, Self.flexibleInt(details, .cached_tokens))
        }
        cachedTokens = cached
    }

    private static func flexibleDouble<K: CodingKey>(_ container: KeyedDecodingContainer<K>, _ key: K) -> Double? {
        if let value = try? container.decodeIfPresent(Double.self, forKey: key) { return value }
        if let text = try? container.decodeIfPresent(String.self, forKey: key) { return Double(text) }
        return nil
    }

    private static func flexibleInt<K: CodingKey>(_ container: KeyedDecodingContainer<K>, _ key: K) -> Int {
        if let value = try? container.decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = try? container.decodeIfPresent(Double.self, forKey: key) { return Int(value) }
        if let text = try? container.decodeIfPresent(String.self, forKey: key), let value = Int(text) { return value }
        return 0
    }
}
