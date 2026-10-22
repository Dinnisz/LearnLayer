//
//  SettingsView.swift
//  LearnLayer
//

import SwiftUI

struct SettingsView: View {
    @State private var key = ""
    @State private var hasKey = KeychainStore.hasOpenRouterKey
    @State private var saveFailed = false
    @State private var countsDownToExam = StudyStore.shared.examDate != nil
    @State private var examDate = StudyStore.shared.examDate ?? Date()
    @State private var subjectChoice = SettingsView.subjectChoice(from: StudyStore.shared.preferredSubject)
    @State private var customSubject = SettingsView.customSubject(from: StudyStore.shared.preferredSubject)
    @AppStorage(AISettings.modelKey) private var model = ""
    @AppStorage(AISettings.figureModelKey) private var figureModel = ""
    @AppStorage(AISettings.speechModelKey) private var speechModel = ""
    @AppStorage(AISettings.elevenLabsVoiceKey) private var voiceID = ""
    @AppStorage(AISettings.talkKeyStorage) private var talkKey = TalkKey.option.rawValue

    private var store: StudyStore { StudyStore.shared }

    var body: some View {
        Form {
            Section {
                Toggle("Count down to an exam", isOn: $countsDownToExam)
                    .onChange(of: countsDownToExam) { _, on in
                        store.setExamDate(on ? examDate : nil)
                    }
                if countsDownToExam {
                    DatePicker("Exam date", selection: $examDate, displayedComponents: .date)
                        .onChange(of: examDate) { _, date in
                            store.setExamDate(date)
                        }
                }
                Picker("Subject", selection: $subjectChoice) {
                    Text("Not set").tag("")
                    ForEach(ExamSubject.allCases) { subject in
                        Text(LocalizedStringKey(subject.rawValue)).tag(subject.rawValue)
                    }
                    Text("Other").tag("other")
                }
                .onChange(of: subjectChoice) { _, _ in
                    applySubject()
                }
                if subjectChoice == "other" {
                    TextField("Add a subject", text: $customSubject)
                        .onChange(of: customSubject) { _, _ in applySubject() }
                }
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
        .frame(width: 460)
    }

    private func applySubject() {
        if subjectChoice.isEmpty {
            store.setPreferredSubject(nil)
        } else if subjectChoice == "other" {
            store.setPreferredSubject(customSubject)
        } else {
            store.setPreferredSubject(subjectChoice)
        }
    }

    private static func subjectChoice(from preferred: String?) -> String {
        guard let preferred, !preferred.isEmpty else { return "" }
        if ExamSubject.allCases.contains(where: { $0.rawValue == preferred }) { return preferred }
        return "other"
    }

    private static func customSubject(from preferred: String?) -> String {
        guard let preferred, !ExamSubject.allCases.contains(where: { $0.rawValue == preferred }) else { return "" }
        return preferred
    }

    private var statusText: LocalizedStringKey {
        if saveFailed { return "The key couldn’t be saved in your Keychain." }
        return hasKey ? "A key is saved in your Keychain." : "No key saved yet."
    }
}
