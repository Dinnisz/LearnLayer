//
//  BackendClient.swift
//  LearnLayer
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct AccountUser: Codable, Equatable, Sendable {
    var id: String
    var email: String
    var name: String? = nil
}

struct AuthTokens: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var accessExpiresAt: Date
    var user: AccountUser
}

struct AccountPlan: Codable, Equatable, Sendable {
    var id: String
    var status: String
    var interval: String?
    var renewsAt: Date?
}

struct AccountUsage: Codable, Equatable, Sendable {
    var dailyRequests: Int
    var dailyLimit: Int
    var monthlyRequests: Int
    var monthlyLimit: Int
    var monthlyCostUsdMicros: Int
    var monthlyCostLimitUsdMicros: Int
    var resetsDailyAt: Date
    var resetsMonthlyAt: Date
}

struct AccountSnapshot: Codable, Equatable, Sendable {
    var user: AccountUser
    var plan: AccountPlan
    var usage: AccountUsage
}

struct PlanOffer: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var monthlyPriceCents: Int
    var yearlyPriceCents: Int?
    var currency: String
    var dailyRequestLimit: Int
    var monthlyRequestLimit: Int
    var monthlyCostLimitUsdMicros: Int
}

struct CheckoutLink: Codable, Equatable, Sendable {
    var url: URL?
    var stub: Bool
}

struct BackendFailure: Error, Equatable, Sendable {
    var status: Int
    var code: String
    var message: String
}

/// The Mac app’s calls to the LearnLayer API. The OpenRouter key never leaves the server.
struct BackendClient: Sendable {
    var baseURL: URL
    var session: URLSession

    static var live: BackendClient { BackendClient(baseURL: AIGateway.baseURL(), session: .shared) }

    func startEmail(_ email: String) async throws {
        _ = try await send(path: "/v1/auth/email/start", method: "POST", body: ["email": email], token: nil, as: OKBody.self)
    }

    func verify(email: String, code: String, deviceName: String) async throws -> AuthTokens {
        try await send(
            path: "/v1/auth/email/verify", method: "POST",
            body: ["email": email, "code": code, "deviceName": deviceName],
            token: nil, as: AuthTokens.self
        )
    }

    func refresh(refreshToken: String) async throws -> AuthTokens {
        try await send(path: "/v1/auth/refresh", method: "POST", body: ["refreshToken": refreshToken], token: nil, as: AuthTokens.self)
    }

    func logout(accessToken: String, refreshToken: String) async throws {
        _ = try await send(path: "/v1/auth/logout", method: "POST", body: ["refreshToken": refreshToken], token: accessToken, as: OKBody.self)
    }

    func me(accessToken: String) async throws -> AccountSnapshot {
        try await send(path: "/v1/me", method: "GET", body: nil, token: accessToken, as: AccountSnapshot.self)
    }

    func plans() async throws -> [PlanOffer] {
        try await send(path: "/v1/plans", method: "GET", body: nil, token: nil, as: PlanList.self).plans
    }

    func exchangeAppCode(code: String, codeVerifier: String, deviceName: String) async throws -> AuthTokens {
        try await send(
            path: "/v1/auth/app/token", method: "POST",
            body: ["code": code, "codeVerifier": codeVerifier, "deviceName": deviceName],
            token: nil, as: AuthTokens.self
        )
    }

    func checkout(accessToken: String, interval: String) async throws -> CheckoutLink {
        try await send(path: "/v1/billing/checkout", method: "POST", body: ["interval": interval], token: accessToken, as: CheckoutLink.self)
    }

    struct OKBody: Decodable { var ok: Bool? }
    private struct PlanList: Decodable { var plans: [PlanOffer] }
    private struct ErrorBody: Decodable {
        struct Detail: Decodable { var code: String?; var message: String? }
        var error: Detail?
    }

    private func send<T: Decodable>(path: String, method: String, body: [String: String]?, token: String?, as type: T.Type) async throws -> T {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) }
        return try await send(path: path, method: method, json: data, token: token, as: type)
    }

    /// Any JSON body. Throws `BackendFailure` for a non-2xx answer.
    func send<T: Decodable>(path: String, method: String, json: Data?, token: String?, as type: T.Type) async throws -> T {
        let (status, data) = try await raw(path: path, method: method, json: json, token: token)
        guard (200..<300).contains(status) else {
            let parsed = try? JSONDecoder().decode(ErrorBody.self, from: data)
            throw BackendFailure(status: status, code: parsed?.error?.code ?? "http", message: parsed?.error?.message ?? "")
        }
        if T.self == OKBody.self, data.isEmpty { return OKBody() as! T }
        return try Self.decoder.decode(T.self, from: data)
    }

    /// The status and body as they came, for callers that read an error body themselves.
    func raw(path: String, method: String, json: Data?, token: String?) async throws -> (Int, Data) {
        let url = AIGateway.endpoint(path, base: baseURL)
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let json {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = json
        }
        let (data, response) = try await session.data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: text))
        }
        return decoder
    }()
}
