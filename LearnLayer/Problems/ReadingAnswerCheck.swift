//
//  ReadingAnswerCheck.swift
//  LearnLayer
//

import Foundation

/// A fast answer that only points at lines, or that is too short to be an open
/// answer, is sent to the strong model once.
enum ReadingAnswerCheck {
    /// `hasOptions` is a multiple-choice part. Those answers are a letter, not a paragraph.
    static func needsEscalation(answer: String, hasOptions: Bool) -> Bool {
        if hasOptions { return false }
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if citesLinesWithoutContent(trimmed) { return true }
        let words = trimmed.split { !$0.isLetter && !$0.isNumber }.filter { $0.contains(where: \.isLetter) }
        return words.count < 4
    }

    /// "nas linhas 23 a 27" with no quotation and almost no other words.
    private static func citesLinesWithoutContent(_ answer: String) -> Bool {
        let lineWord = #"(?i)\b(linhas?|lines?|versos?|verses?|líneas?|lineas?|zeilen)\b"#
        guard answer.range(of: lineWord, options: .regularExpression) != nil,
              answer.range(of: #"\d"#, options: .regularExpression) != nil else { return false }
        if hasQuotation(answer) { return false }
        let stripped = answer.replacingOccurrences(
            of: #"(?i)\b(linhas?|lines?|versos?|verses?|líneas?|lineas?|zeilen)\s*\d+\s*(?:\s*(?:a|to|–|-|—)\s*\d+)?\b"#,
            with: " ", options: .regularExpression
        )
        let words = stripped.split { !$0.isLetter }.filter { $0.count > 2 }
        return words.count < 8
    }

    private static func hasQuotation(_ answer: String) -> Bool {
        let patterns = [
            #"«[^»]{8,}»"#,
            #"“[^”]{8,}”"#,
            #""[^"]{8,}""#,
            #"'[^']{8,}'"#,
        ]
        return patterns.contains { answer.range(of: $0, options: .regularExpression) != nil }
    }
}
