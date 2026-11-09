//
//  PlanSettingsTab.swift
//  LearnLayer
//

import SwiftUI

/// The plan the server enforces. Upgrade opens the website checkout, which asks you to sign in there.
struct PlanSettingsTab: View {
    @Bindable private var account = AccountModel.shared
    @State private var billYearly = true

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
                HStack {
                    Text("Plans")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Picker("Billing", selection: $billYearly) {
                        Text("Yearly").tag(true)
                        Text("Monthly").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 200)
                }
                .padding(.leading, 4)
                HStack(alignment: .top, spacing: 12) {
                    PlanCard(
                        name: "Free",
                        price: price(0),
                        period: nil,
                        priceNote: nil,
                        perkCredits: freeOffer?.monthlyCreditLimit ?? PlanDefaults.freeMonthlyCredits,
                        isCurrent: currentID == "free"
                    ) {}
                    PlanCard(
                        name: "Plus",
                        price: displayPrice(plusOffer, fallbackMonth: PlanDefaults.paidMonthlyCents, fallbackYear: PlanDefaults.yearlyPriceCents),
                        period: billYearly ? "/ month" : "/ month",
                        priceNote: priceNote(plusOffer, fallbackMonth: PlanDefaults.paidMonthlyCents, fallbackYear: PlanDefaults.yearlyPriceCents),
                        perkCredits: plusOffer?.monthlyCreditLimit ?? PlanDefaults.paidMonthlyCredits,
                        isCurrent: currentID == "plus",
                        isProminent: currentID == "free"
                    ) { Task { await account.upgrade(plan: "plus") } }
                    PlanCard(
                        name: "Pro",
                        price: displayPrice(proOffer, fallbackMonth: PlanDefaults.proMonthlyCents, fallbackYear: PlanDefaults.proYearlyCents),
                        period: "/ month",
                        priceNote: priceNote(proOffer, fallbackMonth: PlanDefaults.proMonthlyCents, fallbackYear: PlanDefaults.proYearlyCents),
                        perkCredits: proOffer?.monthlyCreditLimit ?? PlanDefaults.proMonthlyCredits,
                        isCurrent: currentID == "pro",
                        isProminent: currentID != "pro"
                    ) {
                        if currentID == "plus" { account.openAccountSite() } else { Task { await account.upgrade(plan: "pro") } }
                    }
                }
            }
            SettingsGroup(header: "Account", footer: taxFooter) {
                accountRow
            }
        }
        .task { await account.refresh() }
    }

    private var taxFooter: LocalizedStringKey {
        if (plusOffer?.taxIncluded ?? true) || currencyCode == "EUR" {
            return "Billed by Paddle. VAT included."
        }
        return "Billed by Paddle. Tax not included."
    }

    private var freeOffer: PlanOffer? { account.plans.first { $0.id == "free" } }
    private var plusOffer: PlanOffer? { account.plans.first { $0.id == "plus" || $0.id == "paid" } }
    private var proOffer: PlanOffer? { account.plans.first { $0.id == "pro" } }
    private var currencyCode: String { plusOffer?.currency ?? "EUR" }

    /// "free", "plus" or "pro". An older server's "paid" is Plus.
    private var currentID: String {
        let id = account.snapshot?.plan.id ?? "free"
        return id == "paid" ? "plus" : id
    }

    private var currentPlan: some View {
        let usage = account.snapshot?.usage
        let nearest = usage?.nearestWindow()
        let usedCredits = nearest.map { AccountUsage.credits(fromMicros: $0.used) }
            ?? AccountUsage.credits(fromMicros: usage?.monthlyCostUsdMicros ?? 0)
        let limitCredits = nearest.map { AccountUsage.credits(fromMicros: $0.limit) }
            ?? (freeOffer?.monthlyCreditLimit ?? PlanDefaults.freeMonthlyCredits)
        let windowLabel: LocalizedStringKey = {
            switch nearest?.name {
            case "day": return "today"
            case "week": return "this week"
            default: return "this month"
            }
        }()
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(currentID == "pro" ? "Pro" : currentID == "plus" ? "Plus" : "Free")
                        .font(.system(size: 15, weight: .semibold))
                    Text("\(limitCredits) credits a month.")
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
                        Text("\(usedCredits) of \(limitCredits) credits used \(windowLabel)")
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                        Spacer()
                        if let resets = nearest?.resetsAt ?? usage?.resetsMonthlyAt {
                            Text("Resets \(resets.formatted(date: .abbreviated, time: .shortened))")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    SettingsProgressBar(fraction: limitCredits == 0 ? 0 : Double(usedCredits) / Double(limitCredits))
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

    private func displayPrice(_ offer: PlanOffer?, fallbackMonth: Int, fallbackYear: Int?) -> String {
        let month = offer?.monthlyPriceCents ?? fallbackMonth
        let year = offer?.yearlyPriceCents ?? fallbackYear
        if billYearly, let year, year > 0 {
            return price(Int((Double(year) / 12.0).rounded()))
        }
        return price(month)
    }

    private func priceNote(_ offer: PlanOffer?, fallbackMonth: Int, fallbackYear: Int?) -> String? {
        let year = offer?.yearlyPriceCents ?? fallbackYear
        let taxIncluded = offer?.taxIncluded ?? (currencyCode == "EUR")
        let tax = taxIncluded
            ? String(localized: "VAT included")
            : String(localized: "Tax not included")
        if billYearly, let year, year > 0 {
            let yearly = price(year)
            return String(localized: "Billed yearly (\(yearly)/yr) · \(tax)")
        }
        return tax
    }

    private func price(_ cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.currency(code: currencyCode))
    }
}

private struct PlanCard: View {
    let name: LocalizedStringKey
    let price: String
    let period: LocalizedStringKey?
    let priceNote: String?
    let perkCredits: Int
    var isCurrent = false
    var isProminent = false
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
                if let priceNote {
                    Text(priceNote)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("\(perkCredits) credits a month.")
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
                } else {
                    Color.clear.frame(height: 26)
                }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity)
    }
}
