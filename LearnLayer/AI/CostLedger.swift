//
//  CostLedger.swift
//  LearnLayer
//

import Foundation

/// The running cost of model calls. Kept on disk so `-costCap` still counts
/// what an earlier launch spent; delete the file to start again.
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
