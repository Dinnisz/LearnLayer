//
//  SettingsView.swift
//  LearnLayer
//

import SwiftUI

struct SettingsView: View {
    @State private var key = ""
    @State private var hasKey = KeychainStore.hasOpenRouterKey
    @State private var saveFailed = false
    @AppStorage(AISettings.modelKey) private var model = ""
    @AppStorage(AISettings.figureModelKey) private var figureModel = ""

    var body: some View {
        Form {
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
                TextField("Model", text: $model, prompt: Text(verbatim: AISettings.defaultModel))
                TextField("Model for figures", text: $figureModel, prompt: Text(verbatim: AISettings.strongModel))
                Text("Any model id from openrouter.ai/models.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
    }

    private var statusText: LocalizedStringKey {
        if saveFailed { return "The key couldn’t be saved in your Keychain." }
        return hasKey ? "A key is saved in your Keychain." : "No key saved yet."
    }
}
