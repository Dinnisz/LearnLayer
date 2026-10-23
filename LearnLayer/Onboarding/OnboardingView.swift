//
//  OnboardingView.swift
//  LearnLayer
//

import SwiftUI

/// The first-run card: one dark glass window, one idea per screen, one big button.
struct OnboardingView: View {
    @Bindable var model: OnboardingModel
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let size = CGSize(width: 520, height: 620)

    var body: some View {
        ZStack {
            card
            VStack(spacing: 0) {
                topBar
                ZStack {
                    OnboardingScreen(model: model)
                        .id(model.step)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                bottomBar
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.locale, model.locale)
        .environment(\.colorScheme, .dark)
        .environment(\.mascotTint, model.color.color)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.86), value: model.step)
        .confirmationDialog("Skip the introduction?", isPresented: $model.isConfirmingSkipAll, titleVisibility: .visible) {
            Button("Skip") { model.send(.skipAll) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can do this again in Settings › General.")
        }
        .onAppear { model.speakCurrent() }
        .onChange(of: model.step) { _, _ in model.speakCurrent() }
    }

    private var card: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(reduceTransparency ? AnyShapeStyle(Color.black) : AnyShapeStyle(Color.black.opacity(0.7)))
            .background {
                if !reduceTransparency {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.ultraThinMaterial)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
    }

    private var topBar: some View {
        ZStack {
            HStack {
                if OnboardingPresentation.canGoBack(model.state) {
                    Button(action: model.back) {
                        Label("Back", systemImage: "chevron.left")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .buttonStyle(OnboardingQuietButtonStyle())
                    .keyboardShortcut("[", modifiers: .command)
                }
                Spacer()
                if OnboardingPresentation.canSkip(model.state) {
                    Button("Skip", action: model.skip)
                        .font(.system(size: 13, weight: .medium))
                        .buttonStyle(OnboardingQuietButtonStyle())
                }
            }
            ProgressDots(state: model.state)
        }
        .frame(height: 28)
    }

    private var muteLabel: LocalizedStringKey { model.voice.isMuted ? "Unmute" : "Mute" }

    private var bottomBar: some View {
        ZStack {
            Button(action: model.next) {
                Text(OnboardingPresentation.primaryTitle(model.step))
                    .frame(width: 300, height: 48)
            }
            .buttonStyle(OnboardingPrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
            HStack {
                Button {
                    model.voice.isMuted.toggle()
                } label: {
                    Image(systemName: model.voice.isMuted ? "speaker.slash" : "speaker.wave.2")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(OnboardingQuietButtonStyle())
                .help(muteLabel)
                .accessibilityLabel(muteLabel)
                Spacer()
            }
        }
        .frame(height: 48)
    }
}

/// Progress dots: the current step is a pill.
private struct ProgressDots: View {
    let state: OnboardingState

    var body: some View {
        let position = OnboardingPresentation.position(state)
        HStack(spacing: 6) {
            ForEach(OnboardingPresentation.dots(state), id: \.step) { dot in
                Capsule()
                    .fill(dot.isCurrent ? Color.white : Color.white.opacity(dot.isPast ? 0.55 : 0.22))
                    .frame(width: dot.isCurrent ? 18 : 6, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(position.index) of \(position.total)"))
    }
}

struct OnboardingPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .background(Capsule().fill(Color.accentColor.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)))
            .contentShape(Capsule())
    }
}

struct OnboardingQuietButtonStyle: ButtonStyle {
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        let rest = OnboardingPresentation.secondaryOpacity(0.7, increaseContrast: contrast == .increased)
        return configuration.label
            .foregroundStyle(Color.white.opacity(configuration.isPressed ? 0.45 : rest))
            .contentShape(Rectangle())
    }
}

/// A key cap as drawn in the talk and try-it screens.
struct OnboardingKeycap: View {
    let symbol: String
    let label: LocalizedStringKey
    var isDown = false

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: symbol)
                .font(.system(size: 26, weight: .regular))
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(width: 84, height: 78)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(isDown ? 0.24 : 0.1)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(isDown ? 0.5 : 0.14), lineWidth: 1))
        .scaleEffect(isDown ? 0.96 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isDown)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
    }
}
