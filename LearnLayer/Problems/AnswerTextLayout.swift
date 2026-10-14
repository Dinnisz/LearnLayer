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
            return splitLatex(trimmed).map { .latex($0) }
        }
        return splitProse(trimmed).map { .prose($0) }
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
            lines = lines.flatMap { $0.components(separatedBy: separator).filter { !$0.isEmpty } }
        }
        return lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
