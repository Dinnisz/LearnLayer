//
//  SharedAnswerCache.swift
//  LearnLayer
//

import CryptoKit
import Foundation

/// A shared answer and audio cache. Public exam questions repeat across students, so an
/// answer one student paid for can serve the next at no model cost. The client asks the
/// store before a model and offers what a model answered once the app has confirmed it.
/// The server is described in docs/shared-answer-cache.md. Off by default
/// (`CostFlags.sharedAnswerCache`); with no store URL nothing leaves the Mac.
enum SharedAnswerCache {
    /// What a key names. A solution and an explanation of the same text are different answers.
    enum Kind: String, Codable {
        case solution, explanation, audio
    }

    /// Bumped when the normalisation or the key layout changes, which makes every old key miss.
    static let keyVersion = "1"

    /// `question` after the changes that are not a different question: Unicode compatibility
    /// forms (ligatures, full-width digits), case, and runs of whitespace. Digits, signs and
    /// symbols stay exactly as written: 2x and x2 are different questions.
    static func normalize(_ question: String) -> String {
        question.precomposedStringWithCompatibilityMapping
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// A solution is cut back to the parts asked for, so the parts are part of the question:
    /// an answer to 4.2 alone must not stand in for 4.1.
    static func scoped(_ question: String, labels: [String]) -> String {
        labels.isEmpty ? question : question + "\n[parts: " + labels.joined(separator: ",") + "]"
    }

    /// "Portuguese (Portugal)", "pt-PT" and "pt" are one language; the answer language is part of the key.
    static func languageCode(_ language: String) -> String {
        let name = language.lowercased()
        if name.contains("portug") || name.hasPrefix("pt") { return "pt" }
        if name.contains("english") || name.hasPrefix("en") { return "en" }
        let letters = name.prefix { $0.isLetter }
        return String(letters.prefix(12))
    }

    /// SHA-256 of kind, key version, language and the normalised question.
    static func key(kind: Kind, question: String, language: String) -> String {
        let material = [kind.rawValue, keyVersion, languageCode(language), normalize(question)].joined(separator: "\u{1F}")
        return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The audio of a text in one voice. The text is the spoken text exactly (it is what was
    /// paid for), so it is hashed as written, not normalised.
    static func audioKey(spoken: String, voice: String, language: String) -> String {
        let material = [Kind.audio.rawValue, keyVersion, languageCode(language), voice, spoken].joined(separator: "\u{1F}")
        return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Only a question whose text is the whole question. One that points at a figure, graph,
    /// table or diagram depends on an image the key does not cover, and a very short text is
    /// too ambiguous: both stay private.
    static func isShareable(question: String) -> Bool {
        let folded = question.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        guard folded.filter(\.isLetter).count >= 40 else { return false }
        let pointers = #"\b(?:figur\w*|figure\w*|grafic\w*|graph\w*|tabel\w*|table\w*|diagram\w*|esquema\w*|imagem|image|circuito\w*|circuit\w*|mapa|map)\b"#
        return folded.range(of: pointers, options: .regularExpression) == nil
    }

    // MARK: Store

    /// The server side, so tests and the Worker client share one shape.
    protocol Store: Sendable {
        func answer(forKey key: String) async -> Data?
        func putAnswer(_ data: Data, forKey key: String, kind: Kind, promptVersion: String) async
        func audio(forKey key: String) async -> Data?
        func putAudio(_ data: Data, forKey key: String) async
    }

    /// Tests set this. In the app the store comes from `configuredStore`.
    nonisolated(unsafe) static var storeOverride: Store?

    /// The Worker at `learnLayerSharedCacheURL` (an https URL, set by the developer); nil without one.
    static var configuredStore: Store? {
        if let storeOverride { return storeOverride }
        guard let text = UserDefaults.standard.string(forKey: urlKey), let url = URL(string: text), url.scheme == "https" else {
            return nil
        }
        return WorkerStore(base: url)
    }

    static let urlKey = "learnLayerSharedCacheURL"

    /// The store to use right now: nil when the flag is off or no store is set.
    static func activeStore(flags: CostFlags = .standard) -> Store? {
        guard flags.sharedAnswerCache else { return nil }
        return configuredStore
    }

    // MARK: Hooks

    /// A saved answer for this question, or nil. Never throws: a miss and a network error look the same.
    static func lookup<T: Decodable>(
        _ type: T.Type, kind: Kind, question: String, language: String, flags: CostFlags = .standard
    ) async -> T? {
        guard isShareable(question: question), let store = activeStore(flags: flags) else { return nil }
        guard let data = await store.answer(forKey: key(kind: kind, question: question, language: language)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// Offers a confirmed answer. The caller only calls this once the app's own checks passed.
    static func publish<T: Encodable>(
        _ answer: T, kind: Kind, question: String, language: String, promptVersion: String, flags: CostFlags = .standard
    ) async {
        guard isShareable(question: question), let store = activeStore(flags: flags), let data = try? JSONEncoder().encode(answer) else { return }
        await store.putAnswer(data, forKey: key(kind: kind, question: question, language: language), kind: kind, promptVersion: promptVersion)
    }

    static func lookupAudio(spoken: String, voice: String, language: String, flags: CostFlags = .standard) async -> Data? {
        guard let store = activeStore(flags: flags) else { return nil }
        return await store.audio(forKey: audioKey(spoken: spoken, voice: voice, language: language))
    }

    static func publishAudio(_ audio: Data, spoken: String, voice: String, language: String, flags: CostFlags = .standard) async {
        guard let store = activeStore(flags: flags) else { return }
        await store.putAudio(audio, forKey: audioKey(spoken: spoken, voice: voice, language: language))
    }
}

/// `GET {base}/v1/answers/{key}` and `PUT` the same path; `/v1/audio/{key}` for clips. A short
/// timeout: a slow cache is worse than a miss.
struct WorkerStore: SharedAnswerCache.Store {
    let base: URL
    var timeout: TimeInterval = 4

    func answer(forKey key: String) async -> Data? { await get("v1/answers/" + key) }
    func audio(forKey key: String) async -> Data? { await get("v1/audio/" + key) }

    func putAnswer(_ data: Data, forKey key: String, kind: SharedAnswerCache.Kind, promptVersion: String) async {
        await put("v1/answers/" + key, data, type: "application/json", headers: ["X-LL-Kind": kind.rawValue, "X-LL-Prompt": promptVersion])
    }

    func putAudio(_ data: Data, forKey key: String) async {
        await put("v1/audio/" + key, data, type: "audio/mpeg", headers: [:])
    }

    private func get(_ path: String) async -> Data? {
        var request = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: timeout)
        request.httpMethod = "GET"
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return nil }
        return data
    }

    private func put(_ path: String, _ body: Data, type: String, headers: [String: String]) async {
        var request = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: timeout)
        request.httpMethod = "PUT"
        request.setValue(type, forHTTPHeaderField: "Content-Type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = body
        _ = try? await URLSession.shared.data(for: request)
    }
}
