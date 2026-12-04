//
//  AppLoginTests.swift
//  LearnLayer
//

import Foundation
import Testing
@testable import LearnLayer

@Suite struct AppLoginTests {
    @Test func challengeMatchesTheRFC7636Vector() {
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        #expect(AppLogin.codeChallenge(for: verifier) == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func loginURLCarriesTheChallengeAndTheAppCallback() {
        let site = URL(string: "https://getlearnlayer.com")!
        let url = AppLogin.loginURL(site: site, verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", state: "app-state-value-1")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.path == "/login")
        #expect(items.first { $0.name == "code_challenge" }?.value == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        #expect(items.first { $0.name == "state" }?.value == "app-state-value-1")
        #expect(items.first { $0.name == "redirect_uri" }?.value == "learnlayer://auth/callback")
    }

    @Test func callbackKeepsTheOneTimeCode() {
        let url = URL(string: "learnlayer://auth/callback?code=one-time&state=app-state-value-1")!
        #expect(AppLogin.isAuthCallback(url))
        let parsed = AppLogin.parseCallback(url)
        #expect(parsed?.code == "one-time")
        #expect(parsed?.state == "app-state-value-1")
        #expect(AppLogin.parseCallback(URL(string: "learnlayer://auth/callback?state=only")!) == nil)
        #expect(!AppLogin.isAuthCallback(URL(string: "learnlayer://account")!))
    }

    @Test func billingSuccessOpensThePlanPage() {
        #expect(AppLogin.isBillingSuccess(URL(string: "learnlayer://billing/success")!))
        #expect(!AppLogin.isBillingSuccess(URL(string: "learnlayer://billing/other")!))
        #expect(!AppLogin.isBillingSuccess(URL(string: "https://getlearnlayer.com/checkout/success")!))
    }
}
