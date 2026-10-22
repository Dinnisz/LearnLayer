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
    @State private var hasKey = KeychainStore.hasOpenRouterKey
    @State private var saveFailed = false
    @AppStorage(AISettings.modelKey) private var model = ""
    @AppStorage(AISettings.figureModelKey) private var figureModel = ""
    @AppStorage(AISettings.speechModelKey) private var speechModel = ""
    @AppStorage(AISettings.elevenLabsVoiceKey) private var voiceID = ""
    @AppStorage(AISettings.talkKeyStorage) private var talkKey = TalkKey.option.rawValue

    var body: some View {
        Form {
            Section {
                LabeledContent("This month") {
                    Text(monthlySpend, format: .currency(code: "USD"))
                        .monospacedDigit()
                }
                Text("Counted on this Mac from the replies OpenRouter billed. Your OpenRouter dashboard has the exact figure.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                SecureField("OpenRouter API key", text: $key)
                HStack {
                    Button("Save Key") {
                        saveFailed = !KeychainStore.setOpenRouterKey(key.trimmingCharacters(in: .whitespacesAndNewlines))
                        hasKey = KeychainStore.hasOpenRouterKey
                        if !saveFailed { key = "" }
                    }
                    .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if hasKey {
                        Button("Remove Key", role: .destructive) {
                            KeychainStore.setOpenRouterKey(nil)
                            hasKey = false
                        }
                    }
                }
                Text(statusText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                Picker("Talk key", selection: $talkKey) {
                    Text("Option").tag(TalkKey.option.rawValue)
                    Text("Fn").tag(TalkKey.function.rawValue)
                }
                Text("Hold the key to talk, then release to send. The microphone button does the same.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                TextField("Speech model", text: $speechModel, prompt: Text(verbatim: AISettings.defaultSpeechModel))
                TextField("Voice ID", text: $voiceID, prompt: Text(verbatim: AISettings.defaultSpeechVoiceID))
                Text("Speech uses ElevenLabs through OpenRouter. An empty model uses eleven-v4-turbo. eleven-flash-v2.5 costs less. An empty voice uses the default. Without an OpenRouter key, this Mac speaks.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                TextField("Model", text: $model, prompt: Text(verbatim: AISettings.defaultModel))
                TextField("Model for figures", text: $figureModel, prompt: Text(verbatim: AISettings.strongModel))
                Text("Any model id from openrouter.ai/models.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { monthlySpend = usage.monthlyTotal() }
    }

    private var statusText: LocalizedStringKey {
        if saveFailed { return "The key couldn’t be saved in your Keychain." }
        return hasKey ? "A key is saved in your Keychain." : "No key saved yet."
    }
}
