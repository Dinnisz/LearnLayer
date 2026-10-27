//
//  PlanSettingsTab.swift
//  LearnLayer
//

import SwiftUI

/// The plan the server enforces. Upgrade opens the website checkout, which asks you to sign in there.
struct PlanSettingsTab: View {
    @Bindable private var account = AccountModel.shared

    var body: some View {
        SettingsPage(title: "Plan & usage", subtitle: "Your plan, what you’ve used and what’s next.") {
            if let banner = account.banner {
                Text(banner)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            SettingsGroup(header: "Your plan") {
                currentPlan
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Plans")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
                HStack(alignment: .top, spacing: 12) {
                    PlanCard(
                        name: "Free", price: price(freeOffer?.monthlyPriceCents ?? 0), period: nil,
                        perk: "A daily limit and %lld explanations a month.", perkCount: freeOffer?.monthlyRequestLimit ?? PlanDefaults.freeMonthlyRequests,
                        isCurrent: currentID == "free"
                    ) {}
                    PlanCard(
                        name: "Plus", price: price(plusOffer?.monthlyPriceCents ?? PlanDefaults.paidMonthlyCents), period: "/ month",
                        perk: "Higher limits for every day you study.", perkCount: plusOffer?.monthlyRequestLimit ?? PlanDefaults.paidMonthlyRequests,
                        isCurrent: currentID == "plus", isProminent: currentID == "free"
                    ) { Task { await account.upgrade(plan: "plus") } }
                    PlanCard(
                        name: "Pro", price: price(proOffer?.monthlyPriceCents ?? PlanDefaults.proMonthlyCents), period: "/ month",
                        perk: "Higher limits for every day you study.", perkCount: proOffer?.monthlyRequestLimit ?? PlanDefaults.proMonthlyRequests,
                        isCurrent: currentID == "pro", isProminent: currentID != "pro"
                    ) {
                        // Plus to Pro is a plan change on the existing subscription, done in the Paddle portal.
                        if currentID == "plus" { account.openAccountSite() } else { Task { await account.upgrade(plan: "pro") } }
                    }
                }
            }
            SettingsGroup(header: "Account", footer: "Billed by Paddle. Tax is included.") {
                accountRow
            }
        }
        .task { await account.refresh() }
    }

    private var freeOffer: PlanOffer? { account.plans.first { $0.id == "free" } }
    private var plusOffer: PlanOffer? { account.plans.first { $0.id == "plus" || $0.id == "paid" } }
    private var proOffer: PlanOffer? { account.plans.first { $0.id == "pro" } }
    /// "free", "plus" or "pro". An older server's "paid" is Plus.
    private var currentID: String {
        let id = account.snapshot?.plan.id ?? "free"
        return id == "paid" ? "plus" : id
    }

    private var currentPlan: some View {
        let usage = account.snapshot?.usage
        let used = usage?.monthlyRequests ?? 0
        let allowance = usage?.monthlyLimit ?? freeOffer?.monthlyRequestLimit ?? PlanDefaults.freeMonthlyRequests
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(currentID == "pro" ? "Pro" : currentID == "plus" ? "Plus" : "Free").font(.system(size: 15, weight: .semibold))
                    Text("A daily limit and \(allowance) explanations a month.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if currentID == "free" {
                    Button("Upgrade") { Task { await account.upgradeMonthly() } }
                        .buttonStyle(.settings)
                }
            }
            if account.isSignedIn {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("\(used) of \(allowance) explanations used")
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                        Spacer()
                        if let renews = usage?.resetsMonthlyAt {
                            Text(renews, format: .dateTime.month(.wide).day())
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    SettingsProgressBar(fraction: allowance == 0 ? 0 : Double(used) / Double(allowance))
                }
            }
        }
        .padding(SettingsMetrics.rowHorizontal)
    }

    @ViewBuilder private var accountRow: some View {
        if account.isSignedIn {
            SettingsRow(title: "Signed in", detail: LocalizedStringKey(account.email), systemImage: "person.crop.circle") {
                HStack(spacing: 8) {
                    Button("Manage subscription") { account.openAccountSite() }
                        .buttonStyle(.settings)
                    Button("Sign out") { Task { await account.signOut() } }
                        .buttonStyle(.settings)
                }
            }
        } else {
            SettingsRow(title: "Not signed in", detail: "Sign in to keep your plan on every Mac.", systemImage: "person.crop.circle") {
                HStack(spacing: 8) {
                    Button("Sign in or create an account") { account.beginBrowserSignIn() }
                        .buttonStyle(.settings)
                    Button("Use an email code") { account.isPresentingSignIn = true }
                        .buttonStyle(.settings)
                }
            }
        }
    }

    private func price(_ cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.currency(code: "EUR"))
    }
}

private struct PlanCard: View {
    let name: LocalizedStringKey
    let price: String
    let period: LocalizedStringKey?
    let perk: LocalizedStringKey
    var perkCount: Int?
    var isCurrent = false
    var isProminent = false
    var isAnnounced = false
    let action: () -> Void

    var body: some View {
        SettingsSurface(highlighted: isCurrent) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(name).font(.system(size: 13, weight: .semibold))
                    Spacer(minLength: 4)
                }
                .frame(height: 20)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(LocalizedStringKey(price))
                        .font(.system(size: price.count > 8 ? 16 : 26, weight: .semibold))
                        .tracking(-0.5)
                        .monospacedDigit()
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if let period {
                        Text(period).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                perkText
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 32, alignment: .topLeading)
                if isCurrent {
                    Button("Current plan", action: action)
                        .buttonStyle(SettingsButtonStyle(fillsWidth: true))
                        .disabled(true)
                } else if isProminent {
                    Button("Upgrade", action: action)
                        .buttonStyle(SettingsButtonStyle(kind: .prominent, fillsWidth: true))
                } else if isAnnounced {
                    Button("Not yet", action: action)
                        .buttonStyle(SettingsButtonStyle(fillsWidth: true))
                        .disabled(true)
                } else {
                    Color.clear.frame(height: 26)
                }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var perkText: some View {
        if let perkCount {
            Text("A daily limit and \(perkCount) explanations a month.")
        } else {
            Text(perk)
        }
    }
}
