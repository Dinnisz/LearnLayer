//
//  SpokenText.swift
//  LearnLayer
//

import Foundation

/// Words that can be spoken. A model sometimes leaves Markdown or LaTeX in
/// `spoken`; the speaker would read the marks. This removes them. Formulas
/// stay in the drawing commands. A second pass changes nothing.
enum SpokenText {
    /// Plain speech, capped at what the chosen speech model will accept.
    static func forSpeech(_ text: String, model: String = SpeechPrice.defaultModel) -> String {
        let spoken = SpeechMarkers.extract(sanitize(text)).spoken
        return SpeechPrice.billedText(spoken, model: model)
    }

    static func sanitize(_ text: String) -> String {
        var value = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        value = replace(value, #"```[\s\S]*?```"#, " ")
        value = unwrapTextCommands(value)
        value = replace(value, #"\$\$[\s\S]*?\$\$"#, " ")
        value = replace(value, #"\\\[[\s\S]*?\\\]"#, " ")
        value = replace(value, #"\\\([\s\S]*?\\\)"#, " ")
        value = replace(value, #"\$[^$\n]*\$"#, " ")
        value = replace(value, #"\\(\#(greekNames))(?![A-Za-z])"#, " $1 ")
        value = stripLatexCommands(value)
        value = replace(value, #"!\[[^\]]*\]\([^)]*\)"#, " ")
        value = replace(value, #"\[([^\]]*)\]\([^)]*\)"#, "$1")
        value = stripLines(value)
        value = stripEmphasis(value)
        value = replace(value, #"[_*#`~|${}\\^]"#, " ")
        value = replace(value, #"\s+"#, " ")
        value = replace(value, #"\s+([.,!?;:…])"#, "$1")
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `\text{O } \Delta t \text{ é o intervalo}` is prose wrapped in LaTeX: the words are kept.
    private static func unwrapTextCommands(_ text: String) -> String {
        var text = text
        let pattern = #"\\(?:text|textrm|textbf|textit|textsf|texttt|textnormal|mathrm|mathbf|mathit|mathsf|emph|mbox|operatorname)\*?\s*\{([^{}]*)\}"#
        for _ in 0..<4 {
            let next = replace(text, pattern, "$1")
            if next == text { break }
            text = next
        }
        return text
    }

    /// A Greek letter written as a bare command outside math is said by its name: `\Delta t` is "Delta t".
    private static let greekNames = [
        "alpha", "beta", "gamma", "delta", "epsilon", "varepsilon", "zeta", "eta", "theta", "vartheta", "iota", "kappa",
        "lambda", "mu", "nu", "xi", "pi", "rho", "sigma", "tau", "upsilon", "phi", "varphi", "chi", "psi", "omega",
        "Gamma", "Delta", "Theta", "Lambda", "Xi", "Pi", "Sigma", "Upsilon", "Phi", "Psi", "Omega",
    ].sorted { $0.count > $1.count }.joined(separator: "|")

    /// `\frac{1}{2}` and `\sqrt{\frac{1}{2}}`, innermost braces first.
    private static func stripLatexCommands(_ text: String) -> String {
        var text = text
        for _ in 0..<8 {
            let next = replace(text, #"\\[A-Za-z]+(?:\s*\{[^{}]*\})*"#, " ")
            if next == text { break }
            text = next
        }
        return text
    }

    /// Headings, quotes, lists, and table rules. A table cell keeps its words.
    private static func stripLines(_ text: String) -> String {
        text.components(separatedBy: "\n").map { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if isRule(trimmed) { return "" }
            var line = replace(line, #"^[ \t]{0,3}#{1,6}[ \t]+"#, "")
            line = replace(line, #"^[ \t]*>[ \t]?"#, "")
            line = replace(line, #"^[ \t]*(?:[-*+•]|\d{1,3}[.)])[ \t]+"#, "")
            return line.replacingOccurrences(of: "|", with: " ")
        }.joined(separator: "\n")
    }

    private static func isRule(_ trimmed: String) -> Bool {
        guard trimmed.contains("-") || trimmed.contains("|") else { return false }
        return trimmed.unicodeScalars.allSatisfy { scalar in
            scalar == "|" || scalar == "-" || scalar == ":" || scalar == " " || scalar == "\t"
        }
    }

    private static func stripEmphasis(_ text: String) -> String {
        var text = text
        let patterns = [
            #"\*\*([^*]+)\*\*"#,
            #"__([^_]+)__"#,
            #"(?<![A-Za-z0-9])\*([^*\n]+)\*(?![A-Za-z0-9])"#,
            #"(?<![A-Za-z0-9])_([^_\n]+)_(?![A-Za-z0-9])"#,
        ]
        for _ in 0..<6 {
            let before = text
            for pattern in patterns {
                text = replace(text, pattern, "$1")
            }
            if text == before { break }
        }
        return text
    }

    private static func replace(_ text: String, _ pattern: String, _ template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
