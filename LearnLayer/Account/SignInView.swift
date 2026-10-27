//
//  SignInView.swift
//  LearnLayer
//

import SwiftUI

/// Email code sign-in, in the same dark card as the introduction.
struct SignInView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var email = ""
    @State private var code = ""
    @State private var sent = false
    @State private var busy = false
    @State private var message: String?
    private let client = BackendClient.live

    var body: some View {
        VStack(spacing: 22) {
            VoiceMascotView(frame: VoiceMascot.frame(
                phase: .idle, speaking: false, level: 0, focus: nil, drawingCount: 0, reduceMotion: reduceMotion
            ))
            .frame(height: 84)
            .accessibilityHidden(true)
            Text(sent ? "Enter the code" : "Sign in")
                .font(.system(size: 28, weight: .semibold))
                .multilineTextAlignment(.center)
            Text(sent ? "We sent a 6-digit code to \(email)." : "Sign in with your email. We’ll send a short code.")
                .font(.system(size: 15))
                .foregroundStyle(.white.opacity(0.62))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if sent {
                field("Email code", text: $code, prompt: "123456")
                action("Sign in", enabled: code.count == 6, task: verify)
                Button("Resend code", action: send)
                    .buttonStyle(.plain)
                    .foregroundStyle(.white.opacity(0.7))
                    .disabled(busy)
            } else {
                Button("Sign in or create an account") {
                    AccountModel.shared.beginBrowserSignIn()
                    dismiss()
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 280, height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.accentColor))
                .buttonStyle(.plain)
                field("Your email", text: $email, prompt: "you@school.pt")
                action("Send code", enabled: email.contains("@"), task: send)
            }
            if let message {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
        }
        .padding(28)
        .frame(width: 460, height: 580)
        .background(card)
        .environment(\.colorScheme, .dark)
    }

    private var card: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(reduceTransparency ? AnyShapeStyle(Color.black) : AnyShapeStyle(.ultraThinMaterial))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
    }

    private func field(_ title: LocalizedStringKey, text: Binding<String>, prompt: String) -> some View {
        TextField(title, text: text, prompt: Text(verbatim: prompt))
            .textFieldStyle(.plain)
            .font(.system(size: 15))
            .padding(.horizontal, 14)
            .frame(width: 280, height: 40)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.1)))
            .disabled(busy)
    }

    private func action(_ title: LocalizedStringKey, enabled: Bool, task: @escaping () -> Void) -> some View {
        Button(title, action: task)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 280, height: 40)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.accentColor))
            .buttonStyle(.plain)
            .disabled(!enabled || busy)
            .opacity(enabled && !busy ? 1 : 0.5)
    }

    private func send() {
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard address.contains("@") else { return }
        busy = true
        message = nil
        Task {
            do {
                try await client.startEmail(address)
                sent = true
                message = nil
            } catch let failure as BackendFailure where failure.code == "rate_limited" {
                message = String(localized: "Too many attempts. Wait a minute and try again.")
            } catch {
                message = String(localized: "Couldn’t reach LearnLayer. Try again.")
            }
            busy = false
        }
    }

    private func verify() {
        busy = true
        message = nil
        Task {
            do {
                let name = ProcessInfo.processInfo.hostName
                let tokens = try await client.verify(email: email.trimmingCharacters(in: .whitespacesAndNewlines), code: code.trimmingCharacters(in: .whitespaces), deviceName: name)
                SessionStore.save(tokens)
                await AccountModel.shared.refresh()
                dismiss()
            } catch let failure as BackendFailure where failure.code == "bad_code" {
                message = String(localized: "That code didn’t work. Try again.")
            } catch {
                message = String(localized: "Couldn’t reach LearnLayer. Try again.")
            }
            busy = false
        }
    }
}
