import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct NotchActionTests {
    private func catalog(_ inputs: NotchAction.Inputs = .init(), handlers: NotchAction.Handlers = .init()) -> [NotchAction] {
        NotchAction.catalog(inputs: inputs, handlers: handlers)
    }

    // MARK: Catalog

    @Test func theUsualRowsAreSixGlyphsInOrder() {
        let ids = catalog().map(\.id)
        #expect(ids == [.captureScreen, .openWindow, .captureArea, .explainSelection, .documents, .memory])
    }

    @Test func captureScreenNamesTheScreenWhenAnywhereIsAlreadyOn() {
        let off = catalog(.init(offersAnywhere: false))
        #expect(off.map(\.id) == [.captureScreen, .openWindow, .captureArea, .explainSelection, .documents, .memory])
        #expect(off.first { $0.id == .captureScreen }?.labelKey == "Capture the screen")
        #expect(off.first { $0.id == .captureScreen }?.symbol == "camera.viewfinder")
        #expect(catalog().first { $0.id == .captureScreen }?.labelKey == "Turn on ⌥-click in any app")
    }

    @Test func noGlyphCarriesABadgeOrACount() {
        let rows = catalog() + catalog(.init(offersAnywhere: false)) + catalog(.init(exerciseOpen: true))
        for row in rows {
            let mirror = String(describing: row)
            #expect(!mirror.contains("badge"))
            #expect(row.isPrimary == (row.id == .askAboutExercise))
        }
    }

    @Test func explainSelectionNeedsASelectionUnlessAnywhereIsOn() {
        #expect(catalog(.init(offersAnywhere: true)).first { $0.id == .explainSelection }?.isEnabled == false)
        #expect(catalog(.init(offersAnywhere: true, hasReaderSelection: true)).first { $0.id == .explainSelection }?.isEnabled == true)
        #expect(catalog(.init(offersAnywhere: false)).first { $0.id == .explainSelection }?.isEnabled == true)
    }

    @Test func anOpenExerciseReplacesTheListWithOnePrimaryRow() {
        let rows = catalog(.init(exerciseOpen: true))
        #expect(rows.map(\.id) == [.askAboutExercise])
        #expect(rows[0].isPrimary)
        #expect(rows[0].symbol == "questionmark.bubble")
    }

    @Test func performCallsTheMatchingHandler() {
        var called: [NotchAction.ID] = []
        var handlers = NotchAction.Handlers()
        handlers.captureScreen = { called.append(.captureScreen) }
        handlers.openDocuments = { called.append(.documents) }
        handlers.openMemory = { called.append(.memory) }
        handlers.openWindow = { called.append(.openWindow) }
        let rows = catalog(handlers: handlers)
        for id in [NotchAction.ID.captureScreen, .documents, .memory, .openWindow] { rows.first { $0.id == id }?.perform() }
        #expect(called == [.captureScreen, .documents, .memory, .openWindow])
    }

    @Test func everyRowHasASymbolAndAKeyInTheCatalog() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("LearnLayer/Resources/Localizable.xcstrings")
        let strings = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])["strings"] as? [String: Any]
        let all = catalog() + catalog(.init(offersAnywhere: false)) + catalog(.init(exerciseOpen: true))
        for row in all {
            #expect(!row.symbol.isEmpty)
            #expect(strings?[row.labelKey] != nil, "“\(row.labelKey)” is not in the String Catalog")
        }
    }

    @Test func documentsAndMemoryUseTheirNames() {
        #expect(catalog().first { $0.id == .documents }?.labelKey == "Documents")
        #expect(catalog().first { $0.id == .memory }?.labelKey == "Memory")
    }

    // MARK: Mode

    @Test func nothingHappeningIsIdle() {
        #expect(NotchMode.resolve(.init()) == .idle)
    }

    @Test func hoverShowsTheOptionsUnlessAnExerciseIsOpen() {
        #expect(NotchMode.resolve(.init(hovering: true)) == .hover)
        #expect(NotchMode.resolve(.init(exerciseOpen: true, hovering: true)) == .exercise)
    }

    @Test func priorityIsPromptListeningSpeakingToastExerciseHoverIdle() {
        var all = NotchMode.Inputs(permissionPrompt: true, listening: true, speaking: true, toast: true, exerciseOpen: true, hovering: true)
        var order: [NotchMode] = []
        order.append(NotchMode.resolve(all)); all.permissionPrompt = false
        order.append(NotchMode.resolve(all)); all.listening = false
        order.append(NotchMode.resolve(all)); all.speaking = false
        order.append(NotchMode.resolve(all)); all.toast = false
        order.append(NotchMode.resolve(all)); all.exerciseOpen = false
        order.append(NotchMode.resolve(all)); all.hovering = false
        order.append(NotchMode.resolve(all))
        #expect(order == [.prompt, .listening, .speaking, .toast, .exercise, .hover, .idle])
    }

    @Test func listeningBeatsSpeakingAndSpeakingBeatsAnOpenExercise() {
        #expect(NotchMode.resolve(.init(listening: true, speaking: true)) == .listening)
        #expect(NotchMode.resolve(.init(speaking: true, exerciseOpen: true, hovering: true)) == .speaking)
    }
}

@Suite @MainActor
struct SpeechVoiceLocaleTests {
    @Test func aBareLanguageCodeForPortugueseIsEuropean() {
        let bare = SpeechVoicePlan.selection(locale: "pt", storedVoice: "", model: SpeechPrice.defaultModel)
        #expect(bare.voice == SpeechVoicePlan.europeanPortugueseVoice)
        #expect(bare.languageCode == "pt")
        let explicit = SpeechVoicePlan.selection(locale: "pt-PT", storedVoice: "", model: SpeechPrice.defaultModel)
        #expect(bare == explicit)
    }

    @Test func brazilAndOtherLanguagesAreUntouched() {
        #expect(SpeechVoicePlan.selection(locale: "pt-BR", storedVoice: "", model: SpeechPrice.defaultModel).voice == SpeechVoicePlan.brazilianPortugueseVoice)
        #expect(SpeechVoicePlan.selection(locale: "en", storedVoice: "river", model: SpeechPrice.defaultModel).voice == "river")
    }
}
