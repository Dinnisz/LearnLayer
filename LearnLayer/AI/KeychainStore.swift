//
//  KeychainStore.swift
//  LearnLayer
//

import Foundation
import Security

/// The OpenRouter API key lives only in the user's Keychain. Speech uses that same key.
///
/// Reading the key itself can make macOS ask the user for permission (every
/// new build while the app is signed to run locally), so it is read only when
/// a request needs it, once per launch. Checking whether a key exists never asks.
enum KeychainStore {
    private static let service = "LearnLayer.OpenRouter"
    private static let account = "api-key"
    private static var cachedKey: String?

    /// Whether a key is saved, without reading it.
    static var hasOpenRouterKey: Bool {
        var query = baseQuery
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    static var openRouterKey: String? {
        if let cachedKey { return cachedKey }
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        cachedKey = String(data: data, encoding: .utf8)
        return cachedKey
    }

    @discardableResult
    static func setOpenRouterKey(_ key: String?) -> Bool {
        SecItemDelete(baseQuery as CFDictionary)
        cachedKey = nil
        guard let key, !key.isEmpty else { return true }
        var item = baseQuery
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let saved = SecItemAdd(item as CFDictionary, nil) == errSecSuccess
        if saved { cachedKey = key }
        return saved
    }

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
