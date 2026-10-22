//
//  StudyExport.swift
//  LearnLayer
//

import Foundation

/// The file "Export study data" writes.
struct StudyExport: Codable {
    var exportedAt: Date
    var appVersion: String
    var cards: [ReviewCard]
    var subjects: [String: String]
    var examDate: Date?
    var preferredSubject: String?
    var usage: [UsageEntry]

    /// What the export will hold, in numbers, shown before the save panel.
    struct Summary: Equatable {
        var cards: Int
        var exerciseCards: Int
        var documents: Int
        var examDate: Date?
        var preferredSubject: String?

        var isEmpty: Bool { cards == 0 && documents == 0 && examDate == nil && preferredSubject == nil }
    }
}
