//
//  AccountPane.swift
//  LearnLayer
//

import SwiftUI

/// Account: email-code sign-in against the LearnLayer API, plus the data that stays on this Mac.
struct AccountPane: View {
    @Bindable private var account = AccountModel.shared

    var body: some View {
        SettingsPage(title: "Account", subtitle: "Who is using LearnLayer on this Mac.", showsPreviewBadge: false) {
            SettingsGroup(header: "Profile") {
                HStack(spacing: 14) {
                    Image(systemName: "person.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor, in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("This Mac")
                            .font(.system(size: 15, weight: .semibold))
                        Text("Everything you study stays on this Mac.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(SettingsMetrics.rowHorizontal)
            }
            SettingsGroup(header: "Sign in", footer: "Signing in will keep your plan and your topics on every Mac.") {
                if account.isSignedIn {
                    SettingsRow(title: "Signed in", detail: account.email.isEmpty ? nil : LocalizedStringKey(account.email), systemImage: "person.crop.circle") {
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
            if account.isSignedIn {
                AccountDevicesGroup()
                AccountDataGroup()
            }
            SettingsGroup(header: "Your data") {
                SettingsRow(title: "Delete local data", detail: "Remove what LearnLayer saved on this Mac.", systemImage: "trash") {
                    Button("Open Data & Privacy") { HomeNavigator.shared.select(.data) }
                        .buttonStyle(.settings)
                }
            }
        }
        .task { await account.refresh() }
    }
}
