//
//  APICallLog.swift
//  LearnLayer
//

import CryptoKit
import Foundation

/// Counts the paid calls (model and voice) in Debug builds, per kind and per question id, and
/// prints a line for each. A second call with the same kind, id and detail is marked "again":
/// either a retry after a failure or a duplicate that should not be there. Release builds
/// compile every call to nothing.
enum APICallLog {
    /// A short, stable id for a question: the first bytes of the hash of its text.
    nonisolated static func id(for text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined()
    }

    #if DEBUG
    private nonisolated static let lock = NSLock()
    private nonisolated(unsafe) static var counts: [String: Int] = [:]

    nonisolated static func note(_ kind: String, id: String, detail: String = "") {
        let key = [kind, id, detail].joined(separator: "|")
        let seen = lock.withLock { () -> Int in
            counts[key, default: 0] += 1
            return counts[key] ?? 1
        }
        print("[API] \(kind) q=\(id)\(detail.isEmpty ? "" : " " + detail)\(seen > 1 ? " again #\(seen)" : "")")
    }

    /// Calls of `kind` made for question `id` (any detail).
    nonisolated static func count(_ kind: String, id: String) -> Int {
        lock.withLock { counts.filter { $0.key.hasPrefix(kind + "|" + id + "|") }.values.reduce(0, +) }
    }

    /// Calls of `kind` made for any question.
    nonisolated static func count(_ kind: String) -> Int {
        lock.withLock { counts.filter { $0.key.hasPrefix(kind + "|") }.values.reduce(0, +) }
    }

    nonisolated static func reset() {
        lock.withLock { counts = [:] }
    }
    #else
    @inline(__always) nonisolated static func note(_ kind: String, id: String, detail: String = "") {}
    #endif
}
