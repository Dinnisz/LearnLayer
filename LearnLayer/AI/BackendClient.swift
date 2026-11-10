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

struct UsageWindow: Codable, Equatable, Sendable {
    var usedUsdMicros: Int
    var limitUsdMicros: Int?
    var resetsAt: Date
}

struct AccountUsage: Codable, Equatable, Sendable {
    /// New day / week / month cost windows. Absent on an older server.
    var daily: UsageWindow? = nil
    var weekly: UsageWindow? = nil
    var monthly: UsageWindow? = nil
    // Legacy request counters (still filled by the server for one version).
    var dailyRequests: Int
    var dailyLimit: Int
    var monthlyRequests: Int
    var monthlyLimit: Int
    var monthlyCostUsdMicros: Int
    var monthlyCostLimitUsdMicros: Int
    var resetsDailyAt: Date
    var resetsMonthlyAt: Date

    /// 1 credit = $0.01 of API cost (10_000 USD micros), rounded up.
    static func credits(fromMicros micros: Int) -> Int {
        max(0, (micros + 9_999) / 10_000)
    }

    /// The window closest to full, for the single Settings bar.
    func nearestWindow() -> (name: String, used: Int, limit: Int, resetsAt: Date)? {
        var best: (name: String, used: Int, limit: Int, resetsAt: Date, fraction: Double)?
        func consider(_ name: String, _ window: UsageWindow?) {
            guard let window, let limit = window.limitUsdMicros, limit > 0 else { return }
            let fraction = Double(window.usedUsdMicros) / Double(limit)
            if best == nil || fraction > best!.fraction {
                best = (name, window.usedUsdMicros, limit, window.resetsAt, fraction)
            }
        }
        consider("day", daily)
        consider("week", weekly)
        consider("month", monthly)
        guard let best else { return nil }
        return (best.name, best.used, best.limit, best.resetsAt)
    }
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
    var taxIncluded: Bool? = nil
    var dailyRequestLimit: Int
    var monthlyRequestLimit: Int
    var monthlyCostLimitUsdMicros: Int
    var dailyCostLimitUsdMicros: Int? = nil
    var weeklyCostLimitUsdMicros: Int? = nil
    var dailyCreditLimit: Int? = nil
    var weeklyCreditLimit: Int? = nil
    var monthlyCreditLimit: Int? = nil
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
