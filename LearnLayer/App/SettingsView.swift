//
//  SettingsView.swift
//  LearnLayer
//

import SwiftUI

/// The Settings window (⌘,): one tab per kind of choice.
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsTab()
                .tabItem { Label("General", systemImage: "gearshape") }
            PermissionsSettingsTab()
                .tabItem { Label("Permissions", systemImage: "hand.raised") }
            AIUsageSettingsTab()
                .tabItem { Label("AI & Usage", systemImage: "sparkles") }
            DataPrivacySettingsTab()
                .tabItem { Label("Data & Privacy", systemImage: "lock.shield") }
        }
        .frame(width: 520, height: 440)
    }
}
