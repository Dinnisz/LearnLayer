//
//  AnswerTextLayout.swift
//  LearnLayer
//

import Foundation

/// Splits long written answers into lines that fit a narrow column.
enum AnswerTextLayout {
    /// Parts for display: prose chunks and LaTeX lines, in order.
    enum Piece: Equatable {
        case prose(String)
        case latex(String)
    }

    /// Breaks one answer string into display pieces. Splits on `;`, on part labels
    /// such as `(a)`, and before implication arrows (`⇒`, `=>`, `→`).
    static func pieces(from text: String) -> [Piece] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if trimmed.contains("\\") || trimmed.contains("^{") || trimmed.contains("_") {
            // Each `\\` row on its own line; a row of words with only plain
            // maths between them is written out, the rest stays typeset.
            return latexRows(LatexText.undoubledCommands(trimmed)).flatMap { row -> [Piece] in
                if isWordsRow(row) {
                    let words = tidiedWords(LatexText.unicode(row))
                    return words.isEmpty ? [] : [.prose(words)]
                }
                return splitLatex(row).map { .latex($0) }
            }
        }
        return splitProse(trimmed).map { .prose($0) }
    }

    /// Rows split at top-level `\\`, except inside an environment (a table or
    /// cases keep their rows together).
    private static func latexRows(_ latex: String) -> [String] {
        guard !latex.contains("\\begin") else { return [latex] }
        return latex.components(separatedBy: "\\\\")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Words in \text{…} and nothing outside them that Unicode can't write
    /// faithfully: no scripts, fractions, roots or limits ("0 \text{ e } +\infty").
    static func isWordsRow(_ latex: String) -> Bool {
        let textGroup = #"\\(?:text|textbf|textit|mathrm)\{[^{}]*\}"#
        guard latex.range(of: textGroup, options: .regularExpression) != nil else { return false }
        var rest = latex.replacingOccurrences(of: textGroup, with: "", options: .regularExpression)
        rest = rest.replacingOccurrences(
            of: #"\\(?:infty|pi|to|cdot|times|le|leq|ge|geq|neq|ne|approx|pm|in|notin|quad|qquad|alpha|beta|theta|lambda|mu|sigma|Rightarrow|Leftrightarrow)(?![A-Za-z])|\\[ ,;:!]"#,
            with: "", options: .regularExpression)
        return rest.range(of: #"[\\^_{}]"#, options: .regularExpression) == nil
    }

    /// A written-out row reads as a sentence: "x = −1", and no clause mark
    /// left at the end ("(i) Não;").
    private static func tidiedWords(_ words: String) -> String {
        var text = words.replacingOccurrences(of: #"\s*(?<![<>!=])=(?!=)\s*"#, with: " = ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"[;,]\s*$"#, with: "", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// Lines set in the body font rather than the maths italic: long prose,
    /// or a part answered in words ("(i) Não", "(iv) 0 e e").
    static func isProseLine(_ line: String) -> Bool {
        LatexText.isProsePlain(line)
            || line.range(of: #"^\([a-z]{1,4}\)\s"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func splitProse(_ text: String) -> [String] {
        var chunks = [text]
        for separator in [";", " ⇒ ", " => ", " → ", " -> "] {
            chunks = chunks.flatMap { $0.split(separator: separator, omittingEmptySubsequences: false).map(String.init) }
        }
        chunks = chunks.flatMap { splitPartLabels($0) }
        return chunks.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func splitPartLabels(_ text: String) -> [String] {
        let pattern = #"(?<=\)|\])\s*(?=\([a-z]\))"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [text] }
        let ns = text as NSString
        var parts: [String] = []
        var start = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let range = match.range
            if range.location > start {
                parts.append(ns.substring(with: NSRange(location: start, length: range.location - start)))
            }
            start = range.location
        }
        if start < ns.length { parts.append(ns.substring(from: start)) }
        return parts.isEmpty ? [text] : parts
    }

    private static func splitLatex(_ text: String) -> [String] {
        var lines = [text]
        for separator in [";", " \\Rightarrow ", " \\Rightarrow", " \\implies ", " \\to "] {
            lines = lines.flatMap { topLevelComponents($0, separatedBy: separator) }
        }
        return lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Splits only outside braces, so `\text{(i) Não;}` stays one group.
    private static func topLevelComponents(_ text: String, separatedBy separator: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        var index = text.startIndex
        while index < text.endIndex {
            if depth == 0, text[index...].hasPrefix(separator) {
                parts.append(current)
                current = ""
                index = text.index(index, offsetBy: separator.count)
                continue
            }
            let character = text[index]
            if character == "{" { depth += 1 }
            if character == "}" { depth = max(0, depth - 1) }
            current.append(character)
            index = text.index(after: index)
        }
        parts.append(current)
        return parts.filter { !$0.isEmpty }
    }
}
