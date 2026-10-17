//
//  QuestionText.swift
//  LearnLayer
//

import Foundation

/// The question line shown on the stage. PDF text is kept when it reads
/// cleanly. A broken interval (`[-1, 0]` extracted as `, 1 0- 6@ ,` or
/// `@- 6 10, ,`) is replaced by the solver's own sentence, which was read
/// from the page image.
enum QuestionText {
    /// "2.1." / "2.3." at the start of a line. The trailing period may be
    /// glued to the next glyph (`2.3.@- 6 10, ,`). "2.3.1" is not a part.
    static let decimalPartExpression = try! NSRegularExpression(
        pattern: #"(?m)^[ \t]*((\d{1,2})\.\d{1,2}\.)(?!\d)"#
    )

    /// Decimal item labels in reading order, without the trailing period ("2.3").
    static func decimalPartLabels(in text: String) -> [String] {
        let string = text as NSString
        return decimalPartExpression.matches(in: text, range: NSRange(location: 0, length: string.length)).map { match in
            String(string.substring(with: match.range(at: 1)).dropLast())
        }
    }

    static func displayed(extracted: String, asks: String?) -> String {
        guard isGarbledMath(extracted), let asks else { return extracted }
        let clean = asks.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !isGarbledMath(clean) else { return extracted }
        if let label = leadingLabel(extracted), !fold(clean).hasPrefix(fold(label)) {
            return "\(label) \(clean)"
        }
        return clean
    }

    /// `@` standing in for a bracket, next to digits: the text layer's maths
    /// did not survive extraction.
    static func isGarbledMath(_ text: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: #"(?<![A-Za-z])@(?![A-Za-z])"#, options: []) else { return false }
        let range = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: range) {
            guard let span = Range(match.range, in: text) else { continue }
            let around = window(text, around: span)
            if around.contains(where: \.isNumber) { return true }
        }
        return false
    }

    /// "2.3." or "I.1" at the start of the extracted line, kept in front of the ask.
    static func leadingLabel(_ text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"^\s*((?:\d{1,2}\.\d{1,2}\.?)|(?:[IVX]+\.\d+\)?)|(?:\d{1,2}[\.\)]))"#),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func window(_ text: String, around span: Range<String.Index>) -> String {
        let start = text.index(span.lowerBound, offsetBy: -6, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(span.upperBound, offsetBy: 6, limitedBy: text.endIndex) ?? text.endIndex
        return String(text[start..<end])
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
