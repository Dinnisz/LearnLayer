//
//  AIUsageSettingsTab.swift
//  LearnLayer
//

import SwiftUI

/// The model, the key, the voice and what the month has cost so far.
struct AIUsageSettingsTab: View {
    var usage: UsageSource = UsageLog(url: UsageLog.defaultFileURL ?? URL(fileURLWithPath: "/dev/null"))
    @State private var monthlySpend = 0.0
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

    var body: some View {
        Form {
            Section {
                keyRow
                LabeledContent("This month") {
                    Text(monthlySpend, format: .currency(code: "USD"))
                        .monospacedDigit()
                }
            } header: {
                Text("OpenRouter")
            } footer: {
                SettingsFooter(footerText)
            }
            Section {
                Picker("Talk key", selection: $talkKey) {
                    Text("Option").tag(TalkKey.option.rawValue)
                    Text("Fn").tag(TalkKey.function.rawValue)
                }
            } footer: {
                SettingsFooter("Hold the key to talk, then release to send. The microphone button does the same.")
            }
            Section {
                DisclosureGroup("Advanced") {
                    TextField("Model", text: $model, prompt: Text(verbatim: AISettings.defaultModel))
                        .multilineTextAlignment(.trailing)
                    TextField("Model for figures", text: $figureModel, prompt: Text(verbatim: AISettings.strongModel))
                        .multilineTextAlignment(.trailing)
                    TextField("Speech model", text: $speechModel, prompt: Text(verbatim: AISettings.defaultSpeechModel))
                        .multilineTextAlignment(.trailing)
                    TextField("Voice ID", text: $voiceID, prompt: Text(verbatim: AISettings.defaultSpeechVoiceID))
                        .multilineTextAlignment(.trailing)
                }
            } footer: {
                SettingsFooter("Leave a field empty to use the default. Any model id from openrouter.ai/models works.")
            }
        }
        .formStyle(.grouped)
        .onAppear { monthlySpend = usage.monthlyTotal() }
    }

    /// The key is never shown. With one saved the row offers Remove; without, an "Add Key…" step
    /// reveals the field, so nothing is focused (and no AutoFill bubble appears) on open.
    @ViewBuilder private var keyRow: some View {
        if hasKey {
            LabeledContent("API key") {
                HStack(spacing: 10) {
                    Label("Saved in Keychain", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.secondary)
                    Button("Remove Key", role: .destructive) {
                        KeychainStore.setOpenRouterKey(nil)
                        hasKey = false
                    }
                    .controlSize(.small)
                }
            }
        } else if isAddingKey {
            LabeledContent("API key") {
                HStack(spacing: 8) {
                    SecureField("API key", text: $key, prompt: Text(verbatim: "sk-or-…"))
                        .labelsHidden()
                        .focused($keyFocused)
                        .onSubmit(saveKey)
                    Button("Save Key", action: saveKey)
                        .controlSize(.small)
                        .disabled(trimmedKey.isEmpty)
                }
            }
        } else {
            LabeledContent("API key") {
                Button("Add Key…") {
                    isAddingKey = true
                    keyFocused = true
                }
                .controlSize(.small)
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

    private var footerText: LocalizedStringKey {
        saveFailed
            ? "The key couldn’t be saved in your Keychain."
            : !hasKey
            ? "Without a key, this Mac speaks. Add an OpenRouter key to use the AI and the paid voice."
            : "Counted on this Mac from the replies OpenRouter billed. Your OpenRouter dashboard has the exact figure."
    }
}
