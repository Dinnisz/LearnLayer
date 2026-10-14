//
//  NoteMath.swift
//  LearnLayer
//

import Foundation

/// A step note is a sentence with maths inside it ("e³⁻ˣ > 1", "f' < 0 em
/// ]−∞, 0["). The maths is split out so it can be typeset; the words stay text.
enum NoteMath {
    struct Piece: Equatable {
        var isMath: Bool
        var text: String
    }

    static func pieces(_ note: String) -> [Piece] {
        let chars = Array(note)
        guard !chars.isEmpty else { return [] }
        var math = Array(repeating: false, count: chars.count)
        markLatex(chars, &math)
        markSuperscripts(chars, &math)
        markIntervals(chars, &math)
        markRelations(chars, &math)
        markConnectors(chars, &math)
        return grouped(chars, math)
    }

    /// The math piece as LaTeX: superscripts become `^{}`, ∞ becomes `\infty`.
    static func latex(_ math: String) -> String {
        var output = ""
        var supers = ""
        func flushSupers() {
            guard !supers.isEmpty else { return }
            output += "^{" + supers + "}"
            supers = ""
        }
        let superMap: [Character: Character] = [
            "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9",
            "⁺": "+", "⁻": "-", "⁼": "=", "⁽": "(", "⁾": ")", "ⁿ": "n", "ⁱ": "i", "ˣ": "x",
        ]
        for character in math {
            if let mapped = superMap[character] {
                supers.append(mapped)
                continue
            }
            flushSupers()
            switch character {
            case "−", "–": output.append("-")
            case "∞": output += "\\infty"
            case "·", "×": output += "\\cdot "
            case "≤": output += "\\leq "
            case "≥": output += "\\geq "
            case "≠": output += "\\neq "
            case "⊂": output += "\\subset "
            case "⊃": output += "\\supset "
            case "⊆": output += "\\subseteq "
            case "⊇": output += "\\supseteq "
            case "∈": output += "\\in "
            case "∉": output += "\\notin "
            case "∪": output += "\\cup "
            case "∩": output += "\\cap "
            case "′": output.append("'")
            case "≈": output += "\\approx "
            case "≃": output += "\\simeq "
            default: output.append(character)
            }
        }
        flushSupers()
        return output
    }

    // MARK: Finding the maths

    private static func markLatex(_ chars: [Character], _ math: inout [Bool]) {
        var index = 0
        while index < chars.count {
            if chars[index] == "\\" {
                math[index] = true
                index += 1
                while index < chars.count, chars[index].isLetter {
                    math[index] = true
                    index += 1
                }
                if index < chars.count, chars[index] == "{" { index = markBrace(chars, &math, from: index) }
                continue
            }
            if (chars[index] == "^" || chars[index] == "_"), index + 1 < chars.count, chars[index + 1] == "{" {
                if index > 0 { math[index - 1] = true }
                math[index] = true
                index = markBrace(chars, &math, from: index + 1)
                continue
            }
            index += 1
        }
    }

    private static func markBrace(_ chars: [Character], _ math: inout [Bool], from start: Int) -> Int {
        var index = start
        var level = 0
        while index < chars.count {
            math[index] = true
            if chars[index] == "{" { level += 1 }
            if chars[index] == "}" {
                level -= 1
                index += 1
                if level == 0 { break }
                continue
            }
            index += 1
        }
        return index
    }

    private static func markSuperscripts(_ chars: [Character], _ math: inout [Bool]) {
        for index in chars.indices where isSuperscript(chars[index]) {
            math[index] = true
            var base = index - 1
            while base >= 0, isSuperscript(chars[base]) { base -= 1 }
            if base >= 0, chars[base].isLetter || chars[base].isNumber { math[base] = true }
        }
    }

    private static func markIntervals(_ chars: [Character], _ math: inout [Bool]) {
        var index = 0
        while index < chars.count {
            guard chars[index] == "]" || chars[index] == "[" else { index += 1; continue }
            var end = index + 1
            var comma = false
            var closed = false
            while end < chars.count, end < index + 24 {
                let character = chars[end]
                // "]−∞, 3]" closes on "]" and "[−1, 0]" closes on "]".
                // Either bracket ends the interval once a comma has been seen.
                if character == "[" || character == "]" {
                    if comma { closed = true }
                    break
                }
                if character == "," || character == ";" { comma = true; end += 1; continue }
                if character.isNumber || character == " " || character == "−" || character == "-"
                    || character == "+" || character == "∞" || character == "." {
                    end += 1
                    continue
                }
                break
            }
            if closed, end > index + 1 {
                for mark in index...end { math[mark] = true }
                index = end + 1
            } else {
                index += 1
            }
        }
    }

    /// ⊂, ∈ and the spaces around them stay in the formula, so "[−1, 0] ⊂ ]−∞, 3]"
    /// is one piece instead of a stack of lines.
    private static func markConnectors(_ chars: [Character], _ math: inout [Bool]) {
        let connectors: Set<Character> = ["⊂", "⊃", "⊆", "⊇", "∈", "∉", "∪", "∩"]
        for index in chars.indices where connectors.contains(chars[index]) {
            math[index] = true
            var neighbor = index - 1
            while neighbor >= 0, chars[neighbor] == " " { math[neighbor] = true; neighbor -= 1 }
            neighbor = index + 1
            while neighbor < chars.count, chars[neighbor] == " " { math[neighbor] = true; neighbor += 1 }
        }
    }

    private static func markRelations(_ chars: [Character], _ math: inout [Bool]) {
        let operators: Set<Character> = ["<", ">", "=", "≤", "≥", "≠", "≈", "≃"]
        for index in chars.indices where operators.contains(chars[index]) {
            math[index] = true
            expand(chars, &math, from: index, direction: -1)
            expand(chars, &math, from: index, direction: 1)
        }
    }

    private static func expand(_ chars: [Character], _ math: inout [Bool], from start: Int, direction: Int) {
        var index = start + direction
        while index >= 0, index < chars.count {
            let character = chars[index]
            if character == " " {
                let next = index + direction
                if next >= 0, next < chars.count, continues(chars[next]) {
                    math[index] = true
                    index = next
                    continue
                }
                break
            }
            // "20,09" is one number. A comma before a word stays with the sentence.
            if character == "," {
                let next = index + direction
                if next >= 0, next < chars.count, chars[next].isNumber {
                    math[index] = true
                    index = next
                    continue
                }
                break
            }
            if character.isLetter, neighborIsLetter(chars, index, direction: direction) { break }
            // "e" and "o" after an operand stay prose (" > 1 e o segundo").
            // The operand itself stays in the formula ("e > 2", "e³ > 4").
            if character.isLetter, !neighborIsLetter(chars, index, direction: direction),
               "eoy".contains(String(character).lowercased()) {
                let other = index + direction
                let glued = other >= 0 && other < chars.count
                    && (chars[other] == "'" || chars[other] == "′" || isSuperscript(chars[other]))
                if !glued, operandAlready(chars, relation: start, index: index) { break }
            }
            if isToken(character) || character == "'" || character == "′" || isSuperscript(character)
                || character == "{" || character == "}" || character == "^" || character == "_"
                || character == "(" || character == ")" {
                math[index] = true
                index += direction
                continue
            }
            break
        }
    }

    /// A number or a letter already sits between the relation and `index`,
    /// so the letter at `index` is the next word, not the operand.
    private static func operandAlready(_ chars: [Character], relation: Int, index: Int) -> Bool {
        let step = index > relation ? 1 : -1
        var cursor = relation + step
        while cursor != index && cursor >= 0 && cursor < chars.count {
            let character = chars[cursor]
            if character.isNumber || character.isLetter || isSuperscript(character) { return true }
            cursor += step
        }
        return false
    }

    private static func neighborIsLetter(_ chars: [Character], _ index: Int, direction: Int) -> Bool {
        let next = index + direction
        return next >= 0 && next < chars.count && chars[next].isLetter
    }

    private static func continues(_ character: Character) -> Bool {
        isToken(character) || character == "'" || character == "′"
            || character == "(" || character == ")" || character == "{" || character == "}"
    }

    private static func isToken(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "−" || character == "-" || character == "+"
            || character == "∞" || character == "/" || character == "·" || isSuperscript(character)
    }

    private static func isSuperscript(_ character: Character) -> Bool {
        "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾ⁿⁱˣ".contains(character)
    }

    private static func grouped(_ chars: [Character], _ math: [Bool]) -> [Piece] {
        var pieces: [Piece] = []
        var current = ""
        var currentIsMath = math[0]
        for index in chars.indices {
            if math[index] != currentIsMath, !current.isEmpty {
                append(current, isMath: currentIsMath, to: &pieces)
                current = ""
            }
            currentIsMath = math[index]
            current.append(chars[index])
        }
        append(current, isMath: currentIsMath, to: &pieces)
        return absorbPunctuation(pieces)
    }

    /// The formula says the same thing as the note once short glue words
    /// ("é", "em") are ignored, so the two are not drawn on top of each other.
    static func sameSentence(_ formula: String, _ note: String) -> Bool {
        let left = reduced(formula)
        let right = reduced(note)
        guard left.count >= 8 else { return false }
        return right.range(of: left, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// Whitespace and words of one or two letters dropped, so "g é contínua em"
    /// and "g contínua em" compare as the same phrase.
    private static func reduced(_ text: String) -> String {
        let stripped = text.replacingOccurrences(of: #"\b\p{L}{1,2}\b"#, with: "", options: .regularExpression)
        return stripped.filter { !$0.isWhitespace }
    }

    /// A comma or a period is not its own line. ", pois…" stays with the
    /// formula it follows, and a sentence's final "." does not wrap alone.
    private static func absorbPunctuation(_ pieces: [Piece]) -> [Piece] {
        var result: [Piece] = []
        for piece in pieces {
            let trimmed = piece.text.trimmingCharacters(in: .whitespaces)
            if !result.isEmpty, !trimmed.isEmpty, trimmed.allSatisfy({ ".,;:".contains($0) }) {
                result[result.count - 1].text += trimmed
                continue
            }
            guard !piece.isMath, let last = result.indices.last else {
                result.append(piece)
                continue
            }
            let lead = piece.text.prefix { ".,;:".contains($0) || $0 == " " }
            guard lead.contains(where: { ".,;:".contains($0) }) else {
                result.append(piece)
                continue
            }
            result[last].text += lead.filter { ".,;:".contains($0) }
            let rest = String(piece.text.dropFirst(lead.count))
            if !rest.trimmingCharacters(in: .whitespaces).isEmpty {
                result.append(Piece(isMath: false, text: rest))
            }
        }
        return result
    }

    private static func append(_ text: String, isMath: Bool, to pieces: inout [Piece]) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        if isMath {
            pieces.append(Piece(isMath: true, text: trimmed))
        } else if let last = pieces.last, !last.isMath {
            pieces[pieces.count - 1].text += text
        } else {
            pieces.append(Piece(isMath: false, text: text))
        }
    }
}
