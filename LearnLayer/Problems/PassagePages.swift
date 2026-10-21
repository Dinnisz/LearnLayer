//
//  PassagePages.swift
//  LearnLayer
//

import Foundation

/// Which PDF pages a question needs, besides the rules that look at captions.
/// Page numbers in the text are 1-based, as printed ("páginas 2 e 3").
enum PassagePages {
    /// Indexes to send, including the question's own page. A comparison of two
    /// texts also includes the previous page, where the other excerpt is printed.
    static func indexesToSend(questionIndex: Int, pageCount: Int, text: String) -> [Int] {
        guard pageCount > 0, questionIndex >= 0, questionIndex < pageCount else { return [] }
        let extras = extraIndexes(questionIndex: questionIndex, pageCount: pageCount, text: text)
        return (extras + [questionIndex]).sorted()
    }

    /// 0-based indexes of pages other than the question's own.
    static func extraIndexes(questionIndex: Int, pageCount: Int, text: String) -> [Int] {
        var extra: [Int] = []
        func add(_ found: Int) {
            guard found >= 0, found < pageCount, found != questionIndex, !extra.contains(found), extra.count < 2 else { return }
            extra.append(found)
        }
        for number in referencedPageNumbers(in: text) {
            add(number - 1)
        }
        // Port 639 item 2 is printed on page 3; Memorial do Convento is on page 2.
        if RouteDecision.comparesTwoTexts(text) {
            add(questionIndex - 1)
        }
        return extra
    }

    /// "páginas 2 e 3", "pages 2-3", "page 2". "14 Páginas" and "linhas 11 a 16" are not.
    static func referencedPageNumbers(in text: String) -> [Int] {
        let folded = fold(text)
        let pattern = #"\b(?:paginas?|pages?|pp\.)\s+(\d{1,3})(?:\s*(?:e|and|y|et|und|,|a|to|-|–|—)\s*(\d{1,3}))?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(folded.startIndex..., in: folded)
        var numbers: [Int] = []
        for match in regex.matches(in: folded, range: range) {
            guard match.numberOfRanges > 1, let startRange = Range(match.range(at: 1), in: folded),
                  let start = Int(folded[startRange]), (1...200).contains(start) else { continue }
            var end = start
            if match.numberOfRanges > 2, let endRange = Range(match.range(at: 2), in: folded),
               let value = Int(folded[endRange]), value >= start, value - start <= 3 {
                end = value
            }
            for number in start...end where !numbers.contains(number) {
                numbers.append(number)
            }
        }
        return numbers
    }

    private static func fold(_ text: String) -> String {
        let stripped = String(text.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !CharacterSet.nonBaseCharacters.contains($0)
        })
        return stripped
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
            .lowercased()
    }
}
