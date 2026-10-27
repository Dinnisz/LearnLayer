//
//  AppLogin.swift
//  LearnLayer
//

import CryptoKit
import Foundation
import Security

/// Browser sign-in, the way the Mac app hands the website a PKCE challenge and
/// takes back a one-time code on `learnlayer://auth/callback`.
enum AppLogin {
    static let redirectURI = "learnlayer://auth/callback"
    static let billingSuccess = "learnlayer://billing/success"

    /// 32 random bytes, base64url, which is 43 characters and matches the API verifier.
    static func randomToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess {
            return base64URL(Data(bytes))
        }
        let hex = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "")
        return String(hex.prefix(64))
    }

    static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URL(Data(digest))
    }

    static func loginURL(site: URL, verifier: String, state: String) -> URL {
        var components = URLComponents(url: site, resolvingAgainstBaseURL: false) ?? URLComponents()
        var base = components.path
        if base.hasSuffix("/") { base.removeLast() }
        components.path = base + "/login"
        components.queryItems = [
            URLQueryItem(name: "code_challenge", value: codeChallenge(for: verifier)),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
        ]
        return components.url ?? site
    }

    static func isAuthCallback(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == HomeRoute.scheme, url.host?.lowercased() == "auth" else { return false }
        return url.path == "/callback"
    }

    /// The one-time code and the state the website echoed. Nil when either is missing.
    static func parseCallback(_ url: URL) -> (code: String, state: String)? {
        guard isAuthCallback(url) else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty,
              let state = items.first(where: { $0.name == "state" })?.value, !state.isEmpty else { return nil }
        return (code, state)
    }

    static func isBillingSuccess(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == HomeRoute.scheme, url.host?.lowercased() == "billing" else { return false }
        return url.path == "/success" || url.path.isEmpty
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
