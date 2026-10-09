//
//  ExplanationCache.swift
//  LearnLayer
//

import CryptoKit
import Foundation

/// Remembers recent explanations so clicking an equation again is instant,
/// and shares a request that is already on its way (from a hover prefetch)
/// instead of sending a second one. Kept on disk inside the app's container.
final class ExplanationCache {
    static let shared = ExplanationCache()

    private struct Entry: Codable {
        var script: ExplanationScript
        var lastUsed: Date
    }

    private let maxEntries = 200
    private var entries: [String: Entry]?
    private var inFlight: [String: Task<ExplanationScript, Error>] = [:]

    private var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LearnLayer", isDirectory: true)
            .appendingPathComponent("explanations.json")
    }

    static func key(for parts: String...) -> String {
        SHA256.hash(data: Data(parts.joined(separator: "\u{1F}").utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    func cachedScript(for key: String) -> ExplanationScript? {
        loadIfNeeded()
        guard var entry = entries?[key] else { return nil }
        entry.lastUsed = Date()
        entries?[key] = entry
        return entry.script
    }

    func script(for key: String, fetch: @escaping () async throws -> ExplanationScript) async throws -> ExplanationScript {
        if let cached = cachedScript(for: key) { return cached }
        if let request = inFlight[key] { return try await request.value }

        let request = Task { try await fetch() }
        inFlight[key] = request
        defer { inFlight[key] = nil }
        let script = try await request.value
        store(script, for: key)
        return script
    }

    private func store(_ script: ExplanationScript, for key: String) {
        loadIfNeeded()
        entries?[key] = Entry(script: script, lastUsed: Date())
        if let count = entries?.count, count > maxEntries, let sorted = entries?.sorted(by: { $0.value.lastUsed < $1.value.lastUsed }) {
            for (oldKey, _) in sorted.prefix(count - maxEntries) { entries?[oldKey] = nil }
        }
        save()
    }

    private func loadIfNeeded() {
        guard entries == nil else { return }
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode([String: Entry].self, from: data)
        else {
            entries = [:]
            return
        }
        entries = saved
    }

    /// Merges with what is on disk first, so two copies of the app running at
    /// once don't erase each other's explanations.
    private func save() {
        guard let fileURL, var entries else { return }
        if let data = try? Data(contentsOf: fileURL),
           let onDisk = try? JSONDecoder().decode([String: Entry].self, from: data) {
            entries.merge(onDisk) { mine, theirs in mine.lastUsed >= theirs.lastUsed ? mine : theirs }
            self.entries = entries
        }
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
