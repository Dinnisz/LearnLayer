//
//  AnswerLines.swift
//  LearnLayer
//

import Foundation

/// A long answer is one formula image, and a narrow stage scales that image
/// until it is barely larger than the question. Clauses on their own lines
/// each fit at the size they were asked for.
enum AnswerLines {
    static func clauses(_ latex: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        var index = latex.startIndex
        while index < latex.endIndex {
            let character = latex[index]
            if character == "{" {
                depth += 1
                current.append(character)
                index = latex.index(after: index)
                continue
            }
            if character == "}" {
                depth = max(0, depth - 1)
                current.append(character)
                index = latex.index(after: index)
                continue
            }
            if depth == 0, character == ";" {
                // A semicolon at the top level ends a clause ("[0,3]; \min").
                let piece = current.trimmingCharacters(in: .whitespaces)
                if !piece.isEmpty { parts.append(piece) }
                current = ""
                index = skipSpacing(latex, from: latex.index(after: index))
                continue
            }
            if depth == 0, character == "\\", let next = partBreak(latex, at: index) {
                // `\quad \text{(ii) …}`: the next part starts on its own line.
                let piece = current.trimmingCharacters(in: .whitespaces)
                if !piece.isEmpty { parts.append(piece) }
                current = ""
                index = next
                continue
            }
            if depth == 0, character == ",", isClauseBreak(latex, at: index) {
                let piece = current.trimmingCharacters(in: .whitespaces)
                if !piece.isEmpty { parts.append(piece) }
                current = ""
                index = skipSpacing(latex, from: latex.index(after: index))
                continue
            }
            current.append(character)
            index = latex.index(after: index)
        }
        let piece = current.trimmingCharacters(in: .whitespaces)
        if !piece.isEmpty { parts.append(piece) }
        let usable = parts.filter { !$0.isEmpty }
        return usable.count > 1 ? usable : [latex]
    }

    /// A comma starts a new clause when LaTeX spacing follows it (`,\ \text`).
    /// A comma inside a number or an interval does not.
    private static func isClauseBreak(_ latex: String, at mark: String.Index) -> Bool {
        guard latex[mark] == "," else { return true }
        var index = latex.index(after: mark)
        while index < latex.endIndex, latex[index] == " " { index = latex.index(after: index) }
        guard index < latex.endIndex, latex[index] == "\\" else { return false }
        let next = latex.index(after: index)
        guard next < latex.endIndex else { return true }
        let character = latex[next]
        return character == " " || character == "\\" || character == "," || character == ";"
    }

    /// A `\quad` or `\qquad` followed by a part label in words
    /// (`\quad \text{(iii) …`) ends a clause. Returns where the label starts.
    private static func partBreak(_ latex: String, at mark: String.Index) -> String.Index? {
        latex.range(of: #"^\\q?quad(?![A-Za-z])\s*(?=\\text\{\s*\([a-z]{1,4}\))"#,
                    options: [.regularExpression, .caseInsensitive],
                    range: mark..<latex.endIndex)?.upperBound
    }

    private static func skipSpacing(_ latex: String, from start: String.Index) -> String.Index {
        var index = start
        while index < latex.endIndex {
            if latex[index] == " " {
                index = latex.index(after: index)
                continue
            }
            if latex[index] == "\\" {
                let next = latex.index(after: index)
                if next < latex.endIndex, latex[next].isLetter { break }
                index = next < latex.endIndex ? latex.index(after: next) : next
                continue
            }
            break
        }
        return index
    }
}
