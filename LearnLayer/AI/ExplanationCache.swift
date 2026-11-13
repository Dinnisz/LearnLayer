//
//  ExplanationCache.swift
//  LearnLayer
//

import CryptoKit
import Foundation

/// The saved explanations of equations.
typealias ExplanationCache = DiskCache<ExplanationScript>

extension DiskCache where Value == ExplanationScript {
    static let shared = DiskCache(fileName: "explanations.json", maxEntries: 200)
}

/// Remembers recent answers so asking again is instant, and shares a request
/// that is already on its way (a second click, a reopened panel) instead of sending a
/// second one. Kept on disk inside the app's container.
final class DiskCache<Value: Codable> {
    private struct Entry: Codable {
        var script: Value
        var lastUsed: Date
    }

    private let fileName: String
    private let maxEntries: Int
    private var entries: [String: Entry]?
    private var inFlight: [String: Task<Value, Error>] = [:]

    init(fileName: String, maxEntries: Int) {
        // The self-test keeps its own files, so it never mixes with the student's answers.
        self.fileName = ProcessInfo.processInfo.arguments.contains("-selfTest") ? "SelfTest-" + fileName : fileName
        self.maxEntries = maxEntries
    }

    private var fileURL: URL? {
        #if DEBUG
        if let directory = DiskCacheLocation.override ?? DiskCacheLocation.unitTestFallback {
            return directory.appendingPathComponent(fileName)
        }
        #endif
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LearnLayer", isDirectory: true)
            .appendingPathComponent(fileName)
    }

    #if DEBUG
    /// Tests: forget what is in memory so the next read comes from `DiskCacheLocation.override`.
    func resetForTesting() {
        entries = nil
        inFlight = [:]
    }
    #endif

    static func key(for parts: String...) -> String {
        SHA256.hash(data: Data(parts.joined(separator: "\u{1F}").utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    func cachedScript(for key: String) -> Value? {
        loadIfNeeded()
        guard var entry = entries?[key] else { return nil }
        entry.lastUsed = Date()
        entries?[key] = entry
        return entry.script
    }

    func script(for key: String, fetch: @escaping () async throws -> Value) async throws -> Value {
        if let cached = cachedScript(for: key) { return cached }
        if let request = inFlight[key] { return try await request.value }

        let request = Task { try await fetch() }
        inFlight[key] = request
        defer { inFlight[key] = nil }
        let script = try await request.value
        store(script, for: key)
        return script
    }

    /// Saves (or replaces) an answer, e.g. once a stronger model has confirmed it.
    func store(_ script: Value, for key: String) {
        loadIfNeeded()
        entries?[key] = Entry(script: script, lastUsed: Date())
        if let count = entries?.count, count > maxEntries, let sorted = entries?.sorted(by: { $0.value.lastUsed < $1.value.lastUsed }) {
            for (oldKey, _) in sorted.prefix(count - maxEntries) { entries?[oldKey] = nil }
        }
        save()
    }

    /// Forgets an answer that turned out not to be one to keep.
    func remove(_ key: String) {
        loadIfNeeded()
        guard entries?.removeValue(forKey: key) != nil, let fileURL else { return }
        // Not `save()`: its merge would bring the entry back from the file.
        if let data = try? Data(contentsOf: fileURL), var onDisk = try? JSONDecoder().decode([String: Entry].self, from: data),
           onDisk.removeValue(forKey: key) != nil, let encoded = try? JSONEncoder().encode(onDisk) {
            try? encoded.write(to: fileURL, options: .atomic)
        }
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
    nonisolated deinit {}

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

#if DEBUG
enum DiskCacheLocation {
    /// Tests point the caches at a temporary folder, so they never touch the student's saved answers.
    nonisolated(unsafe) static var override: URL?

    /// Under unit tests with no override, a folder of this test run's own. A test that
    /// forgot the override, or a solve that finished after its test cleared it, used to
    /// write fixtures ("Calcula.", "42") into the student's solutions.json.
    static let unitTestFallback: URL? = {
        let environment = ProcessInfo.processInfo.environment
        let testing = environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil
            || ProcessInfo.processInfo.arguments.contains { $0.contains(".xctest") }
        guard testing else { return nil }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("learnlayer-test-caches-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
    }()
}
#endif
