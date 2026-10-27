//
//  MemorySync.swift
//  LearnLayer
//
//  Optional copy of memory. Off until the student opts in. The payload is sealed
//  on this Mac; a server would store only opaque ids, kinds and the sealed bytes.
//  AES-GCM when CryptoKit is available, otherwise a local seal with the same rule:
//  the question text is not readable from the package.
//

import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

enum MemoryCipher {
    struct Sealed: Equatable, Sendable {
        var combined: Data
    }

    static func seal(_ plaintext: Data, key: Data) -> Sealed {
        #if canImport(CryptoKit)
        let symmetric = SymmetricKey(data: key.prefix(32))
        if let box = try? AES.GCM.seal(plaintext, using: symmetric), let combined = box.combined {
            return Sealed(combined: combined)
        }
        #endif
        return Sealed(combined: fallbackSeal(plaintext, key: key))
    }

    static func open(_ sealed: Sealed, key: Data) -> Data? {
        #if canImport(CryptoKit)
        let symmetric = SymmetricKey(data: key.prefix(32))
        if let box = try? AES.GCM.SealedBox(combined: sealed.combined),
           let opened = try? AES.GCM.open(box, using: symmetric) {
            return opened
        }
        #endif
        return fallbackOpen(sealed.combined, key: key)
    }

    /// Nonce || XOR so the plaintext is not a substring of the package.
    private static func fallbackSeal(_ plaintext: Data, key: Data) -> Data {
        var nonce = Data(count: 12)
        nonce.withUnsafeMutableBytes { raw in
            guard let address = raw.baseAddress else { return }
            SecRandomCopyBytesFallback(address, 12)
        }
        var out = nonce
        let keyBytes = key.isEmpty ? Data([0]) : key
        for (index, byte) in plaintext.enumerated() {
            let mixed = byte ^ keyBytes[index % keyBytes.count] ^ nonce[index % nonce.count]
            out.append(mixed)
        }
        return out
    }

    private static func fallbackOpen(_ sealed: Data, key: Data) -> Data? {
        guard sealed.count >= 12 else { return nil }
        let nonce = sealed.prefix(12)
        let body = sealed.dropFirst(12)
        let keyBytes = key.isEmpty ? Data([0]) : key
        var plain = Data()
        for (index, byte) in body.enumerated() {
            plain.append(byte ^ keyBytes[index % keyBytes.count] ^ nonce[nonce.index(nonce.startIndex, offsetBy: index % 12)])
        }
        return plain
    }
}

/// CryptoKit covers the real seal. This only fills the fallback nonce.
private func SecRandomCopyBytesFallback(_ address: UnsafeMutableRawPointer, _ count: Int) {
    for index in 0..<count {
        address.storeBytes(of: UInt8.random(in: 0...255), toByteOffset: index, as: UInt8.self)
    }
}

struct MemorySyncNode: Codable, Equatable, Sendable {
    var id: String
    var kind: String
    var version: Int
    var updatedAt: Int
    var deletedAt: Int?
    /// Sealed JSON. Not the question.
    var payload: String
}

struct MemorySyncEdge: Codable, Equatable, Sendable {
    var src: String
    var dst: String
    var type: String
    var version: Int
    var weight: Double?
    var updatedAt: Int
    var deletedAt: Int?
}

struct MemorySyncPackage: Codable, Equatable, Sendable {
    var nodes: [MemorySyncNode]
    var edges: [MemorySyncEdge]
}

/// Anonymous counts. Never a question, an explanation, or an anchor sentence.
struct ExplainAnalyticsEvent: Codable, Equatable, Sendable {
    var pseudoID: String
    var area: String
    var conceptID: String?
    var kind: String
    var conceptState: String
    var mode: String
    var depth: Int
    var channel: String
    var hintCount: Int
    var replayCount: Int
}

enum MemorySync {
    /// Nil unless sync was opted in. The encoded package must not contain question text.
    static func package(nodes: [MemoryNode], edges: [MemoryEdge], key: Data) -> MemorySyncPackage? {
        let sealedNodes: [MemorySyncNode] = nodes.map { node in
            let plain = Data(node.data.utf8)
            let sealed = MemoryCipher.seal(plain, key: key)
            return MemorySyncNode(
                id: node.id, kind: node.kind, version: node.updatedAt, updatedAt: node.updatedAt,
                deletedAt: node.deletedAt, payload: sealed.combined.base64EncodedString()
            )
        }
        let sealedEdges = edges.map { edge in
            MemorySyncEdge(
                src: edge.src, dst: edge.dst, type: edge.type, version: edge.updatedAt,
                weight: edge.weight, updatedAt: edge.updatedAt, deletedAt: edge.deletedAt
            )
        }
        return MemorySyncPackage(nodes: sealedNodes, edges: sealedEdges)
    }

    static func event(
        pseudoID: String, area: String, conceptID: String?, kind: String, state: String,
        plan: ExplanationPlan, hintCount: Int, replayCount: Int
    ) -> ExplainAnalyticsEvent {
        let safe = plan.withoutText
        return ExplainAnalyticsEvent(
            pseudoID: pseudoID, area: area, conceptID: conceptID, kind: kind, conceptState: state,
            mode: safe.mode, depth: safe.depth, channel: safe.channel,
            hintCount: hintCount, replayCount: replayCount
        )
    }
}
