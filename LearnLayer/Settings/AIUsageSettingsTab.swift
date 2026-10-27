//
//  AIUsageSettingsTab.swift
//  LearnLayer
//

import SwiftUI

/// The model, the key, the voice and what the month has cost so far.
struct AIUsageSettingsTab: View {
    var usage: UsageSource = UsageLog(url: UsageLog.defaultFileURL ?? URL(fileURLWithPath: "/dev/null"))
    @State private var monthlySpend = 0.0
    @State private var monthlyVoiceSpend = 0.0
    @State private var voicedThisMonth = 0
    @State private var key = ""
    @State private var hasKey = !SettingsDebugStates.forcesNoKey && KeychainStore.hasOpenRouterKey
    @State private var saveFailed = false
    @State private var isAddingKey = SettingsDebugStates.forcesAddingKey
    @FocusState private var keyFocused: Bool
    @AppStorage(AISettings.modelKey) private var model = ""
    @AppStorage(AISettings.figureModelKey) private var figureModel = ""
    @AppStorage(AISettings.speechModelKey) private var speechModel = ""
    @AppStorage(AISettings.elevenLabsVoiceKey) private var voiceID = ""
    @AppStorage(AISettings.talkKeyStorage) private var talkKey = TalkKey.option.rawValue

    @State private var showsAdvanced = false
    @Bindable private var account = AccountModel.shared

    var body: some View {
        SettingsPage(title: "AI & Usage", subtitle: "The key, the voice and what the month has cost.") {
            if let usage = account.snapshot?.usage {
                SettingsGroup(header: "Your plan") {
                    SettingsRow(title: "Requests today") {
                        Text("\(usage.dailyRequests) of \(usage.dailyLimit)")
                            .font(.system(size: 13, weight: .medium))
                            .monospacedDigit()
                    }
                    SettingsRow(title: "Requests this month") {
                        Text("\(usage.monthlyRequests) of \(usage.monthlyLimit)")
                            .font(.system(size: 13, weight: .medium))
                            .monospacedDigit()
                    }
                }
            }
            SettingsGroup(header: "Developer key", footer: noteText) {
                keyRow
                SettingsRow(title: "This month", detail: "Counted on this Mac from the replies OpenRouter billed. Your OpenRouter dashboard has the exact figure.") {
                    Text(monthlySpend, format: .currency(code: "USD"))
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                }
            }
            SettingsGroup(header: "Voice") {
                SettingsRow(title: "Voiced this month", detail: "Explanations read by the premium voice. They are not part of your explanation count.") {
                    Text("\(voicedThisMonth) · \(monthlyVoiceSpend, format: .currency(code: "USD"))")
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                }
                SettingsRow(title: "Talk key", detail: "Hold the key to talk, then release to send. The microphone button does the same.") {
                    Picker("Talk key", selection: $talkKey) {
                        Text("Option").tag(TalkKey.option.rawValue)
                        Text("Fn").tag(TalkKey.function.rawValue)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                }
            }
            SettingsGroup(footer: advancedFooter) {
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { showsAdvanced.toggle() }
                } label: {
                    SettingsRow(title: "Advanced") {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(showsAdvanced ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isButton)
                if showsAdvanced {
                    SettingsRow(title: "Model") {
                        TextField("Model", text: $model, prompt: Text(verbatim: AISettings.defaultModel))
                            .textFieldStyle(SettingsFieldStyle())
                    }
                    SettingsRow(title: "Model for figures") {
                        TextField("Model for figures", text: $figureModel, prompt: Text(verbatim: AISettings.strongModel))
                            .textFieldStyle(SettingsFieldStyle())
                    }
                    SettingsRow(title: "Speech model") {
                        TextField("Speech model", text: $speechModel, prompt: Text(verbatim: AISettings.defaultSpeechModel))
                            .textFieldStyle(SettingsFieldStyle())
                    }
                    SettingsRow(title: "Voice ID") {
                        TextField("Voice ID", text: $voiceID, prompt: Text(verbatim: AISettings.defaultSpeechVoiceID))
                            .textFieldStyle(SettingsFieldStyle())
                    }
                }
            }
        }
        .onAppear {
            monthlySpend = usage.monthlyTotal()
            monthlyVoiceSpend = usage.monthlyVoiceTotal()
            voicedThisMonth = VoiceMeter.standard.voicedExplanations()
        }
        .task { await account.refresh() }
    }

    /// The key is never shown. With one saved the row offers Remove; without, an "Add Key…" step
    /// reveals the field, so nothing is focused (and no AutoFill bubble appears) on open.
    @ViewBuilder private var keyRow: some View {
        if hasKey {
            SettingsRow(title: "API key") {
                HStack(spacing: 12) {
                    Label("Saved in Keychain", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                    Button("Remove Key", role: .destructive) {
                        KeychainStore.setOpenRouterKey(nil)
                        hasKey = false
                    }
                    .buttonStyle(.settingsDestructive)
                }
            }
        } else if isAddingKey {
            SettingsRow(title: "API key") {
                HStack(spacing: 8) {
                    SecureField("API key", text: $key, prompt: Text(verbatim: "sk-or-…"))
                        .labelsHidden()
                        .textFieldStyle(SettingsFieldStyle())
                        .focused($keyFocused)
                        .onSubmit(saveKey)
                    Button("Save Key", action: saveKey)
                        .buttonStyle(.settingsProminent)
                        .disabled(trimmedKey.isEmpty)
                }
            }
        } else {
            SettingsRow(title: "API key") {
                Button("Add Key…") {
                    isAddingKey = true
                    keyFocused = true
                }
                .buttonStyle(.settingsProminent)
            }
        }
    }

    private var trimmedKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func saveKey() {
        guard !trimmedKey.isEmpty else { return }
        saveFailed = !KeychainStore.setOpenRouterKey(trimmedKey)
        hasKey = KeychainStore.hasOpenRouterKey
        if !saveFailed {
            key = ""
            isAddingKey = false
        }
    }

    private var noteText: LocalizedStringKey? {
        saveFailed
            ? "The key couldn’t be saved in your Keychain."
            : "The sold app calls LearnLayer’s server. A key saved here is used only with -useLocalKey or LEARNLAYER_USE_LOCAL_KEY, so evaluations keep working."
    }

    private var advancedFooter: LocalizedStringKey? {
        if account.isSignedIn {
            return "The server chooses the model for your plan. These fields apply only with a local evaluation key."
        }
        return showsAdvanced ? "Leave a field empty to use the default. Any model id from openrouter.ai/models works." : nil
    }
}
