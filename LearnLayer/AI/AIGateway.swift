//
//  AIGateway.swift
//  LearnLayer
//

import Foundation

enum AIPurpose: String, Sendable {
    case chat, speech
}

struct AITransport: Sendable, Equatable {
    enum Kind: Sendable, Equatable { case local, backend, none }
    var url: URL
    var bearer: String
    var kind: Kind
}

/// Where a model or speech call goes. Evaluations keep the Keychain key and talk to OpenRouter.
/// A signed-in copy of the app talks to the LearnLayer API, which holds the key.
enum AIGateway {
    static let productionBase = URL(string: "https://api.getlearnlayer.com")!
    static let productionSite = URL(string: "https://getlearnlayer.com")!
    static let chatPath = "/v1/chat/completions"
    static let speechPath = "/v1/audio/speech"
    static let localKeyFlags: Set<String> = [
        "-useLocalKey", "-eval", "-evalExam", "-evalPapers", "-evalFigures", "-evalTry", "-evalVariants",
        "-solve", "-illustrationCheck", "-voiceCheck", "-liveExplanation", "-evalFastTranscription",
        "-timeRead",
    ]

    private static let openRouterChat = URL(string: "https://openrouter.ai/api/v1/chat/completions")!
    private static let openRouterSpeech = URL(string: "https://openrouter.ai/api/v1/audio/speech")!

    /// Plain http is only for a local `wrangler dev`. Release builds refuse it, so a
    /// stray LEARNLAYER_API_BASE can't send tokens and questions unencrypted.
    #if DEBUG
    static let allowsInsecureAPIBase = true
    #else
    static let allowsInsecureAPIBase = false
    #endif

    static func baseURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        allowInsecure: Bool = allowsInsecureAPIBase
    ) -> URL {
        let url = absoluteURL(environment["LEARNLAYER_API_BASE"], fallback: productionBase)
        if !allowInsecure, url.scheme?.lowercased() != "https" { return productionBase }
        return url
    }

    /// The marketing site. Login, account and checkout live here, not in the app.
    static func siteBase(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        absoluteURL(environment["LEARNLAYER_SITE_BASE"], fallback: productionSite)
    }

    static func sitePage(_ path: String, query: [String: String] = [:], environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        let site = siteBase(environment: environment)
        var components = URLComponents(url: site, resolvingAgainstBaseURL: false) ?? URLComponents()
        var base = components.path
        if base.hasSuffix("/") { base.removeLast() }
        components.path = base + (path.hasPrefix("/") ? path : "/" + path)
        if !query.isEmpty {
            components.queryItems = query.keys.sorted().map { URLQueryItem(name: $0, value: query[$0]) }
        }
        return components.url ?? site
    }

    private static func absoluteURL(_ raw: String?, fallback: URL) -> URL {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", url.host != nil {
            return url
        }
        return fallback
    }

    static func endpoint(_ path: String, base: URL) -> URL {
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false) ?? URLComponents()
        let prefix = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = prefix + path
        return components.url ?? base
    }

    /// Explicit flags win, so an evaluation uses the local key even if a session is saved.
    /// Debug builds without a session also keep the key, so existing evals and Xcode runs still work.
    static func prefersLocalKey(
        arguments: [String],
        environment: [String: String],
        hasLocalKey: Bool,
        hasSession: Bool
    ) -> Bool {
        guard hasLocalKey else { return false }
        let explicit = environment["LEARNLAYER_USE_LOCAL_KEY"] == "1" || arguments.contains { localKeyFlags.contains($0) }
        if explicit { return true }
        #if DEBUG
        if !hasSession && environment["LEARNLAYER_API_BASE"] == nil { return true }
        #endif
        return false
    }

    /// The fast transcription model is on OpenRouter only (the LearnLayer API does not list it). A Debug
    /// build with a key in the Keychain asks it with that key even when LEARNLAYER_API_BASE is set or a
    /// session is saved, so a click on a flattened formula is typeset at once; Release keeps `prefersLocalKey`.
    static func fastModelUsesLocalKey(
        arguments: [String],
        environment: [String: String],
        hasLocalKey: Bool,
        hasSession: Bool
    ) -> Bool {
        if prefersLocalKey(arguments: arguments, environment: environment, hasLocalKey: hasLocalKey, hasSession: hasSession) {
            return true
        }
        #if DEBUG
        return hasLocalKey
        #else
        return false
        #endif
    }

    /// Straight to OpenRouter with the Keychain key.
    static func localTransport(key: String) -> AITransport {
        AITransport(url: openRouterChat, bearer: key, kind: .local)
    }

    static func hasCredentials(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        hasLocalKey: Bool = KeychainStore.hasOpenRouterKey,
        hasSession: Bool = SessionStore.hasRefreshToken
    ) -> Bool {
        #if DEBUG
        if OpenRouterClient.transportOverride != nil { return true }
        #endif
        if prefersLocalKey(arguments: arguments, environment: environment, hasLocalKey: hasLocalKey, hasSession: hasSession) {
            return true
        }
        return hasSession
    }

    static func requireCredential() throws -> String {
        #if DEBUG
        if OpenRouterClient.transportOverride != nil { return "" }
        #endif
        guard hasCredentials() else { throw ExplanationProvider.Failure.missingKey }
        return KeychainStore.openRouterKey ?? ""
    }

    static func transport(passedKey: String, purpose: AIPurpose) async -> AITransport {
        let arguments = ProcessInfo.processInfo.arguments
        let environment = ProcessInfo.processInfo.environment
        let stored = KeychainStore.openRouterKey ?? ""
        let key = passedKey.isEmpty ? stored : passedKey
        let hasSession = SessionStore.hasRefreshToken
        let direct = purpose == .speech ? openRouterSpeech : openRouterChat
        if prefersLocalKey(arguments: arguments, environment: environment, hasLocalKey: !key.isEmpty, hasSession: hasSession) {
            return AITransport(url: direct, bearer: key, kind: .local)
        }
        if hasSession, let token = await SessionCoordinator.shared.accessToken(force: false), !token.isEmpty {
            let path = purpose == .speech ? speechPath : chatPath
            return AITransport(url: endpoint(path, base: baseURL(environment: environment)), bearer: token, kind: .backend)
        }
        return AITransport(url: direct, bearer: "", kind: .none)
    }

    static func forceRefresh() async -> String? {
        await SessionCoordinator.shared.accessToken(force: true)
    }

    /// Checkout links are opened only when they are HTTPS on a Paddle host.
    static func isCheckoutURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return host == "paddle.com" || host.hasSuffix(".paddle.com")
    }
}
