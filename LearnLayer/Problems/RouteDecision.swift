//
//  RouteDecision.swift
//  LearnLayer
//

import Foundation

/// Which questions start on the fast model. The decision reads the question
/// itself: formulas, LaTeX, equations, units, probability notation, or a
/// figure with no readable text. An essay or a choice with none of those
/// stays on the fast model. A subject name is only a hint, and only together
/// with a quantity, so the same rules apply to an exam in any language.
enum RouteDecision {
    static func needsStrongModel(groupText: String, dependsOnFigure: Bool = false, subject: String? = nil) -> Bool {
        let text = westernDigits(groupText)
        if hasQuantitativeSignal(text) { return true }
        if let subject, subjectLeansQuantitative(subject), hasMildQuantity(text) { return true }
        // A figure with no readable question is treated as a diagram problem.
        // A figure beside an essay or a choice that isn't a calculation is not.
        if dependsOnFigure, text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        return false
    }

    /// Formulas, equations, measured values, or probability notation.
    /// The symbols are the same in a Portuguese, American, or Arabic paper.
    static func hasQuantitativeSignal(_ text: String) -> Bool {
        if text.range(of: #"\\(?:frac|dfrac|tfrac|int|sum|lim|sqrt|binom|cdot|times|leq|geq|neq|infty)"#, options: .regularExpression) != nil {
            return true
        }
        if text.range(of: #"[∫√π∞≤≥≠≈∈∑∏∂∇²³⁰¹⁴⁵⁶⁷⁸⁹]"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"[A-Za-z](?:\s*')?\s*\(\s*[A-Za-z]\s*\)\s*="#, options: .regularExpression) != nil { return true }
        if text.range(of: #"[A-Za-z0-9]\s*\^\s*\{?\s*-?\d"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"[+×÷*/^]\s*[^\n]{0,24}="#, options: .regularExpression) != nil { return true }
        if text.range(of: #"=\s*[^\n]{0,40}[+×÷*/^]"#, options: .regularExpression) != nil { return true }
        // 2+3, or a spaced subtraction "2 - 3". A tight range "3-5" is not a sum.
        // A real minus sign (−, －) counts even without spaces.
        if text.range(of: #"\d\s*[+×÷*−－]\s*\d"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\d\s+-\s+\d"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\bP\s*\(|\\binom\b"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\b(?:Kc|Ka|Kb|Kw|Kp|pH|pOH)\b"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\b(?:kJ|MJ|kWh|m/s|km/h|kg|mol|kPa|MPa|Hz)\b"#, options: .regularExpression) != nil { return true }
        if measurementCount(text) >= 2 { return true }
        return false
    }

    /// A decimal, a percent, or a number written next to a unit. Years (1066, 1945) do not count.
    static func hasMildQuantity(_ text: String) -> Bool {
        if text.range(of: #"\d+[.,]\d+"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\d+\s*%"#, options: .regularExpression) != nil { return true }
        return measurementCount(text) >= 1
    }

    /// "Math" / "Física" / "AP Calculus" lean quantitative. "History" does not.
    /// Never enough on its own.
    static func subjectLeansQuantitative(_ subject: String) -> Bool {
        let name = subject.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        let stems = ["math", "matem", "phys", "fisic", "chem", "quim", "calc", "algebr", "geometr", "statist"]
        return stems.contains { name.contains($0) }
    }

    private static func measurementCount(_ text: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:[.,]\d+)?\s*(?:km|cm|mm|dm|m|s|h|g|L|°C)\b"#) else { return 0 }
        return regex.numberOfMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    /// Any decimal digit (Arabic-Indic, Persian, Devanagari, fullwidth, …) as
    /// ASCII, and fullwidth operators as ASCII, so `٢+٣` and `２＋３` are `2+3`.
    /// Superscripts stay superscripts: they are not decimal digits.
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
