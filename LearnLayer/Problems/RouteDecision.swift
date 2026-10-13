//
//  RouteDecision.swift
//  LearnLayer
//

import Foundation

/// Which questions start on the fast model. The fast model is only for a
/// question the text itself shows to be reading: a passage, a commentary,
/// vocabulary, or a fact with no numbers. Anything uncertain is strong: no
/// readable text, a figure, a digit, a formula, or a math or science subject.
/// A subject name can force the strong model. It never forces the fast one.
/// The same rules apply in any language.
enum RouteDecision {
    static func needsStrongModel(groupText: String, dependsOnFigure: Bool = false, subject: String? = nil) -> Bool {
        if dependsOnFigure { return true }
        if let subject, subjectPushesStrong(subject) { return true }
        return !isPositivelyReading(groupText)
    }

    /// Readable prose, with no digit and no formula. A figure is decided by
    /// the caller. A short label, an empty crop, or a lone variable is not
    /// reading: the formula is often only in the page image.
    static func isPositivelyReading(_ groupText: String) -> Bool {
        let text = westernDigits(groupText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard isReadable(text) else { return false }
        if hasDigit(text) { return false }
        if hasQuantitativeSignal(text) { return false }
        if hasLoneVariable(text) { return false }
        return true
    }

    /// Formulas, equations, units, or probability notation.
    static func hasQuantitativeSignal(_ text: String) -> Bool {
        if text.range(of: #"\\(?:frac|dfrac|tfrac|int|sum|lim|sqrt|binom|cdot|times|leq|geq|neq|infty)"#, options: .regularExpression) != nil {
            return true
        }
        if text.range(of: #"[∫√π∞≤≥≠≈∈∑∏∂∇=^%°]"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"[A-Za-z](?:\s*')?\s*\(\s*[A-Za-z]\s*\)"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"[+×÷*/−－]\s*\d|\d\s*[+×÷*/−－]"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\bP\s*\(|\\binom\b"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\b(?:Kc|Ka|Kb|Kw|Kp|pH|pOH)\b"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\b(?:kJ|MJ|kWh|m/s|km/h|kg|mol|kPa|MPa|Hz)\b"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\d+(?:[.,]\d+)?\s*(?:km|cm|mm|dm|m|s|h|g|L|°C)\b"#, options: .regularExpression) != nil { return true }
        return false
    }

    /// "Math" / "Física" / "Biologie" / "数学" lean toward the strong model.
    /// "History" and "Português" do not. Never enough to choose the fast model.
    static func subjectPushesStrong(_ subject: String) -> Bool {
        let name = subject.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        let stems = ["math", "matem", "phys", "fisic", "chem", "quim", "calc", "algebr", "geometr", "statist", "biolog", "geolog"]
        if stems.contains(where: { name.contains($0) }) { return true }
        let native = ["数学", "物理", "化学", "生物", "幾何", "几何", "统计", "統計", "رياضيات", "فيزياء", "كيمياء", "أحياء"]
        return native.contains { subject.contains($0) }
    }

    /// A lowercase Latin letter used as a variable ("z", "f"), not a one-letter
    /// word ("a", "o") and not an elided article ("l'"). An accented neighbour
    /// ("ón", "Ré", "Sä") is part of the word. Uppercase letters are labels
    /// ("coluna B", "I e II", "A)").
    private static func hasLoneVariable(_ text: String) -> Bool {
        let words: Set<Character> = ["a", "e", "i", "o", "u", "y"]
        let characters = Array(text)
        for index in characters.indices {
            let character = characters[index]
            guard character.isASCII, character.isLowercase, character.isLetter else { continue }
            if words.contains(character) { continue }
            let previous = index > characters.startIndex ? characters[characters.index(before: index)] : nil
            let nextIndex = characters.index(after: index)
            let next = nextIndex < characters.endIndex ? characters[nextIndex] : nil
            if previous?.isLetter == true || next?.isLetter == true { continue }
            if next == "'" || next == "’" || next == ")" || next == "]" { continue }
            if previous == "(" || previous == "[" { continue }
            return true
        }
        return false
    }

    private static func hasDigit(_ text: String) -> Bool {
        text.contains { character in
            guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else { return false }
            switch scalar.properties.numericType {
            case .decimal, .digit: return true
            default: return false
            }
        }
    }

    /// A full sentence. Six letters is a short question in Chinese or Arabic;
    /// a Latin stub that short ("Calcule") is not yet a reading question.
    private static func isReadable(_ text: String) -> Bool {
        var letters = 0
        var nonASCII = 0
        for character in text where character.isLetter {
            letters += 1
            if let scalar = character.unicodeScalars.first, scalar.value > 127 { nonASCII += 1 }
        }
        let minimum = letters > 0 && nonASCII * 2 >= letters ? 6 : 12
        return letters >= minimum
    }

    /// Any decimal digit (Arabic-Indic, Persian, Devanagari, fullwidth, …) as
    /// ASCII, and fullwidth operators as ASCII, so `٢+٣` and `２＋３` are `2+3`.
    /// Superscripts and subscripts stay, and `hasDigit` still sees them.
    private static func westernDigits(_ text: String) -> String {
        var result = ""
        for character in text {
            if let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1,
               scalar.properties.numericType == .decimal, let value = character.wholeNumberValue {
                result.append(String(value))
                continue
            }
            switch character {
            case "＋": result.append("+")
            case "＊": result.append("*")
            case "／": result.append("/")
            case "＝": result.append("=")
            case "＾": result.append("^")
            default: result.append(character)
            }
        }
        return result
    }
}
