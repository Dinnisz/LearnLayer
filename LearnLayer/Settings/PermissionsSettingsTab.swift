//
//  PermissionsSettingsTab.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The five permissions, read from the shared `PermissionMonitor` while this tab is on screen,
/// and the ⌥-click switch.
struct PermissionsSettingsTab: View {
    @State private var monitor = PermissionMonitor.shared
    @AppStorage(AppPreferences.anywhereKey) private var anywhereEnabled = true

    var body: some View {
        SettingsPage(title: "Permissions", subtitle: "What macOS has to allow for ⌥-click, screen capture and talking.") {
            SettingsGroup {
                PermissionRow(
                    title: "Accessibility", kind: .accessibility, monitor: monitor,
                    purpose: "Lets ⌥-click read the question under the pointer in other apps."
                )
                PermissionRow(
                    title: "Screen Recording", kind: .screenRecording, monitor: monitor,
                    purpose: "Lets “Capture an area” see the part of the screen you choose."
                )
                PermissionRow(
                    title: "Microphone", kind: .microphone, monitor: monitor,
                    purpose: "Lets you talk to the tutor instead of typing."
                )
                PermissionRow(
                    title: "Speech Recognition", kind: .speech, monitor: monitor,
                    purpose: "Turns what you say into text on this Mac."
                )
                PermissionRow(
                    title: "Input Monitoring", kind: .inputMonitoring, monitor: monitor,
                    purpose: "Lets the talk key (Control + Option) work while you are in other apps."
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
        // The shared monitor polls while this page is visible.
        .onAppear { monitor.acquire() }
        .onDisappear { monitor.release() }
    }
}

private struct PermissionRow: View {
    let title: LocalizedStringKey
    let kind: PermissionKind
    let monitor: PermissionMonitor
    let purpose: LocalizedStringKey

    private var status: PermissionStatus { monitor.status(of: kind) }

    var body: some View {
        SettingsRow(title: title, detail: purpose) {
            HStack(spacing: 12) {
                Label {
                    switch status {
                    case .granted: Text("Allowed")
                    case .grantedNeedsRelaunch: Text("Restart to apply")
                    case .notDetermined: Text("Not asked yet")
                    case .denied: Text("Not allowed")
                    }
                } icon: {
                    Image(systemName: status.isGranted ? "checkmark.circle.fill" : "exclamationmark.circle")
                }
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(status.isGranted ? Color.accentColor : .secondary)
                if !status.isGranted {
                    if status == .notDetermined, kind != .accessibility, kind != .screenRecording {
                        Button("Allow…") { monitor.request(kind) }
                            .buttonStyle(.settings)
                    } else {
                        Button("Open System Settings") { monitor.openPane(kind) }
                            .buttonStyle(.settings)
                    }
                }
            }
        }
    }
}
