import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct NotchGlyphTests {
    private func catalog(_ inputs: NotchAction.Inputs = .init()) -> [NotchAction] {
        NotchAction.catalog(inputs: inputs, handlers: .init())
    }

    private static func strings() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("LearnLayer/Resources/Localizable.xcstrings")
        let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        return try #require(root["strings"] as? [String: Any])
    }

    private static func value(_ key: String, _ language: String, in strings: [String: Any]) -> String? {
        let localizations = (strings[key] as? [String: Any])?["localizations"] as? [String: Any]
        let unit = (localizations?[language] as? [String: Any])?["stringUnit"] as? [String: Any]
        return unit?["value"] as? String
    }

    // MARK: Glyph catalog

    @Test func theGlyphRowIsSixGlyphsInTheAgreedOrder() {
        let rows = catalog(.init(offersAnywhere: false))
        #expect(rows.map(\.id) == [.captureScreen, .openWindow, .captureArea, .explainSelection, .documents, .memory])
        #expect(rows.map(\.symbol) == [
            "camera.viewfinder", "macwindow", "viewfinder", "text.cursor", "folder",
            "point.3.connected.trianglepath.dotted",
        ])
    }

    @Test func noGlyphHasABadge() {
        for row in catalog() + catalog(.init(offersAnywhere: false)) {
            #expect(!String(describing: row).contains("badge"))
        }
        #expect(catalog(.init(offersAnywhere: false)).first { $0.id == .captureScreen }?.labelKey == "Capture the screen")
    }

    @Test func openWindowIsAmongTheGlyphs() {
        let window = catalog().first { $0.id == .openWindow }
        #expect(window?.labelKey == "Open window")
        #expect(catalog().last?.id == .memory)
    }

    @Test func everyGlyphLabelIsInBothLanguagesWithoutBrazilianForms() throws {
        let strings = try Self.strings()
        let keys = Set((catalog() + catalog(.init(offersAnywhere: false)) + catalog(.init(exerciseOpen: true))).map(\.labelKey))
            .union(["Mute", "Unmute", "Stop", "Speaking…", "Listening…"])
        let brazilian = ["tela", "você", "usuário", "arquivo", "salvar", "configurações", "mouse", "celular", "deletar"]
        for key in keys {
            let entry = strings[key] as? [String: Any]
            #expect(entry != nil, "“\(key)” is missing from the String Catalog")
            // English is the source language: the key is the text. Portuguese must be translated and European.
            let pt = try #require(Self.value(key, "pt-PT", in: strings), "no pt-PT for “\(key)”")
            #expect(!pt.isEmpty && pt != key || key == "Stop", "“\(key)” is not translated")
            for word in brazilian { #expect(!pt.lowercased().contains(word), "“\(key)” reads Brazilian: \(word)") }
        }
    }

    @Test func theNotchWordsAreEuropeanPortuguese() throws {
        let strings = try Self.strings()
        #expect(Self.value("Speaking…", "pt-PT", in: strings) == "A falar…")
        #expect(Self.value("Listening…", "pt-PT", in: strings) == "A ouvir…")
        #expect(Self.value("Open window", "pt-PT", in: strings) == "Abrir janela")
        #expect(Self.value("Stop", "pt-PT", in: strings) == "Parar")
        #expect(Self.value("Mute", "pt-PT", in: strings) == "Silenciar")
        #expect(Self.value("Documents", "pt-PT", in: strings) == "Documentos")
        #expect(Self.value("Memory", "pt-PT", in: strings) == "Memória")
        #expect(Self.value("Capture the screen", "pt-PT", in: strings) == "Capturar o ecrã")
    }

    // MARK: Layout

    @Test func theOpenRowIsOneCompactRow() {
        #expect(NotchLayout.expandedDepth(mode: .hover, followUps: 0) == 40)
        #expect(NotchLayout.expandedDepth(mode: .exercise, followUps: 0) == 40)
        #expect(NotchLayout.expandedDepth(mode: .speaking, followUps: 0) == 40)
        #expect(NotchLayout.expandedDepth(mode: .listening, followUps: 0) == 0)
        #expect(NotchLayout.expandedDepth(mode: .idle, followUps: 0) == 0)
    }

    @Test func followUpsAddUpToThreeTextRowsBelowTheGlyphRow() {
        #expect(NotchLayout.expandedDepth(mode: .exercise, followUps: 1) == CGFloat(78))
        #expect(NotchLayout.expandedDepth(mode: .exercise, followUps: 3) == CGFloat(134))
        #expect(NotchLayout.expandedDepth(mode: .exercise, followUps: 9) == NotchLayout.expandedDepth(mode: .exercise, followUps: 3))
        #expect(NotchLayout.expandedDepth(mode: .speaking, followUps: 3) == 40)
    }

    // MARK: One state at a time

    @Test func theIslandPicksOneModeFromTheLiveActivity() throws {
        let island = IslandState()
        let defaults = try #require(UserDefaults(suiteName: "NotchGlyphTests.island"))
        island.speech = SpeechActivity(preferences: AppPreferences(defaults: defaults))
        island.listening = ListeningActivity()
        #expect(island.mode == .idle)
        island.isExpanded = true
        #expect(island.mode == .hover)
        island.isExpanded = false
        island.listening.setListening(true)
        island.speech.setSpeaking(true)
        #expect(island.mode == .listening)
        island.listening.setListening(false)
        #expect(island.mode == .speaking)
        island.speech.stop()
        #expect(island.mode == .idle)
    }

    // MARK: Waveform

    @Test func silenceIsTheShortestBarAndLoudIsTheTallest() {
        #expect(WaveformLevels.height(for: 0) == WaveformLevels.minHeight)
        #expect(WaveformLevels.height(for: 1) == WaveformLevels.maxHeight)
        #expect(WaveformLevels.height(for: 5) == WaveformLevels.maxHeight)
        #expect(WaveformLevels.height(for: -1) == WaveformLevels.minHeight)
        #expect(WaveformLevels.height(for: .nan) == WaveformLevels.minHeight)
    }

    @Test func theMeterBandIsStretchedOverTheBarHeight() {
        // 0.15 and below is the floor, 0.9 and above is full, in between is linear.
        #expect(WaveformLevels.height(for: 0.15) == WaveformLevels.minHeight)
        #expect(WaveformLevels.height(for: 0.9) == WaveformLevels.maxHeight)
        #expect(WaveformLevels.height(for: 0.525) == 11)
        #expect(WaveformLevels.height(for: 0.4) < WaveformLevels.height(for: 0.7))
    }

    @Test func theWaveformIsBiggerThanBeforeAndFitsTheEar() {
        // Before: bars 3 wide, 2 apart, up to 14 tall (23 wide in total).
        #expect(WaveformLevels.maxHeight >= 16 && WaveformLevels.maxHeight <= 18)
        #expect(WaveformLevels.barSpacing > 2 && WaveformLevels.barWidth > 3)
        let width = WaveformLevels.totalWidth()
        #expect(width == 32)
        #expect(width / 23 >= 1.3 && width / 23 <= 1.6)
        #expect(WaveformLevels.frozenHeights.max() == WaveformLevels.maxHeight)
        #expect(WaveformLevels.frozenHeights.count == SpeechActivity.barCount)
    }

    @Test func heightsAreFiveBarsOldestFirstAndPadWithSilence() {
        let heights = WaveformLevels.heights([0, 0.525, 1])
        #expect(heights.count == 5)
        #expect(heights == [4, 4, 4, 11, 18])
        let long = WaveformLevels.heights([1, 1, 1, 1, 1, 0])
        #expect(long == [18, 18, 18, 18, 4])
    }

    @Test func reduceMotionBarsKeepAFixedShapeAndPulseInOpacity() {
        #expect(WaveformLevels.frozenHeights.count == SpeechActivity.barCount)
        #expect(WaveformLevels.opacity(for: 0) == 0.45)
        #expect(WaveformLevels.opacity(for: 1) == 1)
    }

    @Test func theSpeechActivityKeepsTheLastFiveLevels() {
        let activity = SpeechActivity(preferences: AppPreferences(defaults: UserDefaults(suiteName: "NotchGlyphTests.levels")!))
        for level in [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 2.0] { activity.push(level) }
        #expect(activity.history == [0.3, 0.4, 0.5, 0.6, 1.0])
        #expect(activity.level == 1)
    }

    @Test func muteFlipsTheVoiceSwitchInSettings() throws {
        let defaults = try #require(UserDefaults(suiteName: "NotchGlyphTests.mute"))
        defaults.removePersistentDomain(forName: "NotchGlyphTests.mute")
        let preferences = AppPreferences(defaults: defaults)
        let activity = SpeechActivity(preferences: preferences)
        #expect(!activity.isMuted)
        activity.toggleMute()
        #expect(activity.isMuted)
        #expect(!preferences.voiceEnabled)
        activity.toggleMute()
        #expect(!activity.isMuted)
        #expect(preferences.voiceEnabled)
    }
}
