//
//  SettingsView.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The Settings window (⌘,): a sidebar of sections on the left, one page on the right.
struct SettingsView: View {
    @AppStorage("settingsTab") private var stored = SettingsSection.general.rawValue

    private var selection: Binding<SettingsSection> {
        Binding(get: { SettingsSection.resolve(stored) }, set: { stored = $0.rawValue })
    }

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(selection: selection)
            ZStack {
                switch selection.wrappedValue {
                case .general: GeneralSettingsTab()
                case .plan: PlanSettingsTab()
                case .ai: AIUsageSettingsTab()
                case .permissions: PermissionsSettingsTab()
                case .data: DataPrivacySettingsTab()
                }
            }
            .id(selection.wrappedValue)
            .transition(.opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .ignoresSafeArea()
        .background(SettingsWindowChrome())
        .background { sectionShortcuts }
        .frame(minWidth: 760, idealWidth: 860, maxWidth: .infinity, minHeight: 520, idealHeight: 600, maxHeight: .infinity)
    }

    /// ⌘1…⌘5 jump to a section.
    private var sectionShortcuts: some View {
        ZStack {
            ForEach(Array(SettingsSection.allCases.enumerated()), id: \.element) { index, section in
                Button(String(index + 1)) { stored = section.rawValue }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
/// `-settingsShot <general|plan|ai|permissions|data>` opens Settings on that tab, for screenshots.
enum SettingsShotLaunch {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-settingsShot") }
    @MainActor static func runIfRequested() {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-settingsShot"), i + 1 < a.count else { return }
        UserDefaults.standard.set(a[i + 1], forKey: "settingsTab")
    }
}
#endif
