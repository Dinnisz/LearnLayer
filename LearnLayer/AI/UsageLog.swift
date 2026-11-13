//
//  UsageLog.swift
//  LearnLayer
//

import Foundation

/// One billed model call, as a line of `usage.jsonl`.
struct UsageEntry: Codable, Equatable {
    /// `kind` of a speech call. Text calls leave it nil, as every line written before it existed does.
    static let voiceKind = "voice"

    var date: Date
    /// The model that was billed: the one the provider says answered when it named
    /// a different one, else the one asked for. Lines written before 13 Nov 2026
    /// hold the requested model here.
    var model: String
    var cost: Double
    var tokens: Int
    var kind: String? = nil
    /// The model the app asked for.
    var requested: String? = nil
    /// The model the provider's reply named, as it wrote it. Nil when the reply named none.
    var served: String? = nil
    var inputTokens: Int? = nil
    var outputTokens: Int? = nil
    /// True when the reply came from another model than the one asked for.
    var mismatch: Bool? = nil
    /// True when the provider sent no usage and the tokens and cost are the app's estimate.
    var estimated: Bool? = nil

    var isVoice: Bool { kind == Self.voiceKind }
}

/// Compares the model the app asked for with the one the provider says answered.
/// OpenRouter may write a dated or variant id for the same model
/// (`…-20261001`, `…:batch`); only a different model counts as a swap.
enum ServedModel {
    static func cleaned(_ id: String?) -> String? {
        guard let id = id?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty else { return nil }
        return id
    }

    static func normalized(_ id: String) -> String {
        var value = id.lowercased()
        if let colon = value.firstIndex(of: ":") { value = String(value[..<colon]) }
        if let range = value.range(of: #"-(\d{8}|\d{4}-\d{2}-\d{2})$"#, options: .regularExpression) {
            value.removeSubrange(range)
        }
        return value
    }

    static func differs(requested: String, served: String?) -> Bool {
        guard let served = cleaned(served) else { return false }
        return normalized(requested) != normalized(served)
    }

    /// The id to price a reply with no reported cost: the served model when it is
    /// another one and the price table knows it, else the requested one.
    static func pricing(requested: String, served: String?) -> String {
        guard differs(requested: requested, served: served), let served = cleaned(served), ModelPrice.knows(served) else {
            return requested
        }
        return served
    }

    static func warning(requested: String, served: String, cost: Double) -> String {
        "[Usage] WARNING served model differs: asked for \(requested), the reply came from \(served); "
            + String(format: "cost $%.6f is billed to %@", cost, served)
    }
}

/// Where the spend figures come from, so Settings can be tested with a fake.
protocol UsageSource {
    func entries() -> [UsageEntry]
}

extension UsageSource {
    /// Dollars the paid voice cost in the month that contains `reference`.
    func monthlyVoiceTotal(containing reference: Date = Date(), calendar: Calendar = .current) -> Double {
        entries()
            .filter { $0.isVoice && calendar.isDate($0.date, equalTo: reference, toGranularity: .month) }
            .reduce(0) { $0 + $1.cost }
    }

    /// Dollars spent on text in the same month: the total without the voice.
    func monthlyTextTotal(containing reference: Date = Date(), calendar: Calendar = .current) -> Double {
        entries()
            .filter { !$0.isVoice && calendar.isDate($0.date, equalTo: reference, toGranularity: .month) }
            .reduce(0) { $0 + $1.cost }
    }

    /// Dollars spent in the calendar month that contains `reference`.
    func monthlyTotal(containing reference: Date = Date(), calendar: Calendar = .current) -> Double {
        entries()
            .filter { calendar.isDate($0.date, equalTo: reference, toGranularity: .month) }
            .reduce(0) { $0 + $1.cost }
    }
}

/// Every billed call, appended to `usage.jsonl` next to the cost ledger.
/// Only the model, the cost and the token count: never the prompt or the reply.
struct UsageLog: UsageSource {
    let url: URL

    static func fileURL(besideLedger ledger: URL) -> URL {
        ledger.deletingLastPathComponent().appendingPathComponent("usage.jsonl")
    }

    static var defaultFileURL: URL? {
        CostLedger.defaultFileURL.map(fileURL(besideLedger:))
    }

    static func append(_ entry: UsageEntry, to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(entry) else { return }
        var line = data
        line.append(0x0A)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url, options: .atomic)
        }
    }

    func entries() -> [UsageEntry] {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return text.split(whereSeparator: \.isNewline).compactMap {
            try? decoder.decode(UsageEntry.self, from: Data($0.utf8))
        }
    }
}
