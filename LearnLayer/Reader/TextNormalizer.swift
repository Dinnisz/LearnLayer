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

    /// Accented letters that occur in Portuguese (and common European
    /// languages). A dangling accent that would make anything else (Ś, Ć, P̃)
    /// belongs to another letter we can't locate, so it is dropped instead.
    private static let validAccented = Set("áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ")

    /// Word and Equation-editor PDFs use "mathematical italic" letters
    /// (𝑅𝑎𝑏, 𝑓(𝐴, 𝐵)); read them as plain letters. Only that Unicode block is
    /// changed, so x², ½ and subscripts stay as they are.
    static func mathLettersToPlain(_ text: String) -> String {
        var output = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if (0x1D400...0x1D7FF).contains(scalar.value),
               let plain = String(scalar).precomposedStringWithCompatibilityMapping.unicodeScalars.first {
                output.append(plain)
            } else {
                output.append(scalar)
            }
        }
        return String(output)
    }

    static func normalize(_ text: String) -> String {
        let characters = Array(mathLettersToPlain(text))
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
                    let combined = String([letter, mark]).precomposedStringWithCanonicalMapping
                    guard combined.count == 1, let accented = combined.first, validAccented.contains(accented) else {
                        // Not a real accented letter here: drop the stray accent.
                        index += 1
                        continue
                    }
                    // Drop a line break that only separated the accent from its letter.
                    if next > index + 1, result.last?.isWhitespace == false, !result.isEmpty {
                        result.append("\n")
                    }
                    result.append(accented)
                    index = next + 1
                    continue
                }
            }
            // An accent left over with no letter to sit on carries nothing: drop it.
            if accents[character] == nil {
                result.append(character == "ı" ? "i" : character)
            }
            index += 1
        }
        return joiningBrokenLines(result)
            .replacingOccurrences(of: "ϵ", with: "ε")
            .replacingOccurrences(of: "\u{FFFD}", with: "")
            .precomposedStringWithCanonicalMapping
    }

    /// Lines that a typesetter broke inside a word or before a full stop: "automó-\nvel" is
    /// "automóvel", and the "." that a superscript pushed onto a line of its own ("m/s2\n.")
    /// goes back to the line it ends. A hyphen is only taken out between two lowercase
    /// words' letters (two on each side), so "x -\ny" and a list dash stay.
    static func joiningBrokenLines(_ text: String) -> String {
        guard text.contains("\n") else { return text }
        var value = text
        for (pattern, template) in [
            (#"(?<=\p{Ll}{2})[-\x{00AD}\x{2010}\x{2011}][ \t]*\r?\n[ \t]*(?=\p{Ll}{2})"#, ""),
            (#"[ \t]*\r?\n[ \t]*(?=[.,;:!?]+(?:[ \t]|\r?\n|$))"#, ""),
        ] {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            value = regex.stringByReplacingMatches(
                in: value, range: NSRange(location: 0, length: (value as NSString).length), withTemplate: template
            )
        }
        return value
    }
}
