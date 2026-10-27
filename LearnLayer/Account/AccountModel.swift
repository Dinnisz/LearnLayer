//
//  AccountModel.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The signed-in student, the plans the server published, and the Paddle checkout.
@MainActor @Observable
final class AccountModel {
    static let shared = AccountModel()

    private(set) var snapshot: AccountSnapshot?
    private(set) var plans: [PlanOffer] = []
    var isPresentingSignIn = false
    var banner: String?
    private let client = BackendClient.live

    var isSignedIn: Bool { SessionStore.hasRefreshToken }

    var email: String {
        if let email = snapshot?.user.email, !email.isEmpty { return email }
        return UserDefaults.standard.string(forKey: "learnLayerAccountEmail") ?? ""
    }

    func refresh() async {
        if let fetched = try? await client.plans(), !fetched.isEmpty { plans = fetched }
        guard isSignedIn else {
            snapshot = nil
            return
        }
        guard let token = await SessionCoordinator.shared.accessToken(force: false) else {
            snapshot = nil
            return
        }
        do {
            let me = try await client.me(accessToken: token)
            snapshot = me
            let stored: ModelRouting.Plan = me.plan.id == "paid" ? .paid : .free
            UserDefaults.standard.set(stored.rawValue, forKey: ModelRouting.planKey)
            if me.usage.monthlyRequests >= me.usage.monthlyLimit || me.usage.dailyRequests >= me.usage.dailyLimit {
                banner = String(localized: "You’ve used this month’s allowance.")
            } else {
                banner = nil
            }
        } catch {
            banner = String(localized: "Couldn’t reach LearnLayer. Try again.")
        }
    }

    func signOut() async {
        if let session = SessionStore.load() {
            try? await client.logout(accessToken: session.accessToken, refreshToken: session.refreshToken)
        }
        SessionStore.clear()
        snapshot = nil
        UserDefaults.standard.removeObject(forKey: ModelRouting.planKey)
    }

    /// Opens the website, which is where the account is created. The callback comes back as a URL.
    func beginBrowserSignIn() {
        let verifier = AppLogin.randomToken()
        let state = AppLogin.randomToken()
        guard SessionStore.saveHandoff(verifier: verifier, state: state) else {
            banner = String(localized: "Couldn’t finish signing in.")
            return
        }
        NSWorkspace.shared.open(AppLogin.loginURL(site: AIGateway.siteBase(), verifier: verifier, state: state))
    }

    func completeBrowserSignIn(_ url: URL) async {
        guard let callback = AppLogin.parseCallback(url) else { return }
        guard let pending = SessionStore.loadHandoff(), pending.state == callback.state else {
            SessionStore.clearHandoff()
            banner = String(localized: "That sign-in link didn’t match this Mac.")
            return
        }
        SessionStore.clearHandoff()
        do {
            let name = ProcessInfo.processInfo.hostName
            let tokens = try await client.exchangeAppCode(code: callback.code, codeVerifier: pending.verifier, deviceName: name)
            SessionStore.save(tokens)
            await refresh()
        } catch {
            banner = String(localized: "Couldn’t finish signing in.")
        }
    }

    func openAccountSite() {
        NSWorkspace.shared.open(AIGateway.sitePage("/account"))
    }

    /// Checkout happens on the site, after the browser session exists. The app does not open Paddle itself.
    func upgradeMonthly() async {
        NSWorkspace.shared.open(AIGateway.sitePage("/checkout", query: ["interval": "month"]))
    }
}

/// Defaults kept in step with `loadConfig` in the API. The live numbers come from `/v1/plans`.
enum PlanDefaults {
    static let paidMonthlyCents = 2_000
    static let yearlyPriceCents: Int? = nil
    static let freeDailyRequests = 8
    static let freeMonthlyRequests = 40
    static let paidDailyRequests = 150
    static let paidMonthlyRequests = 2_000
}
