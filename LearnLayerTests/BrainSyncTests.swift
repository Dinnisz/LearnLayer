import CryptoKit
import Foundation
import Testing
@testable import LearnLayer

/// One account on a pretend server, with the same version rules as `PUT /v1/memory/blobs/:id`.
@MainActor
final class FakeBrainServer {
    var devices: [RemoteDevice] = []
    var keys: [String: RemoteDeviceKey] = [:]
    var blobs: [String: RemoteBlob] = [:]
    var offline = false
    var calls = 0
    /// Runs before a blob PUT, to let another Mac write in between.
    var beforePut: ((String) -> Void)?

    func addDevice(_ id: String) {
        devices.append(RemoteDevice(id: id, name: id, createdAt: Date(), lastSeenAt: nil, revoked: false, current: false))
    }
}

@MainActor
final class FakeBrainBackend: BrainSyncBackend {
    let server: FakeBrainServer
    let deviceID: String
    init(server: FakeBrainServer, deviceID: String) {
        self.server = server
        self.deviceID = deviceID
    }

    private func gate() throws {
        server.calls += 1
        if server.offline { throw URLError(.notConnectedToInternet) }
    }

    func devices() async throws -> [RemoteDevice] {
        try gate()
        return server.devices.map { var device = $0; device.current = device.id == deviceID; return device }
    }

    func memoryKeys() async throws -> [RemoteDeviceKey] {
        try gate()
        return server.keys.values.sorted { $0.deviceId < $1.deviceId }
    }

    func putMemoryKey(_ key: RemoteDeviceKey) async throws {
        try gate()
        server.keys[key.deviceId] = key
    }

    func memoryBlobs() async throws -> [RemoteBlob] {
        try gate()
        return Array(server.blobs.values)
    }

    func putMemoryBlob(id: String, expectedVersion: Int, keyVersion: Int, nonce: String, ciphertext: String) async throws -> BlobPutResult {
        try gate()
        if let hook = server.beforePut { server.beforePut = nil; hook(id) }
        let current = server.blobs[id]?.version ?? 0
        guard current == expectedVersion else { return .conflict(currentVersion: current) }
        server.blobs[id] = RemoteBlob(id: id, version: current + 1, keyVersion: keyVersion, nonce: nonce, ciphertext: ciphertext)
        return .stored(version: current + 1)
    }
}

@MainActor
final class FakeGraph: BrainGraphStore {
    var graph = BrainGraph.empty
    func syncGraph() -> BrainGraph { graph }
    func mergeSynced(_ remote: BrainGraph) -> Int {
        let merged = BrainMerge.merge(local: graph, remote: remote)
        graph = merged.graph
        return merged.changed
    }
}

@MainActor
struct FakeMac {
    let graph = FakeGraph()
    let secrets = InMemoryBrainSecrets()
    let state = InMemoryBrainSyncState()
    let backend: FakeBrainBackend

    init(_ id: String, server: FakeBrainServer) {
        server.addDevice(id)
        backend = FakeBrainBackend(server: server, deviceID: id)
    }

    var engine: BrainSyncEngine {
        BrainSyncEngine(backend: backend, graph: graph, keyring: BrainKeyring(store: secrets, userID: "u1"), state: state)
    }
}

private func node(_ id: String, _ data: String, at stamp: Int, deleted: Int? = nil) -> MemoryNode {
    MemoryNode(id: id, kind: "concept", data: data, createdAt: 1, updatedAt: stamp, deletedAt: deleted)
}

private func edge(_ src: String, _ dst: String, at stamp: Int, deleted: Int? = nil) -> MemoryEdge {
    MemoryEdge(src: src, dst: dst, type: "prereq", weight: 1, source: "test", updatedAt: stamp, deletedAt: deleted)
}

@Suite(.serialized) @MainActor
struct BrainSyncTests {
    @Test func sealOpensOnlyWithTheSameKeyAndHidesThePlaintext() throws {
        let key = BrainCrypto.newMemoryKey()
        let plain = Data("derivadas da função composta".utf8)
        let sealed = try BrainCrypto.seal(plain, key: key)
        #expect(try BrainCrypto.open(sealed, key: key) == plain)
        #expect(!(Data(base64Encoded: sealed.ciphertext) ?? Data()).range(of: Data("derivadas".utf8)).map { _ in true }.isSomething)
        #expect(throws: (any Error).self) { try BrainCrypto.open(sealed, key: BrainCrypto.newMemoryKey()) }
        var tampered = sealed
        tampered.nonce = Data(repeating: 0, count: 12).base64EncodedString()
        #expect(throws: (any Error).self) { try BrainCrypto.open(tampered, key: key) }
    }

    @Test func aWrappedKeyOpensOnlyForItsDevice() throws {
        let memory = BrainCrypto.newMemoryKey()
        let mac = Curve25519.KeyAgreement.PrivateKey()
        let other = Curve25519.KeyAgreement.PrivateKey()
        let wrapped = try BrainCrypto.wrap(memory, forPublicKey: mac.publicKey.rawRepresentation.base64EncodedString())
        let opened = try BrainCrypto.unwrap(wrapped, with: mac)
        #expect(opened.withUnsafeBytes { Data($0) } == memory.withUnsafeBytes { Data($0) })
        #expect(throws: (any Error).self) { try BrainCrypto.unwrap(wrapped, with: other) }
    }

    @Test func keyringKeepsTheDeviceKeyPerAccount() {
        let secrets = InMemoryBrainSecrets()
        let first = BrainKeyring(store: secrets, userID: "u1")
        #expect(first.publicKey == first.publicKey)
        #expect(BrainKeyring(store: secrets, userID: "u2").publicKey != first.publicKey)
        first.setMemoryKey(BrainCrypto.newMemoryKey())
        #expect(first.memoryKey() != nil)
        first.forget()
        #expect(first.memoryKey() == nil)
        #expect(secrets.items.keys.allSatisfy { !$0.hasSuffix(".u1") })
    }

    @Test func mergeKeepsTheNewerChangeAndTombstones() {
        let local = BrainGraph(nodes: [node("a", "here", at: 5), node("b", "old", at: 1)], edges: [edge("a", "b", at: 5)])
        let remote = BrainGraph(nodes: [node("a", "there", at: 3), node("b", "gone", at: 1, deleted: 9), node("c", "new", at: 2)],
                                edges: [edge("a", "b", at: 4, deleted: 4), edge("b", "c", at: 2)])
        let merged = BrainMerge.merge(local: local, remote: remote)
        #expect(merged.graph.nodes.map(\.id) == ["a", "b", "c"])
        #expect(merged.graph.nodes[0].data == "here")
        #expect(merged.graph.nodes[1].deletedAt == 9)
        #expect(merged.graph.edges.first { $0.src == "a" }?.deletedAt == nil)
        #expect(merged.graph.edges.count == 2)
        #expect(merged.changed == 3)
        #expect(BrainMerge.merge(local: merged.graph, remote: remote).changed == 0)
    }

    @Test func shardsAreStableAndCarryEdgesWithTheirSource() throws {
        let graph = BrainGraph(nodes: (0..<40).map { node("n\($0)", "x", at: 1) }, edges: [edge("n1", "n2", at: 1)])
        let shards = BrainShards.split(graph)
        #expect(shards.values.reduce(0) { $0 + $1.nodes.count } == 40)
        #expect(shards.count > 1)
        let home = BrainShards.id(BrainShards.index(of: "n1"))
        #expect(shards[home]?.edges.count == 1)
        let shuffled = BrainGraph(nodes: graph.nodes.reversed(), edges: graph.edges)
        #expect(try BrainShards.encode(shards[home]!) == BrainShards.encode(BrainShards.split(shuffled)[home]!))
    }

    @Test func twoMacsConvergeAndTheServerSeesOnlyCiphertext() async throws {
        let server = FakeBrainServer()
        let first = FakeMac("mac-a", server: server)
        first.graph.graph = BrainGraph(nodes: [node("limites", "Limites laterais", at: 10)], edges: [])
        #expect(await first.engine.run() == .synced(pulled: 0, pushed: 1))
        #expect(server.keys["mac-a"]?.wrappedKey != nil)
        for blob in server.blobs.values {
            #expect(!(Data(base64Encoded: blob.ciphertext) ?? Data()).range(of: Data("Limites".utf8)).map { _ in true }.isSomething)
        }

        let second = FakeMac("mac-b", server: server)
        second.graph.graph = BrainGraph(nodes: [node("vetores", "Vetores", at: 11)], edges: [])
        #expect(await second.engine.run() == .waitingForKey)
        #expect(second.graph.graph.nodes.count == 1)
        #expect(server.keys["mac-b"]?.wrappedKey == nil)

        // The first Mac shares the key on its next run; then the second can read and write.
        _ = await first.engine.run()
        #expect(server.keys["mac-b"]?.wrappedKey != nil)
        guard case .synced = await second.engine.run() else { Issue.record("second Mac did not sync"); return }
        _ = await first.engine.run()
        #expect(Set(first.graph.graph.nodes.map(\.id)) == ["limites", "vetores"])
        #expect(Set(second.graph.graph.nodes.map(\.id)) == ["limites", "vetores"])

        // A deletion travels too.
        second.graph.graph.nodes = second.graph.graph.nodes.map { $0.id == "limites" ? node("limites", "Limites laterais", at: 10, deleted: 20) : $0 }
        _ = await second.engine.run()
        _ = await first.engine.run()
        #expect(first.graph.graph.nodes.first { $0.id == "limites" }?.deletedAt == 20)
    }

    @Test func nothingChangedMeansNoUpload() async {
        let server = FakeBrainServer()
        let mac = FakeMac("mac-a", server: server)
        mac.graph.graph = BrainGraph(nodes: [node("a", "x", at: 1)], edges: [])
        _ = await mac.engine.run()
        #expect(await mac.engine.run() == .synced(pulled: 0, pushed: 0))
    }

    @Test func aConflictIsMergedAndRetried() async throws {
        let server = FakeBrainServer()
        let first = FakeMac("mac-a", server: server)
        let second = FakeMac("mac-b", server: server)
        first.graph.graph = BrainGraph(nodes: [node("a", "base", at: 1)], edges: [])
        _ = await first.engine.run()
        _ = await second.engine.run()
        _ = await first.engine.run()
        _ = await second.engine.run()
        #expect(second.graph.graph.nodes.map(\.id) == ["a"])

        // Same shard on both: "a" edited on the first Mac, a node in "a"'s shard added on the second.
        let shard = BrainShards.index(of: "a")
        let sibling = (0..<500).map { "s\($0)" }.first { BrainShards.index(of: $0) == shard && $0 != "a" }!
        first.graph.graph.nodes = [node("a", "edited", at: 5)]
        second.graph.graph.nodes.append(node(sibling, "added", at: 6))
        _ = await first.engine.run()
        let outcome = await second.engine.run()
        guard case .synced = outcome else { Issue.record("expected sync, got \(outcome)"); return }
        _ = await first.engine.run()
        #expect(Set(first.graph.graph.nodes.map(\.id)) == ["a", sibling])
        #expect(first.graph.graph.nodes.first { $0.id == "a" }?.data == "edited")
        #expect(second.graph.graph.nodes.first { $0.id == "a" }?.data == "edited")
    }

    @Test func aStaleWriteGets409ThenSucceeds() async throws {
        let server = FakeBrainServer()
        let first = FakeMac("mac-a", server: server)
        let second = FakeMac("mac-b", server: server)
        _ = await first.engine.run()
        _ = await second.engine.run()
        _ = await first.engine.run()
        _ = await second.engine.run()
        second.graph.graph = BrainGraph(nodes: [node("a", "from b", at: 3)], edges: [])
        let shardID = BrainShards.id(BrainShards.index(of: "a"))
        // Another Mac bumps the same shard right before this PUT.
        server.beforePut = { id in
            let key = BrainKeyring(store: first.secrets, userID: "u1").memoryKey()!
            let other = BrainGraph(nodes: [node("a", "from a", at: 2)], edges: [])
            let sealed = try! BrainCrypto.seal(try! BrainShards.encode(other), key: key)
            let version = (server.blobs[id]?.version ?? 0) + 1
            server.blobs[id] = RemoteBlob(id: id, version: version, keyVersion: 1, nonce: sealed.nonce, ciphertext: sealed.ciphertext)
        }
        #expect(await second.engine.run() == .synced(pulled: 0, pushed: 1))
        #expect(server.blobs[shardID]?.version == 2)
        _ = await first.engine.run()
        #expect(first.graph.graph.nodes.first?.data == "from b")
    }

    @Test func offlineKeepsLocalMemoryUntouched() async {
        let server = FakeBrainServer()
        let mac = FakeMac("mac-a", server: server)
        mac.graph.graph = BrainGraph(nodes: [node("a", "x", at: 1)], edges: [])
        server.offline = true
        #expect(await mac.engine.run() == .offline)
        #expect(mac.graph.graph.nodes.count == 1)
        #expect(mac.state.state.lastSync == nil)
        server.offline = false
        #expect(await mac.engine.run() == .synced(pulled: 0, pushed: 1))
    }

    @Test func aRevokedMacGetsNoKey() async {
        let server = FakeBrainServer()
        let first = FakeMac("mac-a", server: server)
        _ = await first.engine.run()
        server.keys["gone"] = RemoteDeviceKey(deviceId: "gone", keyVersion: 1, publicKey: BrainKeyring(store: InMemoryBrainSecrets(), userID: "x").publicKey, wrappedKey: nil)
        server.devices.append(RemoteDevice(id: "gone", name: "gone", createdAt: Date(), lastSeenAt: nil, revoked: true, current: false))
        _ = await first.engine.run()
        #expect(server.keys["gone"]?.wrappedKey == nil)
    }

    @Test func controllerDoesNothingUntilTheStudentOptsIn() async {
        let server = FakeBrainServer()
        server.addDevice("mac-a")
        let controller = BrainSyncController()
        controller.makeBackend = { FakeBrainBackend(server: server, deviceID: "mac-a") }
        controller.secrets = InMemoryBrainSecrets()
        controller.stateStore = InMemoryBrainSyncState()
        controller.graph = FakeGraph()
        controller.userID = { "u1" }
        var enabled = false
        controller.isEnabled = { enabled }
        #expect(await controller.syncNow() == nil)
        #expect(server.calls == 0)
        #expect(controller.status == .off)

        enabled = true
        controller.userID = { nil }
        #expect(await controller.syncNow() == .signedOut)
        #expect(server.calls == 0)

        controller.userID = { "u1" }
        guard case .synced = await controller.syncNow() else { Issue.record("expected sync"); return }
        guard case .synced = controller.status else { Issue.record("status not synced"); return }
    }

    @Test func memoryStoreMergeIsLocalFirst() {
        let store = MemoryStore(fileURL: nil)
        #expect(store.syncGraph() == .empty)
        let changed = store.mergeSynced(BrainGraph(nodes: [node("a", "x", at: 1)], edges: [edge("a", "b", at: 1)]))
        #expect(changed == 2)
        #expect(store.syncGraph().nodes.map(\.id) == ["a"])
        #expect(store.mergeSynced(BrainGraph(nodes: [node("a", "older", at: 0)], edges: [])) == 0)
    }

    @Test func consentIsAskedOnlyWhenVersionsChanged() {
        let current = ConsentVersions(terms: "2026-10", privacy: "2026-10")
        #expect(AccountModel.consentToAsk(ConsentStatus(current: current, upToDate: true)) == nil)
        #expect(AccountModel.consentToAsk(ConsentStatus(current: current, upToDate: false)) == current)
    }
}

struct AccountAndSyncCopyTests {
    @Test func newAccountAndSyncStringsHaveEuropeanPortuguese() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("LearnLayer/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let strings = try #require(json?["strings"] as? [String: Any])
        let keys = [
            "Devices", "Removing a device signs it out. Its memory key stops working there.", "Remove", "Remove this device?",
            "%@ will be signed out.", "Last used %@", "Account data", "Download my data", "Download…", "Delete account",
            "Delete account…", "Delete your account?", "Type your email to confirm", "That isn’t the email of this account.",
            "Before you continue", "To use your LearnLayer account, accept the Terms of Use and the Privacy Policy.",
            "Read the Terms of Use", "Read the Privacy Policy", "Accept and continue", "Sync status", "Sync now",
            "Not synced yet.", "Syncing…", "Synced %@.", "Waiting for another of your Macs to share the key. Open LearnLayer there.",
            "Offline. Your memory stays on this Mac and syncs later.", "Sign in to sync your memory.",
            "Couldn’t sync. Your memory on this Mac is unchanged.", "Couldn’t remove that device. Try again.", "Couldn’t save the file.",
        ]
        let brazilian = ["tela", "você", "usuário", "arquivo", "salvar", "configurações", "baixar", "deletar", "celular"]
        for key in keys {
            let entry = (strings[key] as? [String: Any])?["localizations"] as? [String: Any]
            let unit = (entry?["pt-PT"] as? [String: Any])?["stringUnit"] as? [String: Any]
            let text = try #require(unit?["value"] as? String, "no pt-PT for “\(key)”").lowercased()
            for word in brazilian { #expect(!text.contains(word), "“\(key)” reads Brazilian: \(word)") }
            #expect(key.components(separatedBy: "%@").count == text.components(separatedBy: "%@").count, "placeholder mismatch in “\(key)”")
        }
    }
}

private extension Optional where Wrapped == Bool {
    var isSomething: Bool { self ?? false }
}
