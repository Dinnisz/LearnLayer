//
//  SettingsView.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The Settings window (⌘,): one tab per kind of choice.
struct SettingsView: View {
    @AppStorage("settingsTab") private var tab = "general"

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettingsTab()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag("general")
            PermissionsSettingsTab()
                .tabItem { Label("Permissions", systemImage: "hand.raised") }
                .tag("permissions")
            AIUsageSettingsTab()
                .tabItem { Label("AI & Usage", systemImage: "sparkles") }
                .tag("ai")
            DataPrivacySettingsTab()
                .tabItem { Label("Data & Privacy", systemImage: "lock.shield") }
                .tag("data")
        }
        .frame(width: 560, height: 420)
    }
}

#if DEBUG
/// `-settingsShot <general|permissions|ai|data>` opens Settings on that tab, for screenshots.
enum SettingsShotLaunch {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-settingsShot") }
    @MainActor static func runIfRequested() {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-settingsShot"), i + 1 < a.count else { return }
        UserDefaults.standard.set(a[i + 1], forKey: "settingsTab")
    }
}
#endif
