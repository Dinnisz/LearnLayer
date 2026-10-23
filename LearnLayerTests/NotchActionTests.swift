import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct NotchActionTests {
    private func catalog(_ inputs: NotchAction.Inputs = .init(), handlers: NotchAction.Handlers = .init()) -> [NotchAction] {
        NotchAction.catalog(inputs: inputs, handlers: handlers)
    }

    // MARK: Catalog

    @Test func theUsualRowsAreTodaysRowsInOrder() {
        let ids = catalog().map(\.id)
        #expect(ids == [.today, .reviews, .weakSpots, .turnOnAnywhere, .explainSelection, .topics, .brain, .settings])
    }

    @Test func theAnywhereSlotSwapsToCaptureAnArea() {
        let on = catalog(.init(offersAnywhere: false))
        #expect(on.map(\.id) == [.today, .reviews, .weakSpots, .captureArea, .explainSelection, .topics, .brain, .settings])
        #expect(on.first { $0.id == .captureArea }?.symbol == "viewfinder")
        #expect(catalog().first { $0.id == .turnOnAnywhere }?.symbol == "cursorarrow.click")
    }

    @Test func todayIsPrimaryOnlyWhenSomethingIsQueued() {
        #expect(catalog().first { $0.id == .today }?.isPrimary == false)
        let busy = catalog(.init(todayCount: 4)).first { $0.id == .today }
        #expect(busy?.isPrimary == true)
        #expect(busy?.badge == 4)
    }

    @Test func reviewsAndWeakSpotsFollowTheirCounts() {
        let none = catalog()
        #expect(none.first { $0.id == .reviews }?.isEnabled == false)
        #expect(none.first { $0.id == .reviews }?.labelKey == "No reviews due today")
        #expect(none.first { $0.id == .reviews }?.badge == nil)
        #expect(none.first { $0.id == .weakSpots }?.isEnabled == false)
        let some = catalog(.init(reviewsDue: 7, weakSpotCount: 2))
        #expect(some.first { $0.id == .reviews }?.isEnabled == true)
        #expect(some.first { $0.id == .reviews }?.labelKey == "Review today’s cards")
        #expect(some.first { $0.id == .reviews }?.badge == 7)
        #expect(some.first { $0.id == .weakSpots }?.badge == 2)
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
        handlers.today = { called.append(.today) }
        handlers.openTopics = { called.append(.topics) }
        handlers.openBrain = { called.append(.brain) }
        handlers.openSettings = { called.append(.settings) }
        let rows = catalog(handlers: handlers)
        for id in [NotchAction.ID.today, .topics, .brain, .settings] { rows.first { $0.id == id }?.perform() }
        #expect(called == [.today, .topics, .brain, .settings])
    }

    @Test func everyRowHasASymbolAndAKeyInTheCatalog() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("LearnLayer/Resources/Localizable.xcstrings")
        let strings = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])["strings"] as? [String: Any]
        let all = catalog(.init(reviewsDue: 1)) + catalog(.init(offersAnywhere: false)) + catalog(.init(exerciseOpen: true))
        for row in all {
            #expect(!row.symbol.isEmpty)
            #expect(strings?[row.labelKey] != nil, "“\(row.labelKey)” is not in the String Catalog")
        }
    }

    @Test func theTopicsRowUsesTheNewName() {
        #expect(catalog().first { $0.id == .topics }?.labelKey == "Topics")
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
