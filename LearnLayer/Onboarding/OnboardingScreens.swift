//
//  OnboardingScreens.swift
//  LearnLayer
//

import AppKit
import AVFoundation
import SwiftUI

/// The nine screens. Each is a title, one line of explanation and one thing to do.
struct OnboardingScreen: View {
    let model: OnboardingModel

    var body: some View {
        switch model.step {
        case .welcome: WelcomeScreen(model: model)
        case .language: LanguageScreen(model: model)
        case .mic: MicScreen(model: model)
        case .talk: TalkScreen(model: model)
        case .permissions: PermissionsScreen(model: model)
        case .tryIt: TryItScreen(model: model)
        case .look: LookScreen(model: model)
        case .plan: PlanScreen(model: model)
        case .done: DoneScreen(model: model)
        }
    }
}

// MARK: Shared pieces

private struct ScreenHeader: View {
    let model: OnboardingModel
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    var mascotScale: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 14) {
            VoiceMascotView(frame: VoiceMascot.frame(
                phase: .idle, speaking: model.voice.isSpeaking, level: model.voice.level,
                focus: nil, drawingCount: 0, reduceMotion: reduceMotion
            ))
            .scaleEffect(mascotScale)
            .frame(height: 84 * mascotScale)
            .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 28, weight: .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(OnboardingPresentation.secondaryOpacity(0.62, increaseContrast: contrast == .increased)))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 400)
            }
        }
    }
}

private struct ScreenLayout<Content: View>: View {
    let model: OnboardingModel
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var mascotScale: CGFloat = 1
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 0)
            ScreenHeader(model: model, title: title, subtitle: subtitle, mascotScale: mascotScale)
            content
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct Chip: View {
    let text: LocalizedStringKey
    var selected = false

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(selected ? Color.accentColor : Color.white.opacity(0.1)))
            .foregroundStyle(.white)
    }
}

/// A status line with a mark: "Allowed", "Waiting…".
private struct StatusLabel: View {
    let text: LocalizedStringKey
    let systemImage: String
    var positive = false

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(positive ? Color.accentColor : .white.opacity(0.6))
    }
}

// MARK: 1 welcome

private struct WelcomeScreen: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        ScreenLayout(
            model: model, title: "Hi! I’m LearnLayer.",
            subtitle: "I explain any question step by step, with voice and strokes. Takes 2 minutes.", mascotScale: 1.35
        ) {
            HStack(spacing: 10) {
                TextField("Your name (optional)", text: $model.name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .padding(.horizontal, 14)
                    .frame(width: 260, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.1)))
                Button(action: model.speakCurrent) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .help("Hear it again")
                .accessibilityLabel("Hear it again")
            }
        }
    }
}

// MARK: 2 language

private struct LanguageScreen: View {
    let model: OnboardingModel

    var body: some View {
        ScreenLayout(model: model, title: "Which language should we use?", subtitle: "You can change this later.") {
            HStack(spacing: 14) {
                languageCard(.pt, title: "Português (Portugal)", detail: "Voz e texto em português europeu")
                languageCard(.en, title: "English", detail: "Voice and text in English")
            }
        }
    }

    private func languageCard(_ language: OnboardingClips.Language, title: String, detail: String) -> some View {
        let selected = model.language == language
        return Button { model.choose(language: language) } label: {
            VStack(spacing: 6) {
                Text(verbatim: title).font(.system(size: 16, weight: .semibold))
                Text(verbatim: detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
            .frame(width: 210, height: 100)
            .padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(selected ? 0.16 : 0.07)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(selected ? Color.accentColor : Color.white.opacity(0.1), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: 3 mic

/// Live microphone loudness for the level bars. Only runs once the microphone is allowed.
@MainActor @Observable
final class MicLevelMeter {
    private(set) var level: Double = 0
    @ObservationIgnored private var engine: AVAudioEngine?

    var isRunning: Bool { engine != nil }

    func start() {
        guard engine == nil, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { return }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            let value = AudioLevel.normalized(rms: AudioLevel.rms(samples))
            Task { @MainActor in self?.level = value }
        }
        do {
            try engine.start()
            self.engine = engine
        } catch {
            input.removeTap(onBus: 0)
        }
    }

    func stop() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        level = 0
    }
}

private struct MicScreen: View {
    let model: OnboardingModel
    @State private var meter = MicLevelMeter()

    var body: some View {
        let status = model.permissions.status(of: .microphone)
        ScreenLayout(
            model: model, title: "First, can I hear you?",
            subtitle: "Say anything out loud. If the bars move, your mic works. Built-in or wired mics work best; Bluetooth ones can be flaky."
        ) {
            VStack(spacing: 16) {
                LevelBars(level: meter.level)
                Chip(text: "“Testing, one, two, three”")
                switch status {
                case .denied:
                    VStack(spacing: 8) {
                        StatusLabel(text: "The microphone is off", systemImage: "mic.slash")
                        Button("Open System Settings") { model.permissions.openPane(.microphone) }
                            .buttonStyle(OnboardingQuietButtonStyle())
                            .font(.system(size: 13, weight: .medium))
                    }
                case .granted, .grantedNeedsRelaunch:
                    StatusLabel(text: "Allowed", systemImage: "checkmark.circle.fill", positive: true)
                case .notDetermined:
                    StatusLabel(text: "Waiting for your permission…", systemImage: "mic")
                }
            }
        }
        .onAppear {
            model.permissions.acquire()
            meter.start()
        }
        .onDisappear {
            meter.stop()
            model.permissions.release()
        }
        .onChange(of: status) { _, _ in meter.start() }
    }
}

private struct LevelBars: View {
    let level: Double
    private let count = 15

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { index in
                let threshold = Double(index) / Double(count)
                Capsule()
                    .fill(level > threshold ? Color.accentColor : Color.white.opacity(0.14))
                    .frame(width: 8, height: 12 + 22 * sin(Double(index) / Double(count - 1) * .pi))
            }
        }
        .frame(height: 36)
        .animation(.easeOut(duration: 0.08), value: level)
        .accessibilityHidden(true)
    }
}

// MARK: 4 talk

private struct TalkScreen: View {
    let model: OnboardingModel
    @State private var phase = Phase.waiting
    @State private var monitor: Any?

    enum Phase { case waiting, listening, speaking }

    var body: some View {
        ScreenLayout(
            model: model, title: "This is how you talk to me",
            subtitle: "Hold Control and Option together, say hi, then let go. I’m listening the whole time you hold them. Once you allow it in the next step, it works in any app."
        ) {
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    OnboardingKeycap(symbol: "⌃", label: "control", isDown: phase == .listening)
                    Text("and").font(.system(size: 13)).foregroundStyle(.white.opacity(0.5))
                    OnboardingKeycap(symbol: "⌥", label: "option", isDown: phase == .listening)
                }
                Chip(text: "“Hi, what is a derivative?”")
                switch phase {
                case .waiting: StatusLabel(text: "waiting for you…", systemImage: "ellipsis")
                case .listening: StatusLabel(text: "listening…", systemImage: "mic.fill", positive: true)
                case .speaking: StatusLabel(text: "speaking…", systemImage: "waveform", positive: true)
                }
            }
        }
        .onAppear(perform: install)
        .onDisappear(perform: remove)
    }

    /// The card is the frontmost window, so a local monitor needs no extra permission.
    private func install() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            let held = TalkChord.isHeld(event.modifierFlags)
            if held, phase == .waiting {
                phase = .listening
            } else if !held, phase == .listening {
                phase = .speaking
                model.voice.play(OnboardingClips.talkReply, language: model.language, delay: .milliseconds(150))
                Task {
                    try? await Task.sleep(for: .seconds(2.4))
                    phase = .waiting
                }
            }
            return event
        }
    }

    private func remove() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

// MARK: 5 permissions

private struct PermissionsScreen: View {
    let model: OnboardingModel

    var body: some View {
        ScreenLayout(model: model, title: "Three permissions", subtitle: "One at a time. Each one is optional, and you can change it later in Settings.") {
            VStack(spacing: 10) {
                row(.accessibility, title: "Accessibility", detail: "This lets me read the question you’re looking at.")
                row(.screenRecording, title: "Screen Recording", detail: "This lets me see the part of the screen you choose.")
                row(.inputMonitoring, title: "Input Monitoring", detail: "This lets me hear Control + Option in any app. I only watch these two keys, never what you type.")
                if needsRestart {
                    HStack {
                        Text("Restart LearnLayer so macOS applies it.")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.62))
                        Spacer()
                        Button("Restart") { model.send(.relaunchRequested) }
                            .buttonStyle(OnboardingQuietButtonStyle())
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .padding(.horizontal, 4)
                }
            }
            .frame(maxWidth: 440)
        }
        .onAppear { model.permissions.acquire() }
        .onDisappear { model.permissions.release() }
        .onChange(of: statuses) { _, _ in
            for kind in OnboardingFlow.requiredOnPermissionsStep {
                model.send(.permissionChanged(kind, model.permissions.status(of: kind)))
            }
            if model.permissions.status(of: .inputMonitoring) == .granted { GlobalTalkKeyMonitor.shared.startIfAllowed() }
        }
    }

    private var statuses: [PermissionStatus] {
        OnboardingFlow.requiredOnPermissionsStep.map { model.permissions.status(of: $0) }
    }

    private var needsRestart: Bool { statuses.contains(.grantedNeedsRelaunch) }

    private func row(_ kind: PermissionKind, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        let status = model.permissions.status(of: kind)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if status.isGranted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel("Allowed")
            } else {
                Button("Open") { model.permissions.request(kind) }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 30)
                    .background(Capsule().fill(Color.accentColor))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
    }
}

// MARK: 6 tryIt

private struct TryItScreen: View {
    let model: OnboardingModel

    var body: some View {
        ScreenLayout(
            model: model, title: "Try it on a question",
            subtitle: "Hold ⌥ and click the question below. I’ll explain it step by step."
        ) {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sample question").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                    Text("A car goes from 0 to 20 m/s in 5 s. What is its acceleration?")
                        .font(.system(size: 15, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: 400, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.08)))
                HStack(spacing: 10) {
                    OnboardingKeycap(symbol: "⌥", label: "option")
                    Text("+").foregroundStyle(.white.opacity(0.5))
                    Image(systemName: "cursorarrow.click.2").font(.system(size: 28))
                }
                Text("Needs Accessibility. If you skipped it, this works only inside LearnLayer’s own reader.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
        }
    }
}

// MARK: 7 look

private struct LookScreen: View {
    @Bindable var model: OnboardingModel
    @State private var showsAttribution = false

    var body: some View {
        ScreenLayout(model: model, title: "Pick a colour", subtitle: "This only changes my colour. The rest of the app stays the same.") {
            VStack(spacing: 18) {
                HStack(spacing: 14) {
                    ForEach(MascotColor.allCases) { option in
                        swatch(option)
                    }
                }
                DisclosureGroup(isExpanded: $showsAttribution) {
                    FlowChips(choices: OnboardingPresentation.attributionChoices, selection: $model.attribution)
                        .padding(.top, 8)
                } label: {
                    Text("How did you hear about us? (optional)")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.62))
                }
                .frame(maxWidth: 400)
                .tint(.white.opacity(0.62))
            }
        }
    }

    private func swatch(_ option: MascotColor) -> some View {
        let selected = model.color == option
        return Button { model.color = option } label: {
            VStack(spacing: 6) {
                Circle()
                    .fill(option.color)
                    .frame(width: 44, height: 44)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: selected ? 3 : 0).padding(-4))
                Text(option.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(selected ? 0.95 : 0.55))
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct FlowChips: View {
    let choices: [String]
    @Binding var selection: String?

    var body: some View {
        // Seven short chips: two centred rows.
        VStack(spacing: 8) {
            HStack(spacing: 8) { ForEach(choices.prefix(4), id: \.self, content: chip) }
            HStack(spacing: 8) { ForEach(choices.dropFirst(4), id: \.self, content: chip) }
        }
        .frame(maxWidth: .infinity)
    }

    private func chip(_ choice: String) -> some View {
        Button {
            selection = selection == choice ? nil : choice
        } label: {
            Chip(text: LocalizedStringKey(choice), selected: selection == choice)
        }
        .buttonStyle(.plain)
    }
}

// MARK: 8 plan

/// The plans the server enforces. Yearly stays closed until a price is configured. Checkout happens in Settings.
private struct PlanScreen: View {
    let model: OnboardingModel

    var body: some View {
        ScreenLayout(model: model, title: "Choose your plan", subtitle: "Start free. Change any time.") {
            HStack(alignment: .top, spacing: 10) {
                planCard("Free", price: "€0", period: nil, perkCount: PlanDefaults.freeMonthlyRequests, available: true, note: "No card needed.")
                planCard("Monthly", price: "€20", period: "/ month", perk: "Higher limits for every day you study.", available: false, note: "Upgrade in Settings")
                planCard("Yearly", price: "Price to be announced", period: nil, perk: "Higher limits for every day you study.", available: false, note: "Not yet")
            }
            .frame(maxWidth: 460)
        }
        .onAppear { model.choose(plan: "free") }
    }

    private func planCard(
        _ name: LocalizedStringKey,
        price: String,
        period: LocalizedStringKey?,
        perk: LocalizedStringKey? = nil,
        perkCount: Int? = nil,
        available: Bool,
        note: LocalizedStringKey
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(name).font(.system(size: 13, weight: .semibold))
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(LocalizedStringKey(price))
                    .font(.system(size: price.count > 6 ? 15 : 22, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if let period { Text(period).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)) }
            }
            Group {
                if let perkCount {
                    Text("A daily limit and \(perkCount) explanations a month.")
                } else if let perk {
                    Text(perk)
                }
            }
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 48, alignment: .topLeading)
            Text(note)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(available ? Color.accentColor : .white.opacity(0.5))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(available ? 0.14 : 0.06)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(available ? Color.accentColor : Color.white.opacity(0.08), lineWidth: available ? 2 : 1))
        .opacity(available ? 1 : 0.8)
    }
}

// MARK: 9 done

private struct DoneScreen: View {
    let model: OnboardingModel

    var body: some View {
        ScreenLayout(model: model, title: doneTitle, subtitle: nil, mascotScale: 1.2) {
            VStack(alignment: .leading, spacing: 14) {
                tip("cursorarrow.click.2", "Hold ⌥ and click any question.")
                tip("mic", "Hold Control + Option to talk to me.")
                tip("cursorarrow.motionlines", "Hover the notch for your reviews and topics.")
            }
            .frame(maxWidth: 380, alignment: .leading)
        }
    }

    private var doneTitle: LocalizedStringKey {
        model.name.trimmingCharacters(in: .whitespaces).isEmpty ? "You’re all set." : "You’re all set, \(model.name.trimmingCharacters(in: .whitespaces))."
    }

    private func tip(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(text).font(.system(size: 14))
        }
    }
}
