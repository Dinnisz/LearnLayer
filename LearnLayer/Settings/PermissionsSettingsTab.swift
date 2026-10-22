//
//  PermissionsSettingsTab.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Whether Accessibility and Screen Recording are granted, checked once a second
/// while this tab is on screen, and the ⌥-click switch.
struct PermissionsSettingsTab: View {
    @State private var accessibility = AXIsProcessTrusted()
    @State private var screenRecording = CGPreflightScreenCaptureAccess()
    @AppStorage(AppPreferences.anywhereKey) private var anywhereEnabled = true

    var body: some View {
        Form {
            Section {
                PermissionRow(
                    title: "Accessibility", granted: accessibility,
                    purpose: "Lets ⌥-click read the question under the pointer in other apps.",
                    pane: PermissionPane.accessibility
                )
                PermissionRow(
                    title: "Screen Recording", granted: screenRecording,
                    purpose: "Lets “Capture an area” see the part of the screen you choose.",
                    pane: PermissionPane.screenRecording
                )
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text("After you allow one, restart LearnLayer so macOS applies it.")
                    Spacer()
                    Button("Restart") { AppRelaunch.now() }
                }
            }
            Section {
                Toggle("⌥-click in any app", isOn: $anywhereEnabled)
                    .onChange(of: anywhereEnabled) { _, on in AnywhereController.shared.setEnabled(on) }
                Text("When off, LearnLayer doesn’t listen to clicks outside its own windows.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task {
            // Re-read every second while the tab is visible; cancelled when it closes.
            while !Task.isCancelled {
                accessibility = AXIsProcessTrusted()
                screenRecording = CGPreflightScreenCaptureAccess()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

/// The System Settings pages for the two permissions.
enum PermissionPane {
    static let accessibility = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    static let screenRecording = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
}

private struct PermissionRow: View {
    let title: LocalizedStringKey
    let granted: Bool
    let purpose: LocalizedStringKey
    let pane: URL

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: granted ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(granted ? Color.accentColor : .secondary)
                }
                Spacer()
                Text(granted ? "Allowed" : "Not allowed")
                    .foregroundStyle(.secondary)
                Button("Open System Settings") { NSWorkspace.shared.open(pane) }
            }
            Text(purpose)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
