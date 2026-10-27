//
//  BrainSync.swift
//  LearnLayer
//
//  Optional copy of Memória across the student's Macs. Local first: the file on this
//  Mac is the truth, and a sync run only merges. The graph is split into 16 sealed
//  shards so one blob stays small and two Macs rarely touch the same one.
//

import CryptoKit
import Foundation

struct BrainGraph: Codable, Equatable, Sendable {
    var nodes: [MemoryNode]
    var edges: [MemoryEdge]
    static let empty = BrainGraph(nodes: [], edges: [])
}

enum BrainMerge {
    static func edgeKey(_ edge: MemoryEdge) -> String { edge.src + "\u{1F}" + edge.dst + "\u{1F}" + edge.type }

    private static func stamp(_ node: MemoryNode) -> Int { max(node.updatedAt, node.deletedAt ?? 0) }
    private static func stamp(_ edge: MemoryEdge) -> Int { max(edge.updatedAt, edge.deletedAt ?? 0) }

    /// The newer change wins; a tie keeps what is here. Tombstones are records too, so
    /// a deletion beats an older edit and an edit after a deletion brings the record back.
    static func merge(local: BrainGraph, remote: BrainGraph) -> (graph: BrainGraph, changed: Int) {
        var changed = 0
        var nodes = local.nodes
        var nodeIndex = Dictionary(nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        for node in remote.nodes {
            if let index = nodeIndex[node.id] {
                if stamp(node) > stamp(nodes[index]) { nodes[index] = node; changed += 1 }
            } else {
                nodeIndex[node.id] = nodes.count
                nodes.append(node)
                changed += 1
            }
        }
        var edges = local.edges
        var edgeIndex = Dictionary(edges.enumerated().map { (edgeKey($1), $0) }, uniquingKeysWith: { first, _ in first })
        for edge in remote.edges {
            let key = edgeKey(edge)
            if let index = edgeIndex[key] {
                if stamp(edge) > stamp(edges[index]) { edges[index] = edge; changed += 1 }
            } else {
                edgeIndex[key] = edges.count
                edges.append(edge)
                changed += 1
            }
        }
        return (BrainGraph(nodes: nodes, edges: edges), changed)
    }
}

enum BrainShards {
    static let count = 16
    static let prefix = "memoria-"

    static func id(_ index: Int) -> String { prefix + String(format: "%02x", index) }

    /// FNV-1a, so every Mac puts a node in the same shard.
    static func index(of key: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in key.utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        return Int(hash % UInt32(count))
    }

    /// An edge rides with its source node.
    static func split(_ graph: BrainGraph) -> [String: BrainGraph] {
        var out: [String: BrainGraph] = [:]
        for node in graph.nodes { out[id(index(of: node.id)), default: .empty].nodes.append(node) }
        for edge in graph.edges { out[id(index(of: edge.src)), default: .empty].edges.append(edge) }
        return out
    }

    /// Sorted keys and sorted records, so the same content always gives the same bytes.
    static func encode(_ graph: BrainGraph) throws -> Data {
        let sorted = BrainGraph(nodes: graph.nodes.sorted { $0.id < $1.id },
                                edges: graph.edges.sorted { BrainMerge.edgeKey($0) < BrainMerge.edgeKey($1) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(sorted)
    }

    static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
}

/// What this Mac last agreed with the server, per shard.
struct BrainSyncState: Codable, Equatable {
    var userID: String = ""
    var versions: [String: Int] = [:]
    var digests: [String: String] = [:]
    var lastSync: Date?
}

protocol BrainSyncStateStore: AnyObject {
    func load() -> BrainSyncState
    func save(_ state: BrainSyncState)
}

final class DefaultsBrainSyncState: BrainSyncStateStore {
    static let key = "learnLayerBrainSyncState"
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    func load() -> BrainSyncState {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(BrainSyncState.self, from: $0) } ?? BrainSyncState()
    }
    func save(_ state: BrainSyncState) { defaults.set(try? JSONEncoder().encode(state), forKey: Self.key) }
}

final class InMemoryBrainSyncState: BrainSyncStateStore {
    var state = BrainSyncState()
    func load() -> BrainSyncState { state }
    func save(_ state: BrainSyncState) { self.state = state }
}

/// The server side of a sync run. `LiveBrainSyncBackend` in the app, a fake in tests.
protocol BrainSyncBackend: AnyObject {
    func devices() async throws -> [RemoteDevice]
    func memoryKeys() async throws -> [RemoteDeviceKey]
    func putMemoryKey(_ key: RemoteDeviceKey) async throws
    func memoryBlobs() async throws -> [RemoteBlob]
    func putMemoryBlob(id: String, expectedVersion: Int, keyVersion: Int, nonce: String, ciphertext: String) async throws -> BlobPutResult
}

protocol BrainGraphStore: AnyObject {
    func syncGraph() -> BrainGraph
    @discardableResult func mergeSynced(_ remote: BrainGraph) -> Int
}

extension MemoryStore: BrainGraphStore {}

enum BrainSyncOutcome: Equatable {
    case synced(pulled: Int, pushed: Int)
    /// This Mac is registered but no other Mac has shared the key yet.
    case waitingForKey
    case offline
    case signedOut
    case failed
}

final class BrainSyncEngine {
    static let keyVersion = 1
    static let maxShardBytes = 900_000
    let backend: BrainSyncBackend
    let graph: BrainGraphStore
    let keyring: BrainKeyring
    let state: BrainSyncStateStore
    let maxAttempts = 3

    init(backend: BrainSyncBackend, graph: BrainGraphStore, keyring: BrainKeyring, state: BrainSyncStateStore) {
        self.backend = backend
        self.graph = graph
        self.keyring = keyring
        self.state = state
    }

    func run(now: Date = Date()) async -> BrainSyncOutcome {
        do {
            guard let key = try await ensureKey() else { return .waitingForKey }
            return try await syncShards(key: key, now: now)
        } catch let error as URLError where error.code != .cancelled {
            return .offline
        } catch let failure as BackendFailure where failure.status == 401 {
            return .signedOut
        } catch {
            return .failed
        }
    }

    // MARK: Keys

    /// Returns the memory key, or nil while this Mac waits for another one to share it.
    func ensureKey() async throws -> SymmetricKey? {
        let devices = try await backend.devices()
        guard let me = devices.first(where: { $0.current && !$0.revoked }) else { throw BrainSyncError.noCurrentDevice }
        let active = Set(devices.filter { !$0.revoked }.map(\.id))
        let keys = try await backend.memoryKeys().filter { $0.keyVersion == Self.keyVersion && active.contains($0.deviceId) }
        let mine = keys.first { $0.deviceId == me.id }
        let publicKey = keyring.publicKey

        var memoryKey = keyring.memoryKey()
        if memoryKey == nil, let mine, mine.publicKey == publicKey, let wrapped = mine.wrappedKey {
            memoryKey = try? BrainCrypto.unwrap(wrapped, with: keyring.deviceKey())
            if let memoryKey { keyring.setMemoryKey(memoryKey) }
        }
        if memoryKey == nil {
            let someoneHasIt = keys.contains { $0.deviceId != me.id && $0.wrappedKey != nil }
            if someoneHasIt {
                if mine?.publicKey != publicKey || mine?.wrappedKey != nil {
                    try await backend.putMemoryKey(RemoteDeviceKey(deviceId: me.id, keyVersion: Self.keyVersion, publicKey: publicKey, wrappedKey: nil))
                }
                return nil
            }
            let fresh = BrainCrypto.newMemoryKey()
            keyring.setMemoryKey(fresh)
            memoryKey = fresh
        }
        guard let memoryKey else { return nil }

        if mine?.publicKey != publicKey || mine?.wrappedKey == nil {
            let wrapped = try BrainCrypto.wrap(memoryKey, forPublicKey: publicKey)
            try await backend.putMemoryKey(RemoteDeviceKey(deviceId: me.id, keyVersion: Self.keyVersion, publicKey: publicKey, wrappedKey: wrapped))
        }
        // Share with the account's other active Macs that are still waiting.
        for waiting in keys where waiting.deviceId != me.id && waiting.wrappedKey == nil {
            guard let wrapped = try? BrainCrypto.wrap(memoryKey, forPublicKey: waiting.publicKey) else { continue }
            try await backend.putMemoryKey(RemoteDeviceKey(deviceId: waiting.deviceId, keyVersion: Self.keyVersion, publicKey: waiting.publicKey, wrappedKey: wrapped))
        }
        return memoryKey
    }

    // MARK: Shards

    private func syncShards(key: SymmetricKey, now: Date) async throws -> BrainSyncOutcome {
        var saved = state.load()
        if saved.userID != keyring.userID { saved = BrainSyncState(userID: keyring.userID) }
        var pulled = 0
        var pushed = 0
        var remote = try await remoteShards()
        var remoteDigests: [String: String] = [:]

        for (id, blob) in remote where saved.versions[id] != blob.version {
            if let (graphPart, digest) = decode(blob, key: key) {
                pulled += graph.mergeSynced(graphPart)
                remoteDigests[id] = digest
            }
        }

        for index in 0..<BrainShards.count {
            let id = BrainShards.id(index)
            var attempt = 0
            while true {
                attempt += 1
                let part = BrainShards.split(graph.syncGraph())[id] ?? .empty
                let plain = try BrainShards.encode(part)
                let digest = BrainShards.digest(plain)
                let remoteVersion = remote[id]?.version ?? 0
                if part == .empty && remote[id] == nil { break }
                if remoteDigests[id] == digest || (saved.digests[id] == digest && saved.versions[id] == remoteVersion) {
                    saved.versions[id] = remoteVersion
                    saved.digests[id] = digest
                    break
                }
                guard plain.count <= Self.maxShardBytes else { throw BrainSyncError.tooLarge }
                let sealed = try BrainCrypto.seal(plain, key: key)
                switch try await backend.putMemoryBlob(id: id, expectedVersion: remoteVersion, keyVersion: Self.keyVersion,
                                                       nonce: sealed.nonce, ciphertext: sealed.ciphertext) {
                case .stored(let version):
                    saved.versions[id] = version
                    saved.digests[id] = digest
                    pushed += 1
                case .conflict:
                    guard attempt < maxAttempts else { throw BrainSyncError.conflict }
                    remote = try await remoteShards()
                    if let blob = remote[id], let (graphPart, remoteDigest) = decode(blob, key: key) {
                        pulled += graph.mergeSynced(graphPart)
                        remoteDigests[id] = remoteDigest
                    }
                    continue
                }
                break
            }
        }
        saved.lastSync = now
        state.save(saved)
        return .synced(pulled: pulled, pushed: pushed)
    }

    private func remoteShards() async throws -> [String: RemoteBlob] {
        Dictionary(try await backend.memoryBlobs().filter { $0.id.hasPrefix(BrainShards.prefix) }.map { ($0.id, $0) },
                   uniquingKeysWith: { first, _ in first })
    }

    /// A shard sealed with a key this Mac doesn't hold is skipped and later overwritten.
    private func decode(_ blob: RemoteBlob, key: SymmetricKey) -> (BrainGraph, String)? {
        guard blob.keyVersion == Self.keyVersion,
              let plain = try? BrainCrypto.open(.init(nonce: blob.nonce, ciphertext: blob.ciphertext), key: key),
              let part = try? JSONDecoder().decode(BrainGraph.self, from: plain),
              let canonical = try? BrainShards.encode(part) else { return nil }
        return (part, BrainShards.digest(canonical))
    }
}

/// The real server, through the saved session.
final class LiveBrainSyncBackend: BrainSyncBackend {
    private let client: BackendClient
    init(client: BackendClient = .live) { self.client = client }

    private func token() async throws -> String {
        guard let token = await SessionCoordinator.shared.accessToken(force: false) else {
            throw BackendFailure(status: 401, code: "unauthorized", message: "")
        }
        return token
    }

    func devices() async throws -> [RemoteDevice] { try await client.devices(accessToken: token()) }
    func memoryKeys() async throws -> [RemoteDeviceKey] { try await client.memoryKeys(accessToken: token()) }
    func putMemoryKey(_ key: RemoteDeviceKey) async throws { try await client.putMemoryKey(key, accessToken: token()) }
    func memoryBlobs() async throws -> [RemoteBlob] { try await client.memoryBlobs(accessToken: token()) }
    func putMemoryBlob(id: String, expectedVersion: Int, keyVersion: Int, nonce: String, ciphertext: String) async throws -> BlobPutResult {
        try await client.putMemoryBlob(id: id, expectedVersion: expectedVersion, keyVersion: keyVersion, nonce: nonce, ciphertext: ciphertext, accessToken: token())
    }
}

/// Runs the engine when the student has opted in and is signed in. Never otherwise.
@MainActor @Observable
final class BrainSyncController {
    static let shared = BrainSyncController()

    enum Status: Equatable {
        case off
        case idle
        case syncing
        case synced(Date)
        case waitingForKey
        case offline
        case signedOut
        case failed
    }

    private(set) var status: Status = .off
    private var timer: Timer?
    private var running = false
    var makeBackend: () -> BrainSyncBackend = { LiveBrainSyncBackend() }
    var secrets: BrainSecretStore = KeychainBrainSecrets.shared
    var stateStore: BrainSyncStateStore = DefaultsBrainSyncState()
    var graph: BrainGraphStore = MemoryStore.shared
    var userID: () -> String? = { SessionStore.load()?.user.id.nilIfEmpty }
    var isEnabled: () -> Bool = { MemoryStore.shared.consent.memorySync }

    init() {
        if let last = DefaultsBrainSyncState().load().lastSync { status = .synced(last) }
    }

    /// Called once at launch. A sync every 15 minutes while opted in.
    func start() {
        guard !MemoryStore.runningTests, timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { _ in
            Task { @MainActor in await BrainSyncController.shared.syncNow() }
        }
        Task { await syncNow() }
    }

    @discardableResult
    func syncNow() async -> BrainSyncOutcome? {
        guard isEnabled() else {
            status = .off
            return nil
        }
        guard let userID = userID() else {
            status = .signedOut
            return .signedOut
        }
        guard !running else { return nil }
        running = true
        defer { running = false }
        status = .syncing
        let engine = BrainSyncEngine(backend: makeBackend(), graph: graph,
                                     keyring: BrainKeyring(store: secrets, userID: userID), state: stateStore)
        let outcome = await engine.run()
        switch outcome {
        case .synced: status = .synced(stateStore.load().lastSync ?? Date())
        case .waitingForKey: status = .waitingForKey
        case .offline: status = .offline
        case .signedOut: status = .signedOut
        case .failed: status = .failed
        }
        return outcome
    }

    /// The account is gone; the keys for it are useless and should not linger.
    func forget(userID: String) {
        BrainKeyring(store: secrets, userID: userID).forget()
        stateStore.save(BrainSyncState())
        status = isEnabled() ? .idle : .off
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
