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
    @State private var isConfirmingMemoryReset = false
    @State private var exportFailed = false
    @State private var memorySync = MemoryStore.shared.consent.memorySync
    @State private var shareUsage = MemoryStore.shared.consent.productAnalytics
    @State private var adaptHabits = MemoryStore.shared.consent.adaptToHabits
    @State private var habits = MemoryStore.shared.noticedHabits()

    private var store: StudyStore { StudyStore.shared }
    private var memory: MemoryStore { MemoryStore.shared }

    var body: some View {
        SettingsPage(title: "Data & Privacy", subtitle: "What LearnLayer remembers and where it goes.") {
            SettingsGroup(header: "Memory", footer: "Memory leaves this Mac only if you turn on sync.") {
                SettingsRow(title: "Export memory", detail: "Save questions and explanations from this Mac.") {
                    Button("Export…") { exportMemory() }
                        .buttonStyle(.settings)
                }
                SettingsRow(title: "Reset memory", detail: "Delete questions and explanations on this Mac.") {
                    Button("Reset…", role: .destructive) { isConfirmingMemoryReset = true }
                        .buttonStyle(.settingsDestructive)
                }
                SettingsToggleRow(
                    title: "Sync memory across my devices",
                    detail: "Encrypted on this Mac. The server cannot read it.",
                    isOn: $memorySync
                )
                .onChange(of: memorySync) { _, on in
                    writeConsent()
                    if on { Task { await BrainSyncController.shared.syncNow() } }
                }
                if memorySync {
                    BrainSyncStatusRow()
                }
                SettingsToggleRow(
                    title: "Adapt explanations to my habits",
                    detail: "Length and examples follow what you do. You can turn this off.",
                    isOn: $adaptHabits
                )
                .onChange(of: adaptHabits) { _, _ in writeConsent(); habits = memory.noticedHabits() }
                SettingsToggleRow(
                    title: "Share anonymous usage",
                    detail: "Counts only. Never the text of a question or an explanation.",
                    isOn: $shareUsage
                )
                .onChange(of: shareUsage) { _, _ in writeConsent() }
                if habits.isEmpty {
                    SettingsRow("Nothing noticed yet.", systemImage: "circle")
                } else {
                    SettingsRow("Habits noticed", systemImage: "circle")
                    ForEach(habits) { habit in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: habitLine(habit))
                                .font(.system(size: 13))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button("Forget") {
                                memory.forgetHabit(id: habit.id)
                                habits = memory.noticedHabits()
                            }
                            .buttonStyle(.settings)
                        }
                    }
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
        .confirmationDialog("Reset memory?", isPresented: $isConfirmingMemoryReset, titleVisibility: .visible) {
            Button("Reset memory", role: .destructive) {
                memory.resetMemory()
                habits = []
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes questions and explanations on this Mac. It can’t be undone.")
        }
        .confirmationDialog("Reset study data?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
            Button("Reset study data", role: .destructive) { store.resetAll(); summary = store.exportSummary }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes every review card, subject and exam date on this Mac. It can’t be undone. Your API key and settings stay.")
        }
        .alert("The file couldn’t be saved.", isPresented: $exportFailed) {}
    }

    private func writeConsent() {
        var consent = memory.consent
        consent.memorySync = memorySync
        consent.productAnalytics = shareUsage
        consent.adaptToHabits = adaptHabits
        memory.setConsent(consent)
    }

    private func habitLine(_ habit: NoticedHabit) -> String {
        let template = String(localized: String.LocalizationValue(habit.phraseKey))
        guard template.contains("%@"), !habit.area.isEmpty else { return template }
        return String(format: template, habit.area)
    }

    private func exportMemory() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "LearnLayer memory.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = memory.exportData() else { exportFailed = true; return }
        do { try data.write(to: url, options: .atomic) } catch { exportFailed = true }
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

/// Where the last sync got to, and a way to run one now.
struct BrainSyncStatusRow: View {
    @Bindable private var sync = BrainSyncController.shared

    var body: some View {
        SettingsRow(title: "Sync status", detail: detail, systemImage: "arrow.triangle.2.circlepath") {
            Button("Sync now") { Task { await sync.syncNow() } }
                .buttonStyle(.settings)
                .disabled(sync.status == .syncing)
        }
    }

    private var detail: LocalizedStringKey {
        switch sync.status {
        case .off, .idle: return "Not synced yet."
        case .syncing: return "Syncing…"
        case .synced(let date): return "Synced \(date.formatted(date: .abbreviated, time: .shortened))."
        case .waitingForKey: return "Waiting for another of your Macs to share the key. Open LearnLayer there."
        case .offline: return "Offline. Your memory stays on this Mac and syncs later."
        case .signedOut: return "Sign in to sync your memory."
        case .failed: return "Couldn’t sync. Your memory on this Mac is unchanged."
        }
    }
}
