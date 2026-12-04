import Foundation
import Testing
@testable import LearnLayer

/// Scripted HTTP for `BackendClient`. One responder at a time; the suite does not run in parallel.
nonisolated final class ScriptedURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var responder: ((URLRequest) -> (Int, Data))?
    nonisolated(unsafe) static var lastRequest: URLRequest?

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }

    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    nonisolated override func startLoading() {
        Self.lastRequest = request
        let (status, data) = Self.responder?(request) ?? (500, Data(#"{"error":{"code":"script","message":""}}"#.utf8))
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://api.getlearnlayer.com")!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    nonisolated override func stopLoading() {}
}

@Suite(.serialized) @MainActor
struct BackendClientTests {
    private func client() -> BackendClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ScriptedURLProtocol.self]
        return BackendClient(baseURL: URL(string: "https://api.test")!, session: URLSession(configuration: configuration))
    }

    @Test func verifyDecodesTokensAndPlansDecodeCheckout() async throws {
        let tokens = """
        {"accessToken":"access","refreshToken":"refresh","accessExpiresAt":"2026-10-26T12:00:00Z","user":{"id":"u1","email":"ana@escola.pt"}}
        """
        ScriptedURLProtocol.responder = { _ in (200, Data(tokens.utf8)) }
        let decoded = try await client().verify(email: "ana@escola.pt", code: "123456", deviceName: "Mac")
        #expect(ScriptedURLProtocol.lastRequest?.url?.path == "/v1/auth/email/verify")
        #expect(ScriptedURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(decoded.accessToken == "access")
        #expect(decoded.refreshToken == "refresh")
        #expect(decoded.user.email == "ana@escola.pt")
        #expect(decoded.user.name == nil)
        #expect(abs(decoded.accessExpiresAt.timeIntervalSince1970 - 1_793_016_000) < 1)

        let plans = """
        {"plans":[{"id":"paid","name":"LearnLayer","monthlyPriceCents":2000,"yearlyPriceCents":null,"currency":"EUR","dailyRequestLimit":150,"monthlyRequestLimit":2000,"monthlyCostLimitUsdMicros":8000000}]}
        """
        ScriptedURLProtocol.responder = { _ in (200, Data(plans.utf8)) }
        let offers = try await client().plans()
        #expect(offers.count == 1)
        #expect(offers[0].monthlyPriceCents == 2_000)
        #expect(offers[0].yearlyPriceCents == nil)

        let checkout = #"{"url":"https://sandbox-buy.paddle.com/checkout/abc","stub":false}"#
        ScriptedURLProtocol.responder = { _ in (200, Data(checkout.utf8)) }
        let link = try await client().checkout(accessToken: "access", interval: "month")
        #expect(ScriptedURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer access")
        #expect(link.stub == false)
        #expect(AIGateway.isCheckoutURL(try #require(link.url)))
    }

    @Test func fractionalDatesAndStubCheckoutAndErrorBody() async throws {
        let me = """
        {"user":{"id":"u1","email":"ana@escola.pt"},"plan":{"id":"free","status":"active","interval":null,"renewsAt":null},"usage":{"dailyRequests":1,"dailyLimit":8,"monthlyRequests":2,"monthlyLimit":40,"monthlyCostUsdMicros":10,"monthlyCostLimitUsdMicros":400000,"resetsDailyAt":"2026-10-27T00:00:00.000Z","resetsMonthlyAt":"2026-11-01T00:00:00Z"}}
        """
        ScriptedURLProtocol.responder = { _ in (200, Data(me.utf8)) }
        let snapshot = try await client().me(accessToken: "access")
        #expect(snapshot.usage.dailyRequests == 1)
        #expect(snapshot.plan.interval == nil)

        ScriptedURLProtocol.responder = { _ in (200, Data(#"{"url":null,"stub":true}"#.utf8)) }
        let stub = try await client().checkout(accessToken: "access", interval: "month")
        #expect(stub.stub)
        #expect(stub.url == nil)

        ScriptedURLProtocol.responder = { _ in (400, Data(#"{"error":{"code":"bad_code","message":"no"}}"#.utf8)) }
        do {
            _ = try await client().verify(email: "ana@escola.pt", code: "000000", deviceName: "Mac")
            Issue.record("expected a backend failure")
        } catch let failure as BackendFailure {
            #expect(failure.status == 400)
            #expect(failure.code == "bad_code")
            #expect(failure.message == "no")
        }
    }
}

@Suite @MainActor
struct AIGatewayTests {
    @Test func siteBaseStaysConfigurable() {
        #expect(AIGateway.siteBase(environment: [:]) == AIGateway.productionSite)
        #expect(AIGateway.siteBase(environment: ["LEARNLAYER_SITE_BASE": "not a url"]) == AIGateway.productionSite)
        let local = AIGateway.sitePage("/checkout", query: ["interval": "month"], environment: ["LEARNLAYER_SITE_BASE": "http://127.0.0.1:8787"])
        #expect(local.absoluteString == "http://127.0.0.1:8787/checkout?interval=month")
        let account = AIGateway.sitePage("/account", environment: ["LEARNLAYER_SITE_BASE": "https://getlearnlayer.com/"])
        #expect(account.absoluteString == "https://getlearnlayer.com/account")
    }

    @Test func baseURLAndEndpoint() {
        #expect(AIGateway.baseURL(environment: [:]) == AIGateway.productionBase)
        #expect(AIGateway.baseURL(environment: ["LEARNLAYER_API_BASE": "not a url"]) == AIGateway.productionBase)
        #expect(AIGateway.baseURL(environment: ["LEARNLAYER_API_BASE": "ftp://files.example"]) == AIGateway.productionBase)
        let local = AIGateway.baseURL(environment: ["LEARNLAYER_API_BASE": "http://127.0.0.1:8787"])
        #expect(local.absoluteString == "http://127.0.0.1:8787")
        #expect(AIGateway.endpoint("/v1/plans", base: local).absoluteString == "http://127.0.0.1:8787/v1/plans")
        let prefixed = URL(string: "https://example.com/api/")!
        #expect(AIGateway.endpoint("/v1/me", base: prefixed).absoluteString == "https://example.com/api/v1/me")
    }

    @Test func releaseBuildsRefuseAPlainHTTPBase() {
        let local = ["LEARNLAYER_API_BASE": "http://127.0.0.1:8787"]
        #expect(AIGateway.baseURL(environment: local, allowInsecure: false) == AIGateway.productionBase)
        #expect(AIGateway.baseURL(environment: local, allowInsecure: true).absoluteString == "http://127.0.0.1:8787")
        let secure = ["LEARNLAYER_API_BASE": "https://staging.example.com"]
        #expect(AIGateway.baseURL(environment: secure, allowInsecure: false).absoluteString == "https://staging.example.com")
        #if !DEBUG
        #expect(!AIGateway.allowsInsecureAPIBase)
        #endif
    }

    @Test func localKeyFlagsWinAndDebugKeepsAnUnattendedKey() {
        let flags = ["-eval", "-evalPapers", "-solve", "-useLocalKey"]
        for flag in flags {
            #expect(AIGateway.prefersLocalKey(arguments: ["LearnLayer", flag], environment: [:], hasLocalKey: true, hasSession: true))
        }
        #expect(AIGateway.prefersLocalKey(
            arguments: ["LearnLayer"],
            environment: ["LEARNLAYER_USE_LOCAL_KEY": "1"],
            hasLocalKey: true,
            hasSession: true
        ))
        #expect(!AIGateway.prefersLocalKey(arguments: ["LearnLayer", "-eval"], environment: [:], hasLocalKey: false, hasSession: false))
        #expect(!AIGateway.prefersLocalKey(arguments: ["LearnLayer"], environment: [:], hasLocalKey: true, hasSession: true))

        let debugDefault = AIGateway.prefersLocalKey(arguments: ["LearnLayer"], environment: [:], hasLocalKey: true, hasSession: false)
        let pointed = AIGateway.prefersLocalKey(
            arguments: ["LearnLayer"],
            environment: ["LEARNLAYER_API_BASE": "http://127.0.0.1:8787"],
            hasLocalKey: true,
            hasSession: false
        )
        #if DEBUG
        #expect(debugDefault)
        #expect(!pointed)
        #else
        #expect(!debugDefault)
        #expect(!pointed)
        #endif
    }

    @Test func debugAsksTheFastModelWithItsKeyEvenWhenPointedAtTheAPI() {
        let pointed = ["LEARNLAYER_API_BASE": "https://learnlayer-api-test.example.workers.dev"]
        let unsignedWithKey = AIGateway.fastModelUsesLocalKey(arguments: ["LearnLayer"], environment: pointed, hasLocalKey: true, hasSession: false)
        let signedWithKey = AIGateway.fastModelUsesLocalKey(arguments: ["LearnLayer"], environment: pointed, hasLocalKey: true, hasSession: true)
        #expect(!AIGateway.fastModelUsesLocalKey(arguments: ["LearnLayer"], environment: pointed, hasLocalKey: false, hasSession: false))
        #expect(!AIGateway.fastModelUsesLocalKey(arguments: ["LearnLayer", "-eval"], environment: [:], hasLocalKey: false, hasSession: true))
        #expect(AIGateway.fastModelUsesLocalKey(arguments: ["LearnLayer", "-useLocalKey"], environment: pointed, hasLocalKey: true, hasSession: true))
        #if DEBUG
        #expect(unsignedWithKey)
        #expect(signedWithKey)
        #else
        #expect(!unsignedWithKey)
        #expect(!signedWithKey)
        #endif
        let local = AIGateway.localTransport(key: "sk-or-test")
        #expect(local.kind == .local)
        #expect(local.bearer == "sk-or-test")
        #expect(local.url.host == "openrouter.ai")
    }

    @Test func checkoutURLsStayOnPaddle() {
        #expect(AIGateway.isCheckoutURL(URL(string: "https://buy.paddle.com/checkout/abc")!))
        #expect(AIGateway.isCheckoutURL(URL(string: "https://sandbox-buy.paddle.com/checkout/abc")!))
        #expect(AIGateway.isCheckoutURL(URL(string: "https://paddle.com/")!))
        #expect(!AIGateway.isCheckoutURL(URL(string: "http://buy.paddle.com/checkout/abc")!))
        #expect(!AIGateway.isCheckoutURL(URL(string: "https://paddle.com.evil.test/checkout")!))
        #expect(!AIGateway.isCheckoutURL(URL(string: "https://notpaddle.com/buy.paddle.com")!))
    }

    @Test func sessionRefreshesInsideTheLastMinute() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(SessionStore.needsRefresh(expiresAt: now.addingTimeInterval(59), now: now))
        #expect(!SessionStore.needsRefresh(expiresAt: now.addingTimeInterval(60), now: now))
        #expect(SessionStore.needsRefresh(expiresAt: now.addingTimeInterval(-1), now: now))
    }

    @Test func quotaAndRateLimitsAreNotRetried() {
        let quota = OpenRouterClient.classifiedFailure(
            status: 402,
            data: Data(#"{"error":{"code":"quota_daily","message":"stop"}}"#.utf8),
            fromGateway: true
        )
        #expect(OpenRouterClient.isQuota(quota))
        #expect(OpenRouterClient.isBlocked(quota))
        #expect(!OpenRouterClient.isTransient(quota))
        if case OpenRouterClient.Failure.gateway(402, "quota_daily", _) = quota {} else {
            Issue.record("expected a gateway failure")
        }

        let monthly = OpenRouterClient.classifiedFailure(
            status: 402,
            data: Data(#"{"error":{"code":"quota_monthly","message":"stop"}}"#.utf8),
            fromGateway: true
        )
        #expect(OpenRouterClient.isQuota(monthly))
        #expect(!OpenRouterClient.isTransient(monthly))

        let rate = OpenRouterClient.classifiedFailure(
            status: 429,
            data: Data(#"{"error":{"code":"rate_limited","message":"slow"}}"#.utf8),
            fromGateway: true
        )
        #expect(OpenRouterClient.isRateLimited(rate))
        #expect(OpenRouterClient.isBlocked(rate))
        #expect(!OpenRouterClient.isTransient(rate))

        let paused = OpenRouterClient.classifiedFailure(
            status: 503,
            data: Data(#"{"error":{"code":"spend_kill","message":"paused"}}"#.utf8),
            fromGateway: true
        )
        #expect(OpenRouterClient.isQuota(paused))
        #expect(!OpenRouterClient.isTransient(paused))

        let upstream = OpenRouterClient.classifiedFailure(
            status: 503,
            data: Data(#"{"error":{"code":"upstream","message":"later"}}"#.utf8),
            fromGateway: true
        )
        #expect(!OpenRouterClient.isQuota(upstream))
        #expect(OpenRouterClient.isTransient(upstream))

        let signedOut = OpenRouterClient.classifiedFailure(
            status: 401,
            data: Data(#"{"error":{"code":"unauthorized","message":"again"}}"#.utf8),
            fromGateway: true
        )
        #expect(OpenRouterClient.isSignedOut(signedOut))
        #expect(!OpenRouterClient.isTransient(signedOut))

        let direct = OpenRouterClient.classifiedFailure(
            status: 402,
            data: Data(#"{"error":{"code":"quota_daily","message":"stop"}}"#.utf8),
            fromGateway: false
        )
        #expect(!OpenRouterClient.isQuota(direct))
        #expect(!OpenRouterClient.isTransient(direct))
    }
}

/// Same suite, so these share the serialized responder with the tests above.
extension BackendClientTests {
    @Test func devicesAndConsentsDecode() async throws {
        ScriptedURLProtocol.responder = { _ in (200, Data(#"{"devices":[{"id":"d1","name":"MacBook","createdAt":"2026-10-01T10:00:00.000Z","lastSeenAt":null,"revoked":false,"current":true}]}"#.utf8)) }
        let devices = try await client().devices(accessToken: "t")
        #expect(devices.first?.current == true)
        #expect(devices.first?.lastSeenAt == nil)
        #expect(ScriptedURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer t")

        ScriptedURLProtocol.responder = { _ in (200, Data(#"{"current":{"terms":"2026-10","privacy":"2026-10"},"upToDate":false,"consents":[]}"#.utf8)) }
        let status = try await client().consents(accessToken: "t")
        #expect(status.upToDate == false)

        ScriptedURLProtocol.responder = { request in
            let body = request.httpBodyStream.map { stream -> Data in
                stream.open(); defer { stream.close() }
                var data = Data(); var buffer = [UInt8](repeating: 0, count: 1024)
                while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: 1024); if n <= 0 { break }; data.append(buffer, count: n) }
                return data
            } ?? request.httpBody ?? Data()
            let sent = try? JSONDecoder().decode(ConsentVersions.self, from: body)
            return sent == ConsentVersions(terms: "2026-10", privacy: "2026-10") ? (200, Data(#"{"ok":true}"#.utf8)) : (400, Data())
        }
        try await client().acceptConsents(ConsentVersions(terms: "2026-10", privacy: "2026-10"), accessToken: "t")
        #expect(ScriptedURLProtocol.lastRequest?.httpMethod == "POST")
    }

    @Test func blobPutReadsAConflict() async throws {
        ScriptedURLProtocol.responder = { _ in (409, Data(#"{"error":{"code":"version_conflict","message":""},"currentVersion":4}"#.utf8)) }
        let result = try await client().putMemoryBlob(id: "memoria-00", expectedVersion: 3, keyVersion: 1, nonce: "n", ciphertext: "c", accessToken: "t")
        #expect(result == .conflict(currentVersion: 4))
        #expect(ScriptedURLProtocol.lastRequest?.url?.path == "/v1/memory/blobs/memoria-00")

        ScriptedURLProtocol.responder = { _ in (200, Data(#"{"ok":true,"version":5}"#.utf8)) }
        #expect(try await client().putMemoryBlob(id: "memoria-00", expectedVersion: 4, keyVersion: 1, nonce: "n", ciphertext: "c", accessToken: "t") == .stored(version: 5))
    }

    @Test func deleteSurfacesTheConfirmError() async {
        ScriptedURLProtocol.responder = { _ in (400, Data(#"{"error":{"code":"confirm_email","message":"Type your email to confirm."}}"#.utf8)) }
        await #expect(throws: BackendFailure(status: 400, code: "confirm_email", message: "Type your email to confirm.")) {
            try await client().deleteAccount(confirmEmail: "x@y.pt", accessToken: "t")
        }
    }
}
