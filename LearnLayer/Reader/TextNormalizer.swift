//
//  TextNormalizer.swift
//  LearnLayer
//

import Foundation

/// Repairs text read from LaTeX PDFs, whose text layer often stores accents
/// as separate characters before the letter ("Dura¸c˜ao", "el´ectrica",
/// "´\nE"), so the model and the student see "Duração", "eléctrica", "É".
enum TextNormalizer {
    /// Spacing accents and the combining marks they stand for.
    private static let accents: [Character: Character] = [
        "´": "\u{0301}", "`": "\u{0300}", "˜": "\u{0303}", "ˆ": "\u{0302}",
        "¸": "\u{0327}", "¨": "\u{0308}", "˚": "\u{030A}", "ˇ": "\u{030C}",
    ]

    static func normalize(_ text: String) -> String {
        let characters = Array(text)
        var result = ""
        result.reserveCapacity(characters.count)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if let mark = accents[character] {
                // The accented letter is next, sometimes after a line break.
                var next = index + 1
                while next < characters.count, characters[next].isWhitespace, next - index <= 2 { next += 1 }
                if next < characters.count, characters[next].isLetter {
                    var letter = characters[next]
                    if letter == "ı" { letter = "i" } // dotless i under an accent
                    // Drop a line break that only separated the accent from its letter.
                    if next > index + 1, result.last?.isWhitespace == false, !result.isEmpty {
                        result.append("\n")
                    }
                    result.append(contentsOf: String([letter, mark]).precomposedStringWithCanonicalMapping)
                    index = next + 1
                    continue
                }
            }
            result.append(character == "ı" ? "i" : character)
            index += 1
        }
        return result
            .replacingOccurrences(of: "ϵ", with: "ε")
            .precomposedStringWithCanonicalMapping
    }
}
