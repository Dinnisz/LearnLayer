//
//  ReviewCard.swift
//  LearnLayer
//

import Foundation

/// An equation the student has explained, or an exam question they worked
/// on, scheduled for spaced repetition.
struct ReviewCard: Codable, Identifiable {
    var id = UUID()
    var equationText: String
    var subject: String
    /// The topic within the subject ("Lei de Gauss"), when the tutor named one.
    var topic: String?
    var documentName: String
    var pageIndex: Int
    /// The explanation as the tutor gave it, reused when reviewing (equations).
    var script: ExplanationScript?
    /// The question's label (I.2, 3(a)) and its solution (exam questions).
    var questionLabel: String?
    var solution: ProblemSolution.Part?
    var created = Date()
    var due: Date
    /// Days until the next review after a correct answer.
    var interval: Double = 0
    var ease: Double = 2.5
    var repetitions = 0
    var lapses = 0
    /// How the student did each time: the first explanation and every review.
    var history: [Grade] = []

    enum Grade: String, Codable, CaseIterable {
        case again, hard, good, easy
    }

    /// SM-2 style scheduling: forgetting resets the card, remembering
    /// stretches the gap by the card's ease.
    mutating func record(_ grade: Grade, now: Date = Date()) {
        history.append(grade)
        switch grade {
        case .again:
            repetitions = 0
            lapses += 1
            interval = 0
            ease = max(1.3, ease - 0.2)
            due = now.addingTimeInterval(10 * 60)
            return
        case .hard:
            interval = max(1, interval * 1.2)
            ease = max(1.3, ease - 0.15)
        case .good:
            interval = repetitions == 0 ? 1 : repetitions == 1 ? 3 : interval * ease
        case .easy:
            interval = repetitions == 0 ? 3 : max(4, interval * ease * 1.3)
            ease += 0.15
        }
        repetitions += 1
        due = now.addingTimeInterval(interval * 24 * 60 * 60)
    }

    /// Due before the end of today counts as a review for today.
    func isDue(on day: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let endOfDay = calendar.dateInterval(of: .day, for: day)?.end else { return due <= day }
        return due < endOfDay
    }
}
