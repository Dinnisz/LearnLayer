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

    func upgradeMonthly() async {
        guard let token = await SessionCoordinator.shared.accessToken(force: false) else {
            isPresentingSignIn = true
            return
        }
        do {
            let link = try await client.checkout(accessToken: token, interval: "month")
            guard !link.stub, let url = link.url, AIGateway.isCheckoutURL(url) else {
                banner = String(localized: "Paddle isn’t configured yet.")
                return
            }
            NSWorkspace.shared.open(url)
        } catch let failure as BackendFailure where failure.code == "unauthorized" {
            isPresentingSignIn = true
        } catch {
            banner = String(localized: "Couldn’t reach LearnLayer. Try again.")
        }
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
