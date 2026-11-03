//
//  EquationMorphCoverageTests.swift
//  LearnLayerTests
//

import Foundation
import Testing
@testable import LearnLayer

/// How many of the promo fixtures' line-to-line transitions morph rather than crossfade. A measure,
/// not a gate: it prints one line per fixture and a total, and skips when the fixtures are absent.
@Suite(.serialized) @MainActor
struct EquationMorphCoverageTests {
    private static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("llshots/promo-nov2/fixtures")

    /// Each part's formulas in order, the empty ones left out (a step with no formula does not morph).
    private func lines(_ url: URL) -> [[String]] {
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let parts = root["parts"] as? [[String: Any]] else { return [] }
        return parts.map { part in
            ((part["cards"] as? [[String: Any]]) ?? []).compactMap { $0["latex"] as? String }
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
    }

    /// "keep=5 rowIn=2 substitute=2": what a morph does, to find the beats that show each kind.
    private static func kinds(_ rows: [EquationMorph.RowMorph]) -> String {
        var counts: [String: Int] = [:]
        for row in rows {
            if row.from == nil { counts["rowIn", default: 0] += 1; continue }
            if row.to == nil { counts["rowOut", default: 0] += 1; continue }
            for change in row.changes {
                let name = "\(change)".prefix { $0 != "(" }
                counts[String(name), default: 0] += 1
            }
        }
        return counts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
    }

    @Test func morphCoverageOverTheFixtures() throws {
        let files = ((try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !files.isEmpty else { print("MORPH_COVERAGE skipped: no fixtures at \(Self.folder.path)"); return }
        var morphs = 0, total = 0
        for file in files {
            var morph = 0, crossfade = 0
            var reasons: [String] = [], details: [String] = []
            for part in lines(file) where part.count > 1 {
                for index in 1..<part.count {
                    let from = part[index - 1], to = part[index]
                    // What the view does: the plan, and whether its pieces lay out like the typeset lines.
                    if let prepared = EquationMorphView.prepared(from: from, to: to, fontSize: 19) {
                        morph += 1
                        details.append("\(index)->\(index + 1) " + Self.kinds(prepared.rows))
                    } else {
                        crossfade += 1
                        if case .crossfade(let why) = EquationMorph.plan(from: from, to: to) { reasons.append("\(why)") } else { reasons.append("layout") }
                    }
                }
            }
            let name = file.deletingPathExtension().lastPathComponent
            print("MORPH_COVERAGE \(name) morph=\(morph) crossfade=\(crossfade)\(reasons.isEmpty ? "" : " reasons=" + reasons.joined(separator: ","))")
            for detail in details { print("MORPH_DETAIL \(name) \(detail)") }
            morphs += morph
            total += morph + crossfade
        }
        let share = total > 0 ? Double(morphs) / Double(total) * 100 : 0
        print("MORPH_COVERAGE total morph=\(morphs) of \(total) = \(String(format: "%.0f", share))%")
    }
}
