import Foundation
import Testing
@testable import LearnLayer

/// Reading a PDF's questions ahead of a click: which PDFs are read whole, in what order, within what budget, and a
/// click on a question still being read waits for that reading instead of starting its own.
@Suite @MainActor
struct PrereadTests {
    // MARK: Scope

    @Test func aShortTestIsReadWhole() {
        let texts = ["Exame Nacional de Matemática A\nDuração da Prova: 150 minutos", "1. Considere a função f. (10 val.)"]
        #expect(PrereadPlan.scope(pageCount: 2, pageTexts: texts, questionCounts: [0, 1]) == .document)
        // Cotações at the end, a Grupo header: also a test.
        #expect(PrereadPlan.scope(pageCount: 8, pageTexts: ["GRUPO I", "COTAÇÕES"], questionCounts: [1, 0]) == .document)
    }

    @Test func aLongPDFIsNeverReadWhole() {
        let texts = Array(repeating: "Exame · Teste · Grupo · Questão", count: 13)
        #expect(PrereadPlan.scope(pageCount: 13, pageTexts: texts, questionCounts: Array(repeating: 10, count: 13)) == .window)
        #expect(PrereadPlan.scope(pageCount: 12, pageTexts: Array(texts.prefix(12)), questionCounts: []) == .document)
    }

    @Test func notesWithoutTestWordsOrManyQuestionsAreReadByTheirWindow() {
        let notes = ["Capítulo 3: Séries numéricas", "Definição. Uma série converge se…", "Exemplo 1. Teorema 2."]
        #expect(PrereadPlan.scope(pageCount: 3, pageTexts: notes, questionCounts: [0, 1, 2]) == .window)
        // One test word alone is not enough ("grupo" in prose).
        #expect(PrereadPlan.scope(pageCount: 3, pageTexts: ["o grupo de simetrias"], questionCounts: [1, 1, 1]) == .window)
        #expect(PrereadPlan.scope(pageCount: 0, pageTexts: [], questionCounts: []) == .window)
    }

    @Test func manyNumberedQuestionsPerPageMakeATest() {
        #expect(PrereadPlan.scope(pageCount: 3, pageTexts: ["", "", ""], questionCounts: [5, 4, 3]) == .document)
        #expect(PrereadPlan.scope(pageCount: 3, pageTexts: ["", "", ""], questionCounts: [4, 4, 3]) == .window)
    }

    @Test func testWordsAreFoundWithoutCaseOrAccents() {
        let found = PrereadPlan.keywords(in: "QUESTÃO 2 … cotacao … Duracao … 12 val. … Testes")
        #expect(found == ["questao", "cotacao", "duracao", "val", "teste"])
        // Inside other words, they are not test words.
        #expect(PrereadPlan.keywords(in: "contestem, agrupou, valor, examiná-lo").isEmpty)
    }

    // MARK: Order

    @Test func pagesInViewComeFirstThenTheFollowingOnesThenTheEarlierOnes() {
        #expect(PrereadPlan.order(pageCount: 6, visible: [2], scope: .document) == [2, 3, 4, 5, 1, 0])
        #expect(PrereadPlan.order(pageCount: 6, visible: [3, 4], scope: .document) == [3, 4, 5, 2, 1, 0])
        #expect(PrereadPlan.order(pageCount: 3, visible: [0], scope: .document) == [0, 1, 2])
    }

    @Test func aWindowIsThePagesInViewAndTheirNeighbours() {
        #expect(PrereadPlan.order(pageCount: 40, visible: [10], scope: .window) == [10, 11, 9])
        #expect(PrereadPlan.order(pageCount: 40, visible: [0], scope: .window) == [0, 1])
        #expect(PrereadPlan.order(pageCount: 40, visible: [39], scope: .window) == [39, 38])
        #expect(PrereadPlan.order(pageCount: 40, visible: [10, 11], scope: .window) == [10, 11, 12, 9])
    }

    @Test func pagesOutOfRangeOrRepeatedAreDropped() {
        #expect(PrereadPlan.order(pageCount: 3, visible: [7, -1], scope: .window) == [0, 1])
        #expect(PrereadPlan.order(pageCount: 3, visible: [1, 1], scope: .document) == [1, 2, 0])
        #expect(PrereadPlan.order(pageCount: 0, visible: [0], scope: .document).isEmpty)
    }

    // MARK: Budget

    @Test func theBudgetStopsAtFortyCallsOrFiveCents() {
        #expect(PrereadPlan.allows(calls: 0, cost: 0))
        #expect(PrereadPlan.allows(calls: 39, cost: 0.049))
        #expect(!PrereadPlan.allows(calls: 40, cost: 0))
        #expect(!PrereadPlan.allows(calls: 0, cost: 0.05))
        // Readings on their way count as calls already.
        #expect(!PrereadPlan.allows(calls: 38, inFlight: 2, cost: 0))
        #expect(PrereadPlan.allows(calls: 37, inFlight: 2, cost: 0))
    }

    // MARK: A click joins a reading ahead

    @Test func aClickOnAQuestionBeingReadAheadWaitsForThatReading() async {
        let images = [Data("preread-\(UUID().uuidString)".utf8)]
        let expected = QuestionTranscription(blocks: [.init(type: "text", text: "(i) Estude f quanto à continuidade.")])
        let ahead = Task { () -> QuestionReading.Reading? in
            try? await Task.sleep(for: .milliseconds(150))
            return (expected, .local)
        }
        QuestionReading.register(ahead, for: images)
        defer { QuestionReading.unregister(images) }
        #expect(QuestionReading.isReadAhead(images))
        let trace = QuestionReading.Trace()
        // Neither the Mac nor the cloud may be asked: the click has only the reading ahead.
        let found = await QuestionReading.read(
            images: images, pieces: [], referenceText: nil, useLocal: false, useCloud: false,
            rejection: { $0.rejection(part: "i", reading: nil) }, trace: trace
        )
        #expect(trace.joinedPreread)
        #expect(found?.transcription == expected)
        #expect(found?.source == .local)
    }

    @Test func aReadingAheadOfAnotherPartIsNotTaken() async {
        let images = [Data("preread-\(UUID().uuidString)".utf8)]
        let other = QuestionTranscription(blocks: [.init(type: "text", text: "(ii) Calcule o limite.")])
        QuestionReading.register(Task { () -> QuestionReading.Reading? in (other, .cloud) }, for: images)
        defer { QuestionReading.unregister(images) }
        let trace = QuestionReading.Trace()
        let found = await QuestionReading.read(
            images: images, pieces: [], referenceText: nil, useLocal: false, useCloud: false,
            rejection: { $0.rejection(part: "i", reading: nil) }, trace: trace
        )
        #expect(trace.joinedPreread)
        #expect(found == nil)
        #expect(trace.cloudRejections.first?.hasPrefix("read ahead:") == true)
    }

    @Test func theReadingAheadNeverWaitsForItself() async {
        let images = [Data("preread-\(UUID().uuidString)".utf8)]
        let never = Task { () -> QuestionReading.Reading? in
            try? await Task.sleep(for: .seconds(30))
            return nil
        }
        QuestionReading.register(never, for: images)
        defer {
            QuestionReading.unregister(images)
            never.cancel()
        }
        let start = Date()
        let trace = QuestionReading.Trace()
        _ = await QuestionReading.$isPrereading.withValue(true) {
            await QuestionReading.read(
                images: images, pieces: [], referenceText: nil, useLocal: false, useCloud: false, rejection: { _ in nil }, trace: trace
            )
        }
        #expect(!trace.joinedPreread)
        #expect(Date().timeIntervalSince(start) < 1)
    }

    // MARK: -timeReadPrefetch

    @Test func timeReadPrefetchIsAFlagNotALabel() {
        let parsed = TimeRead.request(in: ["LearnLayer", "-timeRead", "/tmp/a.pdf", "3(i)", "-timeReadPrefetch"])
        #expect(parsed?.labels == ["3(i)"])
    }

    // MARK: Only after a click

    private func withMemory(_ body: () throws -> Void) rethrows {
        let suite = "learnlayer-preread-\(UUID().uuidString)"
        let saved = PrereadMemory.defaults
        PrereadMemory.defaults = UserDefaults(suiteName: suite)!
        defer {
            PrereadMemory.defaults.removePersistentDomain(forName: suite)
            PrereadMemory.defaults = saved
        }
        try body()
    }

    @Test func openingAPDFNeverClickedReadsNothing() {
        withMemory {
            let pdf = URL(fileURLWithPath: "/tmp/notes-\(UUID().uuidString).pdf")
            #expect(!PrereadMemory.wasClicked(pdf))
            // A preread that is never started has spent nothing and read nothing.
            let preread = DocumentPreread(url: pdf)
            #expect(!preread.hasStarted)
            #expect(preread.report.cloudCalls == 0)
        }
    }

    @Test func theFirstClickMarksThePDFAndReadsTheFollowingQuestionsFirst() {
        withMemory {
            let pdf = URL(fileURLWithPath: "/tmp/exam-\(UUID().uuidString).pdf")
            PrereadMemory.markClicked(pdf)
            #expect(PrereadMemory.wasClicked(pdf))
            // Clicked on page 4 of a 6-page test: 4, then 5 and 6, then 3, 2, 1.
            #expect(PrereadPlan.order(pageCount: 6, visible: [3], scope: .document) == [3, 4, 5, 2, 1, 0])
        }
    }

    @Test func aPDFClickedBeforeIsReadWhenItOpensAgain() {
        withMemory {
            let pdf = URL(fileURLWithPath: "/tmp/exam-\(UUID().uuidString).pdf")
            let other = URL(fileURLWithPath: "/tmp/other-\(UUID().uuidString).pdf")
            PrereadMemory.markClicked(pdf)
            PrereadMemory.markClicked(other)
            PrereadMemory.markClicked(pdf)
            // What another launch would read from the same defaults.
            #expect(PrereadMemory.wasClicked(URL(fileURLWithPath: pdf.path)))
            #expect((PrereadMemory.defaults.stringArray(forKey: PrereadMemory.key) ?? []).count == 2)
        }
    }

    @Test func onlyTheMostRecentPDFsAreRemembered() {
        withMemory {
            let urls = (0...PrereadMemory.limit).map { URL(fileURLWithPath: "/tmp/p\($0).pdf") }
            urls.forEach(PrereadMemory.markClicked)
            #expect(!PrereadMemory.wasClicked(urls[0]))
            #expect(PrereadMemory.wasClicked(urls.last!))
        }
    }
}
