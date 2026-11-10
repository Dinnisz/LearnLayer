import Foundation
import Testing
@testable import LearnLayer

private struct FakeUsage: UsageSource {
    var items: [UsageEntry]
    func entries() -> [UsageEntry] { items }
}

@Suite @MainActor
struct SettingsTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(timeZone: calendar.timeZone, year: year, month: month, day: day, hour: 12))!
    }

    private func entry(_ date: Date, _ cost: Double) -> UsageEntry {
        UsageEntry(date: date, model: "anthropic/claude-haiku-5.5", cost: cost, tokens: 100)
    }

    // MARK: Usage

    @Test func monthlyTotalCountsOnlyTheMonthOfTheReference() {
        let source = FakeUsage(items: [
            entry(date(2026, 10, 1), 0.25),
            entry(date(2026, 10, 31), 0.50),
            entry(date(2026, 9, 30), 9),
            entry(date(2026, 11, 1), 9),
            entry(date(2025, 10, 15), 9),
        ])
        #expect(abs(source.monthlyTotal(containing: date(2026, 10, 22), calendar: calendar) - 0.75) < 1e-12)
        #expect(source.monthlyTotal(containing: date(2024, 1, 1), calendar: calendar) == 0)
    }

    @Test func usageLogRoundTripsAndSkipsBrokenLines() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = UsageLog.fileURL(besideLedger: folder.appendingPathComponent("cost-ledger.json"))
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(url.lastPathComponent == "usage.jsonl")
        UsageLog.append(entry(date(2026, 10, 3), 0.1), to: url)
        UsageLog.append(entry(date(2026, 10, 4), 0.2), to: url)
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("not json\n".utf8))
        try handle.close()
        let log = UsageLog(url: url)
        #expect(log.entries().count == 2)
        #expect(abs(log.monthlyTotal(containing: date(2026, 10, 10), calendar: calendar) - 0.3) < 1e-12)
    }

    @Test func aMissingLogIsAnEmptyMonth() {
        let log = UsageLog(url: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).jsonl"))
        #expect(log.monthlyTotal() == 0)
    }

    // MARK: Preferences

    private func freshDefaults() -> UserDefaults {
        let name = "SettingsTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func everySwitchDefaultsToOn() {
        let preferences = AppPreferences(defaults: freshDefaults())
        #expect(preferences.anywhereEnabled)
        #expect(preferences.voiceEnabled)
        #expect(preferences.mascotEnabled)
        #expect(preferences.language == .system)
    }

    @Test func switchesPersist() {
        let defaults = freshDefaults()
        let preferences = AppPreferences(defaults: defaults)
        preferences.anywhereEnabled = false
        preferences.voiceEnabled = false
        preferences.mascotEnabled = false
        let reloaded = AppPreferences(defaults: defaults)
        #expect(!reloaded.anywhereEnabled)
        #expect(!reloaded.voiceEnabled)
        #expect(!reloaded.mascotEnabled)
    }

    @Test func languageIsStoredAndHandedToMacOS() {
        let name = "SettingsTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = AppPreferences(defaults: defaults)
        preferences.language = .portuguese
        #expect(AppPreferences(defaults: defaults).language == .portuguese)
        #expect(defaults.stringArray(forKey: "AppleLanguages") == ["pt-PT"])
        preferences.language = .system
        // The suite itself no longer holds the key (the global domain still answers `object(forKey:)`).
        #expect(defaults.persistentDomain(forName: name)?["AppleLanguages"] == nil)
    }

    @Test func settingsKeysMatchTheStorageNames() {
        #expect(AppPreferences.anywhereKey == "anywhereEnabled")
        #expect(AppPreferences.voiceKey == "voiceEnabled")
        #expect(AppPreferences.mascotKey == "mascotEnabled")
    }

    // MARK: Anywhere

    @Test func clickMonitorInstallsNothingWhenAnywhereIsOff() {
        let monitor = ClickMonitor()
        monitor.isTrusted = { true }
        monitor.isAllowedByUser = { false }
        #expect(monitor.start() == false)
        #expect(monitor.isRunning == false)
    }

    // MARK: Data

    @Test func exportSummaryAndResetFollowTheStore() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("study.json")
        let store = StudyStore(fileURL: url)
        #expect(store.exportSummary.isEmpty)
        store.setSubject("Physics", forDocument: "paper.pdf")
        store.setExamDate(date(2027, 6, 1))
        store.testingInsert(ReviewCard(
            equationText: "F = ma", subject: "Physics", topic: nil, documentName: "paper.pdf", pageIndex: 0, due: Date()
        ))
        let summary = store.exportSummary
        #expect(summary.cards == 1 && summary.documents == 1 && summary.examDate != nil && !summary.isEmpty)

        let data = try #require(store.exportData(usage: [entry(date(2026, 10, 3), 0.1)], appVersion: "1.1 (2)"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let export = try decoder.decode(StudyExport.self, from: data)
        #expect(export.cards.count == 1 && export.usage.count == 1 && export.appVersion == "1.1 (2)")

        store.resetAll()
        #expect(store.exportSummary.isEmpty)
        #expect(StudyStore(fileURL: url).exportSummary.isEmpty)
    }

    @Test func versionStringShowsVersionAndBuild() {
        #expect(AppInfo.versionString.contains("("))
    }

    // MARK: pt-PT

    private func catalog() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("LearnLayer/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(json?["strings"] as? [String: Any])
    }

    private func portuguese(_ entry: Any?) -> String? {
        let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any]
        let pt = localizations?["pt-PT"] as? [String: Any]
        if let unit = pt?["stringUnit"] as? [String: Any] { return unit["value"] as? String }
        let plural = (pt?["variations"] as? [String: Any])?["plural"] as? [String: Any]
        return ((plural?["other"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
    }

    @Test func newAndFixedStringsHaveEuropeanPortuguese() throws {
        let strings = try catalog()
        let keys = [
            // Fixed leaks: notch panel and the step bar.
            "Today", "Review today’s cards", "Weak spots", "Capture an area", "Explain selected text",
            "Next", "Back", "Show Answer", "Show me", "No reviews due today", "Turn on ⌥-click in any app",
            // Design pass: AI key row, Advanced, Data actions.
            "Add Key…", "API key", "Saved in Keychain", "Advanced", "Study data", "Export…", "Reset…",
            "Export study data", "Save your cards, subjects and exam date as a file.",
            "Delete every card, subject and exam date on this Mac.",
            // New: notch item and tabs.
            "Settings…", "General", "Permissions", "AI & Usage", "Data & Privacy",
            "Without a key, this Mac speaks. Add an OpenRouter key to use the AI and the paid voice.",
            // New: General.
            "Default subject", "Voice", "Mascot", "Language", "Same as the Mac", "How to use",
            "Open a PDF and click an equation or an exercise.",
            "Hold ⌥ and click in any other app to explain what is under the pointer.",
            "Press Esc to close everything.", "Restart",
            "The new language shows after LearnLayer restarts.",
            // New: Permissions.
            "Accessibility", "Screen Recording", "Allowed", "Not allowed", "Open System Settings",
            "Lets ⌥-click read the question under the pointer in other apps.",
            "Lets “Capture an area” see the part of the screen you choose.",
            "After you allow one, restart LearnLayer so macOS applies it.",
            "⌥-click in any app", "When off, LearnLayer doesn’t listen to clicks outside its own windows.",
            // New: AI & Usage, Data & Privacy.
            "This month", "Export study data…", "Reset study data…", "Reset study data?", "Reset study data",
            "Cancel", "Privacy", "Version", "The file couldn’t be saved.", "The export will contain",
            "Review cards: %lld (%lld from exercises)", "Documents: %lld", "Default subject: %@",
            "Exam date: %@", "Spend log", "Choose Where to Save…",
            "Exercise text and images are sent to OpenRouter to be explained.",
            "Spoken text is sent to ElevenLabs, through OpenRouter, to be read aloud.",
            "Your PDFs never leave this Mac.",
            // Redesign v3: sidebar, plan preview, shortcuts.
            "Plan & usage", "Preview", "Coming soon",
            "Plans and payments aren’t available yet. Nothing on this page is connected.",
            "Your plan, what you’ve used and what’s next.", "Your plan", "Plans", "Free", "Monthly", "Yearly", "Plus", "Pro",
            "€0", "€7.99", "€59", "/ month", "/ year", "20 explanations per month", "200 explanations per month",
            "%lld of %lld explanations used", "Renews on November 1", "Buy credits", "Save 38%", "Upgrade",
            "Current plan", "Account", "Not signed in", "Sign in to keep your plan on every Mac.", "Sign in",
            "About", "Click", "Open Settings", "Study", "Tutor", "Anywhere", "Read explanations aloud.",
            "Show the animated mascot while it explains.", "Subject, voice and language.",
            "The key, the voice and what the month has cost.",
            "What macOS has to allow for ⌥-click, screen capture and talking.",
            "What LearnLayer remembers and where it goes.",
        ]
        for key in keys {
            let value = portuguese(strings[key])
            #expect(value?.isEmpty == false, "missing pt-PT for “\(key)”")
        }
    }

    @Test func planPreviewPricesAreWrittenTheEuropeanWay() throws {
        let strings = try catalog()
        #expect(portuguese(strings["€7.99"]) == "7,99 €")
        #expect(portuguese(strings["Free"]) == "Grátis")
        #expect(portuguese(strings["Sign in"]) == "Iniciar sessão")
        #expect(portuguese(strings["Plan & usage"]) == "Plano e uso")
    }

    @Test func sidebarSectionsAreFiveAndLaunchIdsResolve() {
        #expect(SettingsSection.allCases.map(\.rawValue) == ["general", "plan", "ai", "permissions", "data"])
        #expect(SettingsSection.resolve("plan") == .plan)
        // Old or unknown saved ids land on General.
        #expect(SettingsSection.resolve("") == .general)
        #expect(SettingsSection.resolve("nonsense") == .general)
        #expect(Set(SettingsSection.allCases.map(\.systemImage)).count == 5)
    }

    @Test func planSampleNumbersAreConsistent() {
        #expect(PlanDefaults.freeDailyCredits > 0)
        #expect(PlanDefaults.freeDailyCredits <= PlanDefaults.freeMonthlyCredits)
        #expect(PlanDefaults.paidDailyCredits <= PlanDefaults.paidWeeklyCredits)
        #expect(PlanDefaults.paidWeeklyCredits <= PlanDefaults.paidMonthlyCredits)
        #expect(PlanDefaults.freeMonthlyCredits < PlanDefaults.paidMonthlyCredits)
        #expect(PlanDefaults.paidMonthlyCents == 2_000)
        #expect(PlanDefaults.yearlyPriceCents == 19_200)
        #expect(PlanDefaults.freeMonthlyCredits == 30)
        #expect(PlanDefaults.paidMonthlyCredits == 700)
        #expect(PlanDefaults.proMonthlyCents == 5_000)
        #expect(PlanDefaults.freeDailyCredits == 10)
        #expect(PlanDefaults.paidDailyCredits == 120)
        #expect(PlanDefaults.proDailyCredits == 280)
        #expect(PlanDefaults.proYearlyCents == 48_000)
        #expect(PlanDefaults.proWeeklyCredits == 560)
        #expect(PlanDefaults.proMonthlyCredits == 1_600)
        #expect(PlanDefaults.proDailyCredits <= PlanDefaults.proMonthlyCredits)
        #expect(PlanDefaults.paidMonthlyCredits < PlanDefaults.proMonthlyCredits)
        #expect(AccountUsage.credits(fromMicros: 1) == 1)
        #expect(AccountUsage.credits(fromMicros: 10_000) == 1)
        #expect(AccountUsage.credits(fromMicros: 10_001) == 2)
    }

    @Test func portugueseIsEuropeanAndNeverBrazilian() throws {
        let strings = try catalog()
        #expect(portuguese(strings["Open System Settings"]) == "Abrir Definições do Sistema")
        #expect(portuguese(strings["Settings…"]) == "Definições…")
        let brazilian = ["tela", "configurações", "salvar", "arquivo", "usuário", "você"]
        for (key, entry) in strings {
            guard let text = portuguese(entry)?.lowercased() else { continue }
            for word in brazilian {
                #expect(!text.contains(word), "“\(key)” reads Brazilian: \(word)")
            }
        }
    }

    @Test func mascotOffLeavesNoSphereInTheFigures() throws {
        let target = Point2D(x: 3, y: 2)
        let off = MascotTrip(target: target, shown: false)
        var canvas = FigureCanvas(language: "en")
        canvas.mascotFace(trip: off, centerX: "1", centerY: "1")
        #expect(canvas.elements.isEmpty)
        canvas.mascotBody(trip: off, centerX: "1", centerY: "1", shape: [Point2D(x: 0, y: 0), Point2D(x: 1, y: 0), Point2D(x: 0, y: 1)])
        #expect(canvas.elements.count == 1)
        #expect(canvas.elements[0].morph == "1")
        // At the first frame the object is already at its target, wherever the body rests.
        let scene = Illustration(
            title: "t", width: 6, height: 6, duration: 8, parameters: nil,
            elements: [.init(kind: .point, x: off.x, y: off.y)], mascotHoldsUntil: off.holdsUntil
        )
        let compiled = CompiledIllustration(scene)
        let x = try #require(compiled.value(scene.elements[0].x, ["t": 0, "mascotX": 5.0, "mascotY": 1.0]))
        #expect(abs(x - 3.0) < 1e-9)
        #expect(off.morphEnd < 1)

        var on = FigureCanvas(language: "en")
        on.mascotFace(trip: MascotTrip(target: target, shown: true), centerX: "1", centerY: "1")
        #expect(!on.elements.isEmpty)
    }

    @Test func theMascotPreferenceIsTheOneEveryPlacementReads() {
        #expect(AppPreferences.mascotKey == "mascotEnabled")
        let suite = UserDefaults(suiteName: "learnlayer-mascot-\(UUID().uuidString)")!
        let preferences = AppPreferences(defaults: suite)
        preferences.mascotEnabled = false
        #expect(!suite.bool(forKey: AppPreferences.mascotKey))
        #expect(!MascotTrip(target: Point2D(x: 0, y: 0), shown: preferences.mascotEnabled).shown)
    }

    @Test func everyCatalogStringHasPortuguese() throws {
        let missing = try catalog().filter { !$0.key.isEmpty && portuguese($0.value) == nil }.map(\.key)
        #expect(missing.isEmpty, "no pt-PT for: \(missing)")
    }
}
