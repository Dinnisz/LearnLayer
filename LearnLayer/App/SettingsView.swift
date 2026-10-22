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

/// DEBUG-only launch arguments that force a state for screenshots without touching the
/// Keychain or macOS privacy settings. In Release every answer is the real one.
enum SettingsDebugStates {
    #if DEBUG
    private static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }
    /// `-settingsForceNoKey`: the AI tab shows the no-key state (and "Add Key…").
    static var forcesNoKey: Bool { has("-settingsForceNoKey") }
    /// `-settingsForceAddingKey`: with no key, the field is already revealed.
    static var forcesAddingKey: Bool { has("-settingsForceAddingKey") }
    /// `-settingsForcePermissionsDenied`: both permissions read "Not allowed".
    static var forcesPermissionsDenied: Bool { has("-settingsForcePermissionsDenied") }
    #else
    static var forcesNoKey: Bool { false }
    static var forcesAddingKey: Bool { false }
    static var forcesPermissionsDenied: Bool { false }
    #endif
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
