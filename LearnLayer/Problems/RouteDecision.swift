//
//  RouteDecision.swift
//  LearnLayer
//

import Foundation

/// Which questions start on the fast model. The fast model is for reading
/// the text itself shows, and for a history, philosophy or language paper
/// in any language ("História A", "Filosofia", "History"). A year, a decree
/// ("55/2018"), an exam code ("623/1.ª"), an ordinal ("n.°"), or a manuscript
/// illustration stays on the fast model. A formula, a unit, or a graph the
/// question has to read stays on the strong model. A math or science subject
/// forces the strong model. With no subject, anything uncertain (no text, a
/// figure, a digit) is strong, because a formula is often only in the page image.
enum RouteDecision {
    struct Outcome: Equatable {
        var needsStrongModel: Bool
        /// Short text for the evaluation log: why this route was chosen.
        var reason: String
    }

    static func needsStrongModel(groupText: String, dependsOnFigure: Bool = false, subject: String? = nil) -> Bool {
        decide(groupText: groupText, dependsOnFigure: dependsOnFigure, subject: subject).needsStrongModel
    }

    static func decide(groupText: String, dependsOnFigure: Bool = false, subject: String? = nil) -> Outcome {
        let named = subject?.trimmingCharacters(in: .whitespacesAndNewlines)
        let paper = (named?.isEmpty == false) ? named : nil
        if let paper, subjectPushesStrong(paper) {
            return Outcome(needsStrongModel: true, reason: "quantitative subject")
        }
        // História A / Filosofia: the page picture is often a manuscript or a
        // painting. That illustration is not a graph of values.
        if let paper, subjectIsReading(paper) {
            if hasRealCalculation(groupText) {
                return Outcome(needsStrongModel: true, reason: "reading subject, calculation")
            }
            if figureRequiresData(groupText) {
                return Outcome(needsStrongModel: true, reason: "reading subject, figure data")
            }
            if dependsOnFigure {
                return Outcome(needsStrongModel: false, reason: "reading subject, illustration")
            }
            return Outcome(needsStrongModel: false, reason: "reading subject")
        }
        if dependsOnFigure {
            return Outcome(needsStrongModel: true, reason: "figure")
        }
        if !isPositivelyReading(groupText) {
            return Outcome(needsStrongModel: true, reason: whyNotReading(groupText))
        }
        return Outcome(needsStrongModel: false, reason: "reading")
    }

    /// A graph, circuit or diagram the question has to read. A cited "figura"
    /// (a manuscript, a painting) is not one.
    static func figureRequiresData(_ groupText: String) -> Bool {
        var folded = fold(groupText)
        for phrase in ["figura de estilo", "figura de retorica", "figure de style", "figure of speech", "rhetorical figure"] {
            folded = folded.replacingOccurrences(of: phrase, with: " ")
        }
        let pattern = #"\b(graficos?|graphs?|circuitos?|circuits?|diagramas?|diagrams?|karnaugh)\b"#
        return folded.range(of: pattern, options: .regularExpression) != nil
    }

    /// An equation, a unit, or a superscript. A year or "n.º 2" is not one.
    static func hasRealCalculation(_ groupText: String) -> Bool {
        hasQuantitativeSignal(westernDigits(groupText))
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
        // ° is an ordinal in "n.° 1", not a temperature. °C is matched below.
        if text.range(of: #"[∫√π∞≤≥≠≈∈∑∏∂∇=^]"#, options: .regularExpression) != nil { return true }
        // x², CO₂. A footnote on a long word, or a year, is not one of these.
        if hasAttachedFormulaDigit(text) { return true }
        if text.range(of: #"[A-Za-z](?:\s*')?\s*\(\s*[A-Za-z]\s*\)"#, options: .regularExpression) != nil { return true }
        // 55/2018 and 623/1.ª are a decree and an exam phase, not division.
        if text.range(of: #"[+×÷*−－]\s*\d|\d\s*[+×÷*−－]"#, options: .regularExpression) != nil { return true }
        if hasArithmeticSlash(text) { return true }
        if text.range(of: #"\bP\s*\(|\\binom\b"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\b(?:Kc|Ka|Kb|Kw|Kp|pH|pOH)\b"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\b(?:kJ|MJ|kWh|m/s|km/h|kg|mol|kPa|MPa|Hz)\b"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\d+(?:[.,]\d+)?\s*(?:km|cm|mm|dm|m|s|h|g|L|°C)\b"#, options: .regularExpression) != nil { return true }
        return false
    }

    /// History, philosophy, and language papers. Years in the text stay on the
    /// fast model. "Física" does not match: it has no "filosof" / "histor".
    static func subjectIsReading(_ subject: String) -> Bool {
        let name = fold(subject)
        let stems = [
            "histor", "filosof", "philosoph", "portugu", "ingles", "english", "franc", "french",
            "lingua", "language", "literat", "espanh", "spanish", "alem", "german", "latin", "latim",
        ]
        if stems.contains(where: { name.contains($0) }) { return true }
        let native = ["历史", "歷史", "哲学", "哲學", "语文", "語文", "文学", "文學", "تاريخ", "فلسفة"]
        return native.contains { subject.contains($0) }
    }

    /// "Math" / "Física" / "Biologie" / "数学" lean toward the strong model.
    /// "History" and "Português" do not.
    static func subjectPushesStrong(_ subject: String) -> Bool {
        let name = fold(subject)
        if name.contains("macs") { return true }
        let stems = ["math", "matem", "phys", "fisic", "chem", "quim", "calc", "algebr", "geometr", "statist", "biolog", "geolog"]
        if stems.contains(where: { name.contains($0) }) { return true }
        let native = ["数学", "物理", "化学", "生物", "幾何", "几何", "统计", "統計", "رياضيات", "فيزياء", "كيمياء", "أحياء"]
        return native.contains { subject.contains($0) }
    }

    /// "História" and "Filosofia" fold the same as "Historia" and "Filosofia".
    private static func fold(_ text: String) -> String {
        let stripped = String(text.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !CharacterSet.nonBaseCharacters.contains($0)
        })
        return stripped.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).lowercased()
    }

    /// Why a text with no reading subject is not sent to the fast model.
    private static func whyNotReading(_ groupText: String) -> String {
        let text = westernDigits(groupText).trimmingCharacters(in: .whitespacesAndNewlines)
        if !isReadable(text) { return "no readable text" }
        if hasDigit(text) { return "digit" }
        if hasQuantitativeSignal(text) { return "formula" }
        if hasLoneVariable(text) { return "variable" }
        return "not reading"
    }

    /// x² or CO₂: a superscript or subscript on a one- or two-letter token.
    /// "revolução¹" is a footnote on a word.
    private static func hasAttachedFormulaDigit(_ text: String) -> Bool {
        let characters = Array(text)
        for index in characters.indices {
            let character = characters[index]
            guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first,
                  scalar.properties.numericType == .digit else { continue }
            var cursor = index
            var letters = 0
            while cursor > characters.startIndex {
                let previous = characters[characters.index(before: cursor)]
                guard previous.isLetter else { break }
                letters += 1
                cursor = characters.index(before: cursor)
            }
            if (1...2).contains(letters) { return true }
        }
        return false
    }

    /// x/2 or 2/3. A decree (55/2018), a law (46/86), a phase (623/1.ª) or "e/ou" is not division.
    private static func hasArithmeticSlash(_ text: String) -> Bool {
        let prose = ["e/ou", "and/or", "et/ou", "y/o", "s/n"]
        if let words = try? NSRegularExpression(
            pattern: #"(?<![A-Za-z])([A-Za-z]{1,2})\s*/\s*([A-Za-z0-9]{1,2})(?![A-Za-z0-9])|(?<![0-9])([0-9]+)\s*/\s*([A-Za-z]{1,2})(?![A-Za-z])"#
        ) {
            let ns = text as NSString
            for match in words.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let pair = ns.substring(with: match.range).filter { !$0.isWhitespace }.lowercased()
                if prose.contains(pair) { continue }
                return true
            }
        }
        guard let regex = try? NSRegularExpression(pattern: #"(\d+)\s*/\s*(\d+)"#) else { return false }
        let ns = text as NSString
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let left = ns.substring(with: match.range(at: 1))
            let right = ns.substring(with: match.range(at: 2))
            guard left.count == 1, right.count == 1 else { continue }
            let start = match.range.location
            let end = match.range.location + match.range.length
            if start > 0 {
                let previous = ns.substring(with: NSRange(location: start - 1, length: 1))
                if previous == "/" || previous.first?.isNumber == true { continue }
            }
            if end < ns.length {
                let next = ns.substring(with: NSRange(location: end, length: 1))
                if next == "/" || next.first?.isNumber == true { continue }
            }
            return true
        }
        return false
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
