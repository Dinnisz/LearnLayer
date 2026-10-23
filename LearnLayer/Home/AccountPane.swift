//
//  AccountPane.swift
//  LearnLayer
//

import SwiftUI

/// Account: a local placeholder. There is no sign-in backend yet, so nothing here is connected.
struct AccountPane: View {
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
                SettingsRow(title: "Not signed in", detail: "Accounts aren’t available yet.", systemImage: "person.crop.circle") {
                    HStack(spacing: 10) {
                        SettingsBadge("Coming soon")
                        Button("Sign in") {}
                            .buttonStyle(.settings)
                            .disabled(true)
                    }
                }
            }
            SettingsGroup(header: "Your data") {
                SettingsRow(title: "Delete local data", detail: "Remove what LearnLayer saved on this Mac.", systemImage: "trash") {
                    Button("Open Data & Privacy") { HomeNavigator.shared.select(.data) }
                        .buttonStyle(.settings)
                }
            }
        }
    }
}
