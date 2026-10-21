//
//  ExamNotation.swift
//  LearnLayer
//

import Foundation

/// The exam's own name for a function, in the formula and in the sentences
/// around it. Portuguese writes sen; English writes sin.
enum ExamNotation {
    static func prefersSen(_ language: String) -> Bool {
        let language = language.lowercased()
        return language.contains("portug") || language.hasPrefix("pt")
    }

    /// `\sin` or `\sen` in LaTeX, matching `language`.
    static func trig(inLatex latex: String, language: String) -> String {
        var text = latex
        if prefersSen(language) {
            text = text.replacingOccurrences(of: #"\\mathrm\{sin\}"#, with: #"\\mathrm{sen}"#, options: .regularExpression)
            text = text.replacingOccurrences(of: #"\\sin(?![A-Za-z])"#, with: #"\\sen"#, options: .regularExpression)
        } else {
            text = text.replacingOccurrences(of: #"\\mathrm\{sen\}"#, with: #"\\mathrm{sin}"#, options: .regularExpression)
            text = text.replacingOccurrences(of: #"\\sen(?![A-Za-z])"#, with: #"\\sin"#, options: .regularExpression)
        }
        return text
    }

    /// The word sen or sin in a sentence, without touching a longer word
    /// ("sinal" stays "sinal").
    static func trig(inProse text: String, language: String) -> String {
        if prefersSen(language) {
            return replacingWord(text, "sin", with: "sen")
        }
        return replacingWord(text, "sen", with: "sin")
    }

    private static func replacingWord(_ text: String, _ word: String, with replacement: String) -> String {
        text.replacingOccurrences(of: #"\b"# + word + #"\b"#, with: replacement, options: .regularExpression)
    }
}
