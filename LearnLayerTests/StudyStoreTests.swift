import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct StudyStoreTests {
    @Test func setSubjectOverwritesTheInferredName() {
        let store = StudyStore(fileURL: Self.temporaryURL())
        store.noteSubject("Physics", forDocument: "paper.pdf")
        #expect(store.subjects["paper.pdf"] == "Physics")
        store.setSubject("Physics and Chemistry A", forDocument: "paper.pdf")
        #expect(store.subjects["paper.pdf"] == "Physics and Chemistry A")
        #expect(store.currentSubject == "Physics and Chemistry A")
    }

    @Test func noteSubjectDoesNotOverwriteAManualName() {
        let store = StudyStore(fileURL: Self.temporaryURL())
        store.setSubject("Portuguese", forDocument: "paper.pdf")
        store.noteSubject("Literature", forDocument: "paper.pdf")
        #expect(store.subjects["paper.pdf"] == "Portuguese")
    }

    @Test func examDateRoundTripsAndCountsDays() {
        let url = Self.temporaryURL()
        let store = StudyStore(fileURL: url)
        let exam = Calendar.current.date(byAdding: .day, value: 5, to: Date())!
        store.setExamDate(exam)
        #expect(store.daysUntilExam() == 5)

        let loaded = StudyStore(fileURL: url)
        #expect(loaded.daysUntilExam() == 5)
    }

    @Test func todayQueueListsADueCardAndAWeakSpot() {
        let store = StudyStore(fileURL: Self.temporaryURL())
        var card = ReviewCard(
            equationText: "f'(x) = 0",
            subject: "Mathematics A",
            topic: "Monotony",
            documentName: "mat.pdf",
            pageIndex: 0,
            due: Date()
        )
        card.record(.hard)
        card.due = Date()
        store.testingInsert(card)

        let queue = store.todayQueue()
        #expect(queue.contains { if case .review = $0 { true } else { false } })
        #expect(store.weakSpots.first?.topic == "Monotony")
        #expect(store.subjectStats.first?.name == "Mathematics A")
    }

    private static func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("StudyStoreTests-\(UUID().uuidString).json")
    }
}
