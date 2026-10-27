//
//  BrainSyncCrypto.swift
//  LearnLayer
//
//  End-to-end keys for the memory copy on the server.
//  One random memory key per account, sealed with AES-GCM. Each Mac has its own
//  Curve25519 key in the Keychain; the memory key travels between Macs only wrapped
//  for a Mac's public key. The server never sees the memory key or the plaintext.
//

import CryptoKit
import Foundation
import Security

enum BrainSyncError: Error, Equatable {
    case corrupt
    case noCurrentDevice
    case conflict
    case tooLarge
}

nonisolated enum BrainCrypto {
    struct Sealed: Equatable, Sendable {
        var nonce: String
        var ciphertext: String
    }

    static let wrapInfo = Data("LearnLayer.memory.wrap.v1".utf8)

    static func newMemoryKey() -> SymmetricKey { SymmetricKey(size: .bits256) }

    static func seal(_ plaintext: Data, key: SymmetricKey) throws -> Sealed {
        let box = try AES.GCM.seal(plaintext, using: key)
        return Sealed(nonce: Data(box.nonce).base64EncodedString(), ciphertext: (box.ciphertext + box.tag).base64EncodedString())
    }

    static func open(_ sealed: Sealed, key: SymmetricKey) throws -> Data {
        guard let nonce = Data(base64Encoded: sealed.nonce),
              let body = Data(base64Encoded: sealed.ciphertext), body.count >= 16 else { throw BrainSyncError.corrupt }
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: body.prefix(body.count - 16), tag: body.suffix(16))
        return try AES.GCM.open(box, using: key)
    }

    /// Ephemeral public key (32 bytes) || AES-GCM combined, base64.
    static func wrap(_ memoryKey: SymmetricKey, forPublicKey publicKey: String) throws -> String {
        guard let raw = Data(base64Encoded: publicKey) else { throw BrainSyncError.corrupt }
        let recipient = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: raw)
        let ephemeral = Curve25519.KeyAgreement.PrivateKey()
        let kek = try keyEncryptionKey(ephemeral: ephemeral.publicKey, recipient: recipient,
                                       secret: ephemeral.sharedSecretFromKeyAgreement(with: recipient))
        let box = try AES.GCM.seal(memoryKey.withUnsafeBytes { Data($0) }, using: kek)
        guard let combined = box.combined else { throw BrainSyncError.corrupt }
        return (ephemeral.publicKey.rawRepresentation + combined).base64EncodedString()
    }

    static func unwrap(_ wrapped: String, with privateKey: Curve25519.KeyAgreement.PrivateKey) throws -> SymmetricKey {
        guard let data = Data(base64Encoded: wrapped), data.count > 32 else { throw BrainSyncError.corrupt }
        let ephemeral = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: data.prefix(32))
        let kek = try keyEncryptionKey(ephemeral: ephemeral, recipient: privateKey.publicKey,
                                       secret: privateKey.sharedSecretFromKeyAgreement(with: ephemeral))
        let raw = try AES.GCM.open(AES.GCM.SealedBox(combined: data.dropFirst(32)), using: kek)
        guard raw.count == 32 else { throw BrainSyncError.corrupt }
        return SymmetricKey(data: raw)
    }

    private static func keyEncryptionKey(ephemeral: Curve25519.KeyAgreement.PublicKey, recipient: Curve25519.KeyAgreement.PublicKey, secret: SharedSecret) -> SymmetricKey {
        secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: wrapInfo,
                                       sharedInfo: ephemeral.rawRepresentation + recipient.rawRepresentation,
                                       outputByteCount: 32)
    }
}

/// Where the keys live. The Keychain in the app, a dictionary in tests.
protocol BrainSecretStore: AnyObject {
    func read(_ account: String) -> Data?
    @discardableResult func write(_ account: String, _ data: Data?) -> Bool
}

/// This-device-only Keychain items, so the keys never ride along in an iCloud Keychain backup.
final class KeychainBrainSecrets: BrainSecretStore {
    static let shared = KeychainBrainSecrets()
    private let service = "app.learnlayer.memory-sync"

    func read(_ account: String) -> Data? {
        var query = base(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    func write(_ account: String, _ data: Data?) -> Bool {
        SecItemDelete(base(account) as CFDictionary)
        guard let data else { return true }
        var item = base(account)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    private func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
}

final class InMemoryBrainSecrets: BrainSecretStore {
    private(set) var items: [String: Data] = [:]
    func read(_ account: String) -> Data? { items[account] }
    func write(_ account: String, _ data: Data?) -> Bool {
        items[account] = data
        return true
    }
}

/// The two keys for one account on this Mac.
struct BrainKeyring {
    let store: BrainSecretStore
    let userID: String

    func deviceKey() -> Curve25519.KeyAgreement.PrivateKey {
        if let raw = store.read("device." + userID), let key = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: raw) {
            return key
        }
        let key = Curve25519.KeyAgreement.PrivateKey()
        store.write("device." + userID, key.rawRepresentation)
        return key
    }

    var publicKey: String { deviceKey().publicKey.rawRepresentation.base64EncodedString() }

    func memoryKey() -> SymmetricKey? {
        guard let raw = store.read("memory." + userID), raw.count == 32 else { return nil }
        return SymmetricKey(data: raw)
    }

    func setMemoryKey(_ key: SymmetricKey) {
        store.write("memory." + userID, key.withUnsafeBytes { Data($0) })
    }

    func forget() {
        store.write("device." + userID, nil)
        store.write("memory." + userID, nil)
    }
}
