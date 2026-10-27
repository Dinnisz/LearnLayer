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
    @AppStorage(AppPreferences.premiumVoiceKey) private var premiumVoiceEnabled = false
    @AppStorage(AppPreferences.mascotKey) private var mascotEnabled = true
    @AppStorage(MascotColor.storageKey) private var mascotColor = MascotColor.default.rawValue

    private var store: StudyStore { StudyStore.shared }

    var body: some View {
        SettingsPage(title: "General", subtitle: "Subject, voice and language.") {
            SettingsGroup(header: "Study") {
                SettingsRow(title: "Default subject") {
                    Picker("Default subject", selection: $subjectChoice) {
                        Text("Not set").tag("")
                        ForEach(ExamSubject.allCases) { subject in
                            Text(LocalizedStringKey(subject.rawValue)).tag(subject.rawValue)
                        }
                        Text("Other").tag("other")
                    }
                    .labelsHidden()
                    .fixedSize()
                    .onChange(of: subjectChoice) { _, _ in applySubject() }
                }
                if subjectChoice == "other" {
                    SettingsRow(title: "Add a subject") {
                        TextField("Add a subject", text: $customSubject)
                            .textFieldStyle(SettingsFieldStyle())
                            .onChange(of: customSubject) { _, _ in applySubject() }
                    }
                }
                SettingsToggleRow(title: "I have an exam", detail: "Explanations stay shorter the day before.", isOn: $countsDownToExam)
                    .onChange(of: countsDownToExam) { _, on in
                        store.setExamDate(on ? examDate : nil)
                    }
                if countsDownToExam {
                    SettingsRow(title: "Exam date") {
                        DatePicker("Exam date", selection: $examDate, displayedComponents: .date)
                            .labelsHidden()
                            .onChange(of: examDate) { _, date in store.setExamDate(date) }
                    }
                }
            }
            SettingsGroup(header: "Tutor") {
                SettingsToggleRow(title: "Voice", detail: "Read explanations aloud.", isOn: $voiceEnabled)
                SettingsToggleRow(
                    title: "Premium voice",
                    detail: "A studio-quality Portuguese voice. It is counted apart from explanations. Off, your Mac reads aloud for free.",
                    isOn: $premiumVoiceEnabled
                )
                SettingsToggleRow(title: "Mascot", detail: "Show the animated mascot while it explains.", isOn: $mascotEnabled)
                SettingsRow(title: "Mascot colour") {
                    HStack(spacing: 10) {
                        ForEach(MascotColor.allCases) { option in
                            Button { mascotColor = option.rawValue } label: {
                                Circle()
                                    .fill(option.color)
                                    .frame(width: 18, height: 18)
                                    .overlay(Circle().strokeBorder(Color.primary, lineWidth: mascotColor == option.rawValue ? 2 : 0).padding(-3))
                            }
                            .buttonStyle(.plain)
                            .help(option.title)
                            .accessibilityLabel(option.title)
                            .accessibilityAddTraits(mascotColor == option.rawValue ? .isSelected : [])
                        }
                    }
                }
            }
            SettingsGroup {
                SettingsRow(title: "Language") {
                    Picker("Language", selection: $language) {
                        Text("Same as the Mac").tag(AppPreferences.Language.system)
                        Text(verbatim: "English").tag(AppPreferences.Language.english)
                        Text(verbatim: "Português (Portugal)").tag(AppPreferences.Language.portuguese)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 330)
                    .onChange(of: language) { _, new in AppPreferences.standard.language = new }
                }
                if language != shownLanguage {
                    SettingsRow(title: "The new language shows after LearnLayer restarts.") {
                        Button("Restart") { AppRelaunch.now() }
                            .buttonStyle(.settingsProminent)
                    }
                }
            }
            SettingsGroup(header: "Introduction") {
                SettingsRow(title: "Show the introduction again") {
                    Button("Show") { OnboardingPresenter.shared.restart() }
                        .buttonStyle(.settings)
                }
            }
            SettingsGroup(header: "How to use") {
                SettingsRow(title: "Open a PDF and click an equation or an exercise.", systemImage: "cursorarrow.click.2", titleWeight: .regular) {
                    KeycapCombo(literal: [], lastLocalized: "Click")
                }
                SettingsRow(title: "Hold ⌥ and click in any other app to explain what is under the pointer.", systemImage: "option", titleWeight: .regular) {
                    KeycapCombo(literal: ["⌥"], lastLocalized: "Click")
                }
                SettingsRow(title: "Press Esc to close everything.", systemImage: "xmark.circle", titleWeight: .regular) {
                    KeycapCombo(["Esc"])
                }
                SettingsRow(title: "Open Settings", systemImage: "gearshape", titleWeight: .regular) {
                    KeycapCombo(["⌘", ","])
                }
            }
        }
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
