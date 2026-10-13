//
//  CostLedger.swift
//  LearnLayer
//

import Foundation

/// The lifetime cost of model calls, kept on disk across launches.
/// `-costCap` compares what this launch spent, not this total.
struct CostLedger: Codable, Equatable {
    var calls = 0
    var cost = 0.0
    var tokens = 0

    static var defaultFileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LearnLayer", isDirectory: true)
            .appendingPathComponent("cost-ledger.json")
    }

    static func load(from url: URL) -> CostLedger {
        guard let data = try? Data(contentsOf: url),
              let saved = try? JSONDecoder().decode(CostLedger.self, from: data) else { return CostLedger() }
        return saved
    }

    func save(to url: URL) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    mutating func add(cost: Double, tokens: Int) {
        calls += 1
        self.cost += cost
        self.tokens += tokens
    }
}
