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
        SettingsPage(title: "Permissions", subtitle: "What macOS has to allow for ⌥-click and screen capture.") {
            SettingsGroup {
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
                SettingsRow(title: "After you allow one, restart LearnLayer so macOS applies it.", titleWeight: .regular) {
                    Button("Restart") { AppRelaunch.now() }
                        .buttonStyle(.settings)
                }
            }
            SettingsGroup(header: "Anywhere") {
                SettingsToggleRow(
                    title: "⌥-click in any app",
                    detail: "When off, LearnLayer doesn’t listen to clicks outside its own windows.",
                    isOn: $anywhereEnabled
                )
                .onChange(of: anywhereEnabled) { _, on in AnywhereController.shared.setEnabled(on) }
            }
        }
        .task {
            // Re-read every second while the page is visible; cancelled when it closes.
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
        SettingsRow(title: title, detail: purpose) {
            HStack(spacing: 12) {
                Label {
                    Text(granted ? "Allowed" : "Not allowed")
                } icon: {
                    Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                }
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(granted ? Color.accentColor : .secondary)
                Button("Open System Settings") { NSWorkspace.shared.open(pane) }
                    .buttonStyle(.settings)
            }
        }
    }
}
