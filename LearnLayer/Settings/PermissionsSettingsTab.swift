//
//  PermissionsSettingsTab.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Whether Accessibility and Screen Recording are granted, checked once a second
/// while this tab is on screen, and the ⌥-click switch.
struct PermissionsSettingsTab: View {
    @State private var accessibility = Self.accessibilityGranted
    @State private var screenRecording = Self.screenRecordingGranted
    @AppStorage(AppPreferences.anywhereKey) private var anywhereEnabled = true

    private static var accessibilityGranted: Bool {
        !SettingsDebugStates.forcesPermissionsDenied && AXIsProcessTrusted()
    }
    private static var screenRecordingGranted: Bool {
        !SettingsDebugStates.forcesPermissionsDenied && CGPreflightScreenCaptureAccess()
    }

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
                LabeledContent {
                    Button("Restart") { AppRelaunch.now() }
                        .controlSize(.small)
                } label: {
                    Text("After you allow one, restart LearnLayer so macOS applies it.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle("⌥-click in any app", isOn: $anywhereEnabled)
                    .onChange(of: anywhereEnabled) { _, on in AnywhereController.shared.setEnabled(on) }
            } footer: {
                SettingsFooter("When off, LearnLayer doesn’t listen to clicks outside its own windows.")
            }
        }
        .formStyle(.grouped)
        .task {
            // Re-read every second while the tab is visible; cancelled when it closes.
            while !Task.isCancelled {
                accessibility = Self.accessibilityGranted
                screenRecording = Self.screenRecordingGranted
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
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(purpose)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Label {
                    Text(granted ? "Allowed" : "Not allowed")
                } icon: {
                    Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                }
                .font(.callout)
                .foregroundStyle(granted ? Color.accentColor : .secondary)
                Button("Open System Settings") { NSWorkspace.shared.open(pane) }
                    .controlSize(.small)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
