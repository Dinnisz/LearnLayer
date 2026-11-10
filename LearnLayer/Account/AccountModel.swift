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
    /// Set when the server has newer terms or privacy versions than this account accepted.
    var pendingConsent: ConsentVersions?
    private(set) var devices: [RemoteDevice] = []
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
            SessionStore.rememberUserID(me.user.id)
            if let status = try? await client.consents(accessToken: token) {
                pendingConsent = Self.consentToAsk(status)
            }
            let stored: ModelRouting.Plan = me.plan.id == "free" ? .free : .paid
            UserDefaults.standard.set(stored.rawValue, forKey: ModelRouting.planKey)
            if let nearest = me.usage.nearestWindow(), nearest.used >= nearest.limit {
                let when = nearest.resetsAt.formatted(date: .abbreviated, time: .shortened)
                switch nearest.name {
                case "day":
                    banner = String(localized: "You’ve used today’s credits. They reset \(when).")
                case "week":
                    banner = String(localized: "You’ve used this week’s credits. They reset \(when).")
                default:
                    banner = String(localized: "You’ve used this month’s credits. They reset \(when).")
                }
            } else if me.usage.monthlyRequests >= me.usage.monthlyLimit || me.usage.dailyRequests >= me.usage.dailyLimit {
                banner = String(localized: "You’ve used this month’s credits.")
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
        devices = []
        pendingConsent = nil
        UserDefaults.standard.removeObject(forKey: ModelRouting.planKey)
    }

    // MARK: Consents, devices, export, delete

    static func consentToAsk(_ status: ConsentStatus) -> ConsentVersions? {
        status.upToDate ? nil : status.current
    }

    /// Records the versions shown in the sheet. A 409 means they changed meanwhile; ask again.
    func acceptConsent() async -> Bool {
        guard let versions = pendingConsent, let token = await SessionCoordinator.shared.accessToken(force: false) else { return false }
        do {
            try await client.acceptConsents(versions, accessToken: token)
            pendingConsent = nil
            return true
        } catch let failure as BackendFailure where failure.code == "stale_version" {
            if let status = try? await client.consents(accessToken: token) { pendingConsent = Self.consentToAsk(status) }
            return false
        } catch {
            banner = String(localized: "Couldn’t reach LearnLayer. Try again.")
            return false
        }
    }

    /// Without the current terms the account can't be used, so declining signs out.
    func declineConsent() async {
        pendingConsent = nil
        await signOut()
    }

    func loadDevices() async {
        guard isSignedIn, let token = await SessionCoordinator.shared.accessToken(force: false) else {
            devices = []
            return
        }
        if let list = try? await client.devices(accessToken: token) {
            devices = list.filter { !$0.revoked }.sorted { ($0.current ? 0 : 1, $0.name) < ($1.current ? 0 : 1, $1.name) }
        }
    }

    func revoke(_ device: RemoteDevice) async {
        guard let token = await SessionCoordinator.shared.accessToken(force: false) else { return }
        do {
            try await client.revokeDevice(device.id, accessToken: token)
            await loadDevices()
        } catch {
            banner = String(localized: "Couldn’t remove that device. Try again.")
        }
    }

    func exportData() async -> Data? {
        guard let token = await SessionCoordinator.shared.accessToken(force: false) else { return nil }
        return try? await client.exportAccount(accessToken: token)
    }

    enum DeleteResult: Equatable { case deleted, wrongEmail, billing, failed }

    /// Deletes the account on the server, then forgets the session and the sync keys here.
    func deleteAccount(confirmEmail: String) async -> DeleteResult {
        guard let token = await SessionCoordinator.shared.accessToken(force: false) else { return .failed }
        let userID = SessionStore.load()?.user.id ?? ""
        do {
            try await client.deleteAccount(confirmEmail: confirmEmail.trimmingCharacters(in: .whitespacesAndNewlines), accessToken: token)
        } catch let failure as BackendFailure where failure.code == "confirm_email" {
            return .wrongEmail
        } catch let failure as BackendFailure where failure.code == "cancel_failed" {
            return .billing
        } catch {
            return .failed
        }
        if !userID.isEmpty { BrainSyncController.shared.forget(userID: userID) }
        SessionStore.clear()
        snapshot = nil
        devices = []
        pendingConsent = nil
        UserDefaults.standard.removeObject(forKey: ModelRouting.planKey)
        return .deleted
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
        await upgrade(plan: "plus")
    }

    /// `plan` is "plus" or "pro". Moving from Plus to Pro goes through the Paddle portal on the account page.
    func upgrade(plan: String) async {
        NSWorkspace.shared.open(AIGateway.sitePage("/checkout", query: ["plan": plan, "interval": "year"]))
    }
}

/// Defaults kept in step with `loadConfig` in the API. The live numbers come from `/v1/plans`.
enum PlanDefaults {
    /// "paid" is Plus. Pro has its own numbers. 1 credit = $0.01 API cost.
    static let paidMonthlyCents = 2_000
    static let yearlyPriceCents: Int? = 19_200
    static let freeDailyCredits = 10
    static let freeMonthlyCredits = 30
    static let paidDailyCredits = 120
    static let paidWeeklyCredits = 250
    static let paidMonthlyCredits = 700
    static let proMonthlyCents = 5_000
    static let proYearlyCents = 48_000
    static let proDailyCredits = 280
    static let proWeeklyCredits = 560
    static let proMonthlyCredits = 1_600
    // Legacy names kept so older call sites compile during the cutover.
    static let freeDailyRequests = freeDailyCredits
    static let freeMonthlyRequests = freeMonthlyCredits
    static let paidDailyRequests = paidDailyCredits
    static let paidMonthlyRequests = paidMonthlyCredits
    static let proDailyRequests = proDailyCredits
    static let proMonthlyRequests = proMonthlyCredits
}
