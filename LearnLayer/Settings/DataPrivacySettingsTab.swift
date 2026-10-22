//
//  DataPrivacySettingsTab.swift
//  LearnLayer
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Export or erase what LearnLayer remembers, and where the student's data goes.
struct DataPrivacySettingsTab: View {
    var usage: UsageSource = UsageLog(url: UsageLog.defaultFileURL ?? URL(fileURLWithPath: "/dev/null"))
    @State private var summary = StudyStore.shared.exportSummary
    @State private var isShowingExport = false
    @State private var isConfirmingReset = false
    @State private var exportFailed = false

    private var store: StudyStore { StudyStore.shared }

    var body: some View {
        SettingsPage(title: "Data & Privacy", subtitle: "What LearnLayer remembers and where it goes.") {
            SettingsGroup(header: "Study data") {
                SettingsRow(title: "Export study data", detail: "Save your cards, subjects and exam date as a file.") {
                    Button("Export…") {
                        summary = store.exportSummary
                        isShowingExport = true
                    }
                    .buttonStyle(.settings)
                }
                SettingsRow(title: "Reset study data", detail: "Delete every card, subject and exam date on this Mac.") {
                    Button("Reset…", role: .destructive) { isConfirmingReset = true }
                        .buttonStyle(.settingsDestructive)
                }
            }
            SettingsGroup(header: "Privacy") {
                SettingsRow("Exercise text and images are sent to OpenRouter to be explained.", systemImage: "network")
                SettingsRow("Spoken text is sent to ElevenLabs, through OpenRouter, to be read aloud.", systemImage: "waveform")
                SettingsRow("Your PDFs never leave this Mac.", systemImage: "lock.doc")
            }
            SettingsGroup(header: "About") {
                SettingsRow(title: "Version") {
                    Text(verbatim: AppInfo.versionString)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .sheet(isPresented: $isShowingExport) {
            ExportSummarySheet(summary: summary, onSave: save)
        }
        .confirmationDialog("Reset study data?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
            Button("Reset study data", role: .destructive) { store.resetAll(); summary = store.exportSummary }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes every review card, subject and exam date on this Mac. It can’t be undone. Your API key and settings stay.")
        }
        .alert("The file couldn’t be saved.", isPresented: $exportFailed) {}
    }

    private func save() {
        isShowingExport = false
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "LearnLayer study data.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = store.exportData(usage: usage.entries(), appVersion: AppInfo.versionString) else {
            exportFailed = true
            return
        }
        do { try data.write(to: url, options: .atomic) } catch { exportFailed = true }
    }
}

/// What the file will hold, before the Save panel.
private struct ExportSummarySheet: View {
    let summary: StudyExport.Summary
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("The export will contain")
                .font(.headline)
            if summary.isEmpty {
                Text("Nothing yet. Explain an equation or open an exercise first.")
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Review cards: \(summary.cards) (\(summary.exerciseCards) from exercises)")
                    Text("Documents: \(summary.documents)")
                    if let subject = summary.preferredSubject {
                        Text("Default subject: \(subject)")
                    }
                    if let date = summary.examDate {
                        Text("Exam date: \(date.formatted(date: .long, time: .omitted))")
                    }
                    Text("Spend log")
                }
                Text("PDFs, equation pictures and your API key are not included.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Choose Where to Save…", action: onSave)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

enum AppInfo {
    /// "1.1 (2)": the version and the build.
    static var versionString: String { versionString(of: .main) }

    static func versionString(of bundle: Bundle) -> String {
        let info = bundle.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
