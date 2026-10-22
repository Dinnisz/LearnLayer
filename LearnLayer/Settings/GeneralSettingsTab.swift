//
//  GeneralSettingsTab.swift
//  LearnLayer
//

import SwiftUI

/// Subject, exam date, the voice and the mascot, the language, and how to use the app.
struct GeneralSettingsTab: View {
    @State private var countsDownToExam = StudyStore.shared.examDate != nil
    @State private var examDate = StudyStore.shared.examDate ?? Date()
    @State private var subjectChoice = GeneralSettingsTab.subjectChoice(from: StudyStore.shared.preferredSubject)
    @State private var customSubject = GeneralSettingsTab.customSubject(from: StudyStore.shared.preferredSubject)
    @State private var language = AppPreferences.standard.language
    @State private var shownLanguage = AppPreferences.standard.language
    @AppStorage(AppPreferences.voiceKey) private var voiceEnabled = true
    @AppStorage(AppPreferences.mascotKey) private var mascotEnabled = true

    private var store: StudyStore { StudyStore.shared }

    var body: some View {
        Form {
            Section {
                Picker("Default subject", selection: $subjectChoice) {
                    Text("Not set").tag("")
                    ForEach(ExamSubject.allCases) { subject in
                        Text(LocalizedStringKey(subject.rawValue)).tag(subject.rawValue)
                    }
                    Text("Other").tag("other")
                }
                .onChange(of: subjectChoice) { _, _ in applySubject() }
                if subjectChoice == "other" {
                    TextField("Add a subject", text: $customSubject)
                        .onChange(of: customSubject) { _, _ in applySubject() }
                }
                Toggle("Count down to an exam", isOn: $countsDownToExam)
                    .onChange(of: countsDownToExam) { _, on in
                        store.setExamDate(on ? examDate : nil)
                    }
                if countsDownToExam {
                    DatePicker("Exam date", selection: $examDate, displayedComponents: .date)
                        .onChange(of: examDate) { _, date in store.setExamDate(date) }
                }
            }
            Section {
                Toggle("Voice", isOn: $voiceEnabled)
                Toggle("Mascot", isOn: $mascotEnabled)
                Picker("Language", selection: $language) {
                    Text("Same as the Mac").tag(AppPreferences.Language.system)
                    Text(verbatim: "English").tag(AppPreferences.Language.english)
                    Text(verbatim: "Português (Portugal)").tag(AppPreferences.Language.portuguese)
                }
                .onChange(of: language) { _, new in AppPreferences.standard.language = new }
                if language != shownLanguage {
                    LabeledContent {
                        Button("Restart") { AppRelaunch.now() }
                            .controlSize(.small)
                    } label: {
                        Text("The new language shows after LearnLayer restarts.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section("How to use") {
                HowToRow("Open a PDF and click an equation or an exercise.", systemImage: "cursorarrow.click.2")
                HowToRow("Hold ⌥ and click in any other app to explain what is under the pointer.", systemImage: "option")
                HowToRow("Press Esc to close everything.", systemImage: "xmark.circle")
            }
        }
        .formStyle(.grouped)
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
}

/// A quiet explanation under a section: secondary, left-aligned, same size everywhere.
struct SettingsFooter: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One line of the "How to use" list: a fixed-width icon column keeps the text aligned.
private struct HowToRow: View {
    let text: LocalizedStringKey
    let systemImage: String

    init(_ text: LocalizedStringKey, systemImage: String) {
        self.text = text
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(.secondary)
        }
    }
}

/// Quits and opens LearnLayer again (permissions and the language need a fresh launch).
enum AppRelaunch {
    @MainActor
    static func now() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open -n \"$0\"", Bundle.main.bundlePath]
        try? task.run()
        NSApp.terminate(nil)
    }
}
