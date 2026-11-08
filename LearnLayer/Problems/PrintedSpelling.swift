//
//  PrintedSpelling.swift
//  LearnLayer
//

import Foundation

/// A reading of the picture keeps the words as the page prints them: a model that writes «polinômio» (pt-BR)
/// for the printed «polinómio» (pt-PT) has its accents put back from the page's own text. The text layer may
/// have its words glued and its accents read through the wrong code page («ecalculeopolinÛmiocaracterÌstico»):
/// both are undone before the words are looked up.
nonisolated enum PrintedSpelling {
    /// `text` (prose with `$…$` maths) with each accented word spelled as `printed` spells it, when the page has
    /// that word with other accents and nowhere as the reading writes it. Maths is left alone.
    static func keeping(_ text: String, printed: String) -> String {
        let source = Array(repairedCodePage(printed))
        let folded = source.map(fold)
        guard !folded.isEmpty else { return text }
        var segments = text.components(separatedBy: "$")
        for index in stride(from: 0, to: segments.count, by: 2) {
            segments[index] = respelled(segments[index], source: source, folded: folded)
        }
        return segments.joined(separator: "$")
    }

    /// A text layer whose accents were read as Mac OS Roman though the font gives them as Latin-1
    /// («combinaÁ„o», «polinÛmio»), read back as Latin-1 («combinação», «polinómio»). Other text is unchanged.
    static func repairedCodePage(_ text: String) -> String {
        guard text.range(of: #"\p{Ll}[ÀÁÂÃÈÉÊÌÍÒÓÔÕÙÚÛ„]"#, options: .regularExpression) != nil else { return text }
        return String(text.map { character -> Character in
            guard !character.isASCII, let data = String(character).data(using: .macOSRoman), data.count == 1,
                  let latin = String(data: data, encoding: .isoLatin1), latin.count == 1 else { return character }
            return Character(latin)
        })
    }

    private static func respelled(_ prose: String, source: [Character], folded: [Character]) -> String {
        guard let words = try? NSRegularExpression(pattern: #"\p{L}{4,}"#) else { return prose }
        var result = prose
        let matches = words.matches(in: prose, range: NSRange(prose.startIndex..., in: prose))
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            let word = String(result[range])
            guard word.contains(where: { !$0.isASCII }), let printed = printedSpelling(of: word, source: source, folded: folded)
            else { continue }
            result.replaceSubrange(range, with: printed)
        }
        return result
    }

    /// How the page spells `word` with other accents (same letters, same case), when it never spells it as `word`.
    private static func printedSpelling(of word: String, source: [Character], folded: [Character]) -> String? {
        let letters = Array(word)
        let target = letters.map(fold)
        guard target.count <= folded.count else { return nil }
        var found: String?
        for start in 0...(folded.count - target.count) where Array(folded[start..<start + target.count]) == target {
            let candidate = Array(source[start..<start + target.count])
            if candidate == letters { return nil }
            guard found == nil, candidate.contains(where: { !$0.isASCII }),
                  zip(candidate, letters).allSatisfy({ $0.isUppercase == $1.isUppercase }) else { continue }
            found = String(candidate)
        }
        return found
    }

    /// One character, lower case and without its accent; itself when that would not be one character.
    private static func fold(_ character: Character) -> Character {
        let plain = String(character).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
        return plain.count == 1 ? Character(plain) : character
    }
}

nonisolated extension QuestionTranscription {
    /// Its prose spelled as the page prints it (`PrintedSpelling`); formulas, figures and captions unchanged.
    func keepingSpelling(of printed: String) -> QuestionTranscription {
        guard !printed.isEmpty else { return self }
        var copy = self
        copy.blocks = blocks.map { block in
            guard block.type == "text", let text = block.text else { return block }
            var block = block
            block.text = PrintedSpelling.keeping(text, printed: printed)
            return block
        }
        return copy
    }
}
