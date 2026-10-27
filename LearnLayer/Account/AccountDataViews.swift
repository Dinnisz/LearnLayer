//
//  AccountDataViews.swift
//  LearnLayer
//
//  Signed-in parts of the Account page: devices, the account data export,
//  account deletion, and the terms sheet shown when the versions change.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AccountDevicesGroup: View {
    @Bindable private var account = AccountModel.shared
    @State private var revoking: RemoteDevice?

    var body: some View {
        SettingsGroup(header: "Devices", footer: "Removing a device signs it out. Its memory key stops working there.") {
            if account.devices.isEmpty {
                SettingsRow("No devices to show yet.", systemImage: "laptopcomputer")
            }
            ForEach(account.devices) { device in
                SettingsRow(title: LocalizedStringKey(device.name.isEmpty ? "Mac" : device.name),
                            detail: detail(for: device), systemImage: "laptopcomputer") {
                    if device.current {
                        SettingsBadge("This Mac")
                    } else {
                        Button("Remove") { revoking = device }
                            .buttonStyle(.settingsDestructive)
                    }
                }
            }
        }
        .task { await account.loadDevices() }
        .confirmationDialog("Remove this device?", isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }), presenting: revoking) { device in
            Button("Remove", role: .destructive) { Task { await account.revoke(device) } }
            Button("Cancel", role: .cancel) {}
        } message: { device in
            Text("\(device.name) will be signed out.")
        }
    }

    private func detail(for device: RemoteDevice) -> LocalizedStringKey {
        let date = (device.lastSeenAt ?? device.createdAt).formatted(date: .abbreviated, time: .omitted)
        return "Last used \(date)"
    }
}

struct AccountDataGroup: View {
    @Bindable private var account = AccountModel.shared
    @State private var isDeleting = false
    @State private var message: String?

    var body: some View {
        SettingsGroup(header: "Account data", footer: message.map { LocalizedStringKey($0) }) {
            SettingsRow(title: "Download my data", detail: "A JSON file with what the server keeps about your account.", systemImage: "square.and.arrow.down") {
                Button("Download…") { Task { await export() } }
                    .buttonStyle(.settings)
            }
            SettingsRow(title: "Delete account", detail: "Deletes your account and everything the server keeps about it.", systemImage: "person.crop.circle.badge.xmark") {
                Button("Delete account…") { isDeleting = true }
                    .buttonStyle(.settingsDestructive)
            }
        }
        .sheet(isPresented: $isDeleting) { DeleteAccountSheet() }
    }

    private func export() async {
        message = nil
        guard let data = await account.exportData() else {
            message = String(localized: "Couldn’t reach LearnLayer. Try again.")
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "learnlayer-account.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            message = String(localized: "Couldn’t save the file.")
        }
    }
}

struct DeleteAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Delete your account?")
                .font(.system(size: 17, weight: .semibold))
            Text("This deletes your account, your devices, your synced memory and your subscription on the server. What is on this Mac stays until you delete it in Data & Privacy. This can’t be undone.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Type your email to confirm", text: $typed)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("deleteAccountEmail")
            if let message {
                Text(message).font(.system(size: 12)).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Delete account", role: .destructive) { delete() }
                    .disabled(busy || typed.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 420)
    }

    private func delete() {
        busy = true
        message = nil
        Task {
            switch await AccountModel.shared.deleteAccount(confirmEmail: typed) {
            case .deleted: dismiss()
            case .wrongEmail: message = String(localized: "That isn’t the email of this account.")
            case .billing: message = String(localized: "We couldn’t cancel your subscription. Nothing was deleted. Try again.")
            case .failed: message = String(localized: "Couldn’t reach LearnLayer. Try again.")
            }
            busy = false
        }
    }
}

struct ConsentSheet: View {
    @Bindable private var account = AccountModel.shared
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Before you continue")
                .font(.system(size: 17, weight: .semibold))
            Text("To use your LearnLayer account, accept the Terms of Use and the Privacy Policy.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Link("Read the Terms of Use", destination: AIGateway.sitePage("/termos"))
                Link("Read the Privacy Policy", destination: AIGateway.sitePage("/privacidade"))
            }
            .font(.system(size: 13))
            HStack {
                Spacer()
                Button("Sign out") { Task { await account.declineConsent() } }
                Button("Accept and continue") {
                    busy = true
                    Task {
                        _ = await account.acceptConsent()
                        busy = false
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(busy)
            }
        }
        .padding(24)
        .frame(width: 440)
        .interactiveDismissDisabled()
    }
}
