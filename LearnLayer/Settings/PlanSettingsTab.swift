//
//  PlanSettingsTab.swift
//  LearnLayer
//

import SwiftUI

/// Plan and usage. A preview only: sample numbers, no account, no payments, no network.
/// Every button says "Coming soon".
struct PlanSettingsTab: View {
    /// Sample data. Nothing here is read from anywhere.
    enum Sample {
        static let used = 12
        static let allowance = 20
    }

    @State private var isShowingSoon = false

    var body: some View {
        SettingsPage(title: "Plan & usage", subtitle: "Your plan, what you’ve used and what’s next.", showsPreviewBadge: true) {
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
                    PlanCard(name: "Free", price: "€0", period: nil, perk: "20 explanations per month", isCurrent: true) {}
                    PlanCard(name: "Monthly", price: "€7.99", period: "/ month", perk: "200 explanations per month") { isShowingSoon = true }
                    PlanCard(name: "Yearly", price: "€59", period: "/ year", perk: "200 explanations per month", saving: "Save 38%", isProminent: true) { isShowingSoon = true }
                }
            }
            SettingsGroup(header: "Account") {
                SettingsRow(title: "Not signed in", detail: "Sign in to keep your plan on every Mac.", systemImage: "person.crop.circle") {
                    Button("Sign in") {}
                        .buttonStyle(.settings)
                        .disabled(true)
                }
            }
        }
        .alert("Coming soon", isPresented: $isShowingSoon) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Plans and payments aren’t available yet. Nothing on this page is connected.")
        }
    }

    private var currentPlan: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Free").font(.system(size: 15, weight: .semibold))
                    Text("20 explanations per month")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Buy credits") { isShowingSoon = true }
                    .buttonStyle(.settings)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("\(Sample.used) of \(Sample.allowance) explanations used")
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                    Spacer()
                    Text("Renews on November 1")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                SettingsProgressBar(fraction: Double(Sample.used) / Double(Sample.allowance))
            }
        }
        .padding(SettingsMetrics.rowHorizontal)
    }
}

private struct PlanCard: View {
    let name: LocalizedStringKey
    let price: LocalizedStringKey
    let period: LocalizedStringKey?
    let perk: LocalizedStringKey
    var saving: LocalizedStringKey?
    var isCurrent = false
    var isProminent = false
    let action: () -> Void

    var body: some View {
        SettingsSurface(highlighted: isCurrent) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(name).font(.system(size: 13, weight: .semibold))
                    Spacer(minLength: 4)
                    if let saving { SettingsBadge(saving, filled: true) }
                }
                .frame(height: 20)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(price)
                        .font(.system(size: 26, weight: .semibold))
                        .tracking(-0.5)
                        .monospacedDigit()
                    if let period {
                        Text(period).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                Text(perk)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 32, alignment: .topLeading)
                if isCurrent {
                    Button("Current plan", action: action)
                        .buttonStyle(SettingsButtonStyle(fillsWidth: true))
                        .disabled(true)
                } else {
                    Button("Upgrade", action: action)
                        .buttonStyle(SettingsButtonStyle(kind: isProminent ? .prominent : .secondary, fillsWidth: true))
                }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity)
    }
}
