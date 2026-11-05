//
//  LocalTranscriberSpelling.swift
//  LearnLayer
//

import AppKit

extension LocalTranscriber {
    /// Vision now and then drops the first letter of a line ("ara guardar", "apateira"). A first
    /// word that is not Portuguese, and becomes one with a single letter put in front, gets it.
    /// Everything else is left as Vision read it.
    nonisolated static func restoringFirstLetters(_ lines: [Line]) -> [Line] {
        let checker = NSSpellChecker.shared
        let language = "pt_PT"
        guard checker.availableLanguages.contains(language) else { return lines }
        return lines.map { line in
            guard var first = line.words.first, first.text.count >= 3, first.text.allSatisfy(\.isLetter), first.text.first?.isLowercase == true else { return line }
            let word = first.text
            let missed = checker.checkSpelling(of: word, startingAt: 0, language: language, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
            guard missed.location != NSNotFound else { return line }
            let guesses = checker.guesses(forWordRange: NSRange(location: 0, length: (word as NSString).length), in: word, language: language, inSpellDocumentWithTag: 0) ?? []
            guard let fixed = guesses.first(where: { $0.count == word.count + 1 && $0.dropFirst() == Substring(word) }) else { return line }
            first.text = fixed
            var words = line.words
            words[0] = first
            return Line(text: fixed + line.text.dropFirst(word.count), rect: line.rect, words: words)
        }
    }
}
