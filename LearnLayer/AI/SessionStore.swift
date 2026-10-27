//
//  SessionStore.swift
//  LearnLayer
//

import Foundation
import Security

/// Access and refresh tokens for the LearnLayer API. The OpenRouter key is not stored here.
enum SessionStore {
    private static let service = "LearnLayer.Session"
    private static let accessAccount = "access"
    private static let refreshAccount = "refresh"
    private static let expiryAccount = "access-expiry"
    private static let verifierAccount = "pkce-verifier"
    private static let stateAccount = "pkce-state"
    private static let emailKey = "learnLayerAccountEmail"
    private static var cached: AuthTokens?

    static var hasRefreshToken: Bool { itemExists(refreshAccount) }

    static func needsRefresh(expiresAt: Date, now: Date) -> Bool {
        expiresAt.timeIntervalSince(now) < 60
    }

    static func load() -> AuthTokens? {
        if let cached { return cached }
        guard let access = read(accessAccount), let refresh = read(refreshAccount), let expiry = read(expiryAccount),
              let date = formatter.date(from: expiry) else { return nil }
        let email = UserDefaults.standard.string(forKey: emailKey) ?? ""
        let tokens = AuthTokens(accessToken: access, refreshToken: refresh, accessExpiresAt: date, user: AccountUser(id: "", email: email))
        cached = tokens
        return tokens
    }

    @discardableResult
    static func save(_ tokens: AuthTokens) -> Bool {
        let expiry = formatter.string(from: tokens.accessExpiresAt)
        guard write(accessAccount, tokens.accessToken), write(refreshAccount, tokens.refreshToken), write(expiryAccount, expiry) else {
            clear()
            return false
        }
        UserDefaults.standard.set(tokens.user.email, forKey: emailKey)
        cached = tokens
        return true
    }

    static func clear() {
        delete(accessAccount)
        delete(refreshAccount)
        delete(expiryAccount)
        clearHandoff()
        UserDefaults.standard.removeObject(forKey: emailKey)
        cached = nil
    }

    /// The PKCE verifier never goes to the website. It stays here until the callback.
    @discardableResult
    static func saveHandoff(verifier: String, state: String) -> Bool {
        guard write(verifierAccount, verifier), write(stateAccount, state) else {
            clearHandoff()
            return false
        }
        return true
    }

    static func loadHandoff() -> (verifier: String, state: String)? {
        guard let verifier = read(verifierAccount), let state = read(stateAccount), !verifier.isEmpty, !state.isEmpty else { return nil }
        return (verifier, state)
    }

    static func clearHandoff() {
        delete(verifierAccount)
        delete(stateAccount)
    }

    private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static func itemExists(_ account: String) -> Bool {
        var query = base(account)
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    private static func read(_ account: String) -> String? {
        var query = base(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func write(_ account: String, _ value: String) -> Bool {
        delete(account)
        var item = base(account)
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    private static func delete(_ account: String) {
        SecItemDelete(base(account) as CFDictionary)
    }

    private static func base(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}

/// One refresh at a time, so two model calls don’t rotate the refresh token twice.
actor SessionCoordinator {
    static let shared = SessionCoordinator()
    private var inflight: Task<String?, Never>?

    func accessToken(force: Bool) async -> String? {
        if let inflight { return await inflight.value }
        let task = Task { await self.load(force: force) }
        inflight = task
        let value = await task.value
        inflight = nil
        return value
    }

    private func load(force: Bool) async -> String? {
        guard let session = SessionStore.load() else { return nil }
        if !force && !SessionStore.needsRefresh(expiresAt: session.accessExpiresAt, now: Date()) {
            return session.accessToken
        }
        do {
            let refreshed = try await BackendClient.live.refresh(refreshToken: session.refreshToken)
            SessionStore.save(refreshed)
            return refreshed.accessToken
        } catch {
            SessionStore.clear()
            return nil
        }
    }
}
