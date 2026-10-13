//
//  RouteDecision.swift
//  LearnLayer
//

import Foundation

/// Which model answers first. A cheap classifier decides. Fast is used when
/// it says the item is reading. `needs_strong` on a reading item still stays
/// fast unless the reason cites a calculation or figure data. Anything else,
/// including a failed classification, is strong. An obvious equation or unit
/// skips the classifier and is strong. Math, physics, or chemistry does the
/// same. Biology and geology do not. A subject never forces the fast model.
enum RouteDecision {
    struct Outcome: Equatable {
        var needsStrongModel: Bool
        /// Shown in the evaluation: "equation", "unit", or the classifier's sentence.
        var reason: String
        /// reading, calculation, figure_data, mixed, or unclassified.
        var kind: String
        /// The classifier's reply, when that call ran.
        var classifierJSON = ""
    }

    struct Classification: Equatable {
        var kind: String
        var needsStrong: Bool
        var reason: String
        /// The JSON object the model returned.
        var raw = ""

        static let kinds: Set<String> = ["reading", "calculation", "figure_data", "mixed"]

        /// Reading stays fast. A reading item flagged `needs_strong` stays fast too,
        /// unless its reason says the student must calculate or read a figure.
        var isReading: Bool {
            guard kind == "reading" else { return false }
            if !needsStrong { return true }
            return !RouteDecision.citesCalculationOrFigure(reason)
        }

        /// The JSON object, or nil when `kind` is missing or not one of the four.
        static func parsed(from content: String) -> Classification? {
            guard let start = content.firstIndex(of: "{"), let end = content.lastIndex(of: "}") else { return nil }
            guard let object = try? JSONSerialization.jsonObject(with: Data(content[start...end].utf8)) as? [String: Any] else {
                return nil
            }
            guard let kind = object["kind"] as? String, kinds.contains(kind) else { return nil }
            let needsStrong = object["needs_strong"] as? Bool ?? object["needsStrong"] as? Bool
            guard let needsStrong else { return nil }
            let reason = (object["reason"] as? String) ?? ""
            return Classification(kind: kind, needsStrong: needsStrong, reason: reason, raw: String(content[start...end]))
        }
    }

    /// LaTeX, an equation with a variable, or a unit. Nil for a year, a decree,
    /// a line number, or a manuscript. Those go to the classifier.
    static func hardOverride(groupText: String) -> Outcome? {
        let text = westernDigits(groupText)
        if hasEquation(text) { return Outcome(needsStrongModel: true, reason: "equation", kind: "calculation") }
        if hasUnit(text) { return Outcome(needsStrongModel: true, reason: "unit", kind: "calculation") }
        return nil
    }

    /// `nil` classification (failure, bad JSON, timeout) is strong. A quantitative
    /// subject is strong even when the classifier said reading.
    static func decide(classification: Classification?, subject: String? = nil) -> Outcome {
        let named = subject?.trimmingCharacters(in: .whitespacesAndNewlines)
        let paper = (named?.isEmpty == false) ? named : nil
        if let paper, subjectPushesStrong(paper) {
            return Outcome(
                needsStrongModel: true, reason: "quantitative subject",
                kind: classification?.kind ?? "unclassified",
                classifierJSON: classification?.raw ?? ""
            )
        }
        guard let classification, Classification.kinds.contains(classification.kind) else {
            return Outcome(
                needsStrongModel: true, reason: "classifier failed", kind: "unclassified",
                classifierJSON: classification?.raw ?? ""
            )
        }
        let reason = classification.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        if classification.isReading {
            return Outcome(
                needsStrongModel: false, reason: reason.isEmpty ? "reading" : reason, kind: "reading",
                classifierJSON: classification.raw
            )
        }
        return Outcome(
            needsStrongModel: true,
            reason: reason.isEmpty ? classification.kind : reason,
            kind: classification.kind,
            classifierJSON: classification.raw
        )
    }

    /// The classifier's reason says the work is a calculation or data read from a figure.
    static func citesCalculationOrFigure(_ reason: String) -> Bool {
        let name = fold(reason)
        let stems = [
            "calcul", "comput", "equation", "equacao", "numeric",
            "figure", "figura", "graph", "grafico", "diagram", "diagrama", "table", "tabela", "chart",
        ]
        return stems.contains { name.contains($0) }
    }

    /// "Math" / "Física" / "数学" lean toward the strong model. "História" does not.
    /// Biology and geology are left to the classifier.
    static func subjectPushesStrong(_ subject: String) -> Bool {
        let name = fold(subject)
        if name.contains("macs") { return true }
        let stems = ["math", "matem", "phys", "fisic", "chem", "quim", "calc", "algebr", "geometr", "statist"]
        if stems.contains(where: { name.contains($0) }) { return true }
        let native = ["数学", "物理", "化学", "幾何", "几何", "统计", "統計", "رياضيات", "فيزياء", "كيمياء"]
        return native.contains { subject.contains($0) }
    }

    private static func hasEquation(_ text: String) -> Bool {
        if text.range(of: #"\\(?:frac|dfrac|tfrac|int|sum|lim|sqrt|binom|cdot|times|leq|geq|neq|infty)"#, options: .regularExpression) != nil {
            return true
        }
        if text.range(of: #"[∫√π∞≤≥≠≈∈∑∏∂∇=^]"#, options: .regularExpression) != nil { return true }
        if hasAttachedFormulaDigit(text) { return true }
        if hasFunctionCall(text) { return true }
        if hasGluedCoefficient(text) { return true }
        return false
    }

    /// f(x): a letter, then '(' with no space before it, then one lowercase variable.
    /// "ação (A)", "Estado(A)", "ocorre (A)" have a space or an option letter (A)–(E).
    /// "o(s)", "gráfico(s)", "função(ões)", "aluno(es)" are plural suffixes, not calls.
    private static func hasFunctionCall(_ text: String) -> Bool {
        let pattern = #"[A-Za-z]['′]?\(\s*([a-zA-ZÀ-ÿ]{1,3})\s*\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(text.startIndex..., in: text)
        let plurals: Set<String> = ["s", "es", "as", "os", "oes", "ões"]
        for match in regex.matches(in: text, range: range) {
            guard match.numberOfRanges > 1, let insideRange = Range(match.range(at: 1), in: text) else { continue }
            let inside = String(text[insideRange])
            if plurals.contains(inside) || plurals.contains(fold(inside)) { continue }
            // Option markers (A)–(E) are uppercase. A plural suffix is not one variable.
            guard inside.count == 1, let letter = inside.first, letter.isLowercase,
                  letter.unicodeScalars.count == 1, letter.unicodeScalars.first?.isASCII == true else { continue }
            return true
        }
        return false
    }

    /// 2x, x2. Not 20o / 20º / 1ª (a degree or an ordinal read by OCR), and not "1820 a".
    private static func hasGluedCoefficient(_ text: String) -> Bool {
        if let regex = try? NSRegularExpression(pattern: #"\d([A-Za-z])\b"#) {
            let range = NSRange(text.startIndex..., in: text)
            for match in regex.matches(in: text, range: range) {
                guard let letterRange = Range(match.range(at: 1), in: text) else { continue }
                let letter = text[letterRange]
                if letter == "o" || letter == "O" { continue }
                return true
            }
        }
        return text.range(of: #"\b[A-Za-z]\d"#, options: .regularExpression) != nil
    }

    private static func hasUnit(_ text: String) -> Bool {
        if text.range(of: #"\b(?:kJ|MJ|kWh|m/s|km/h|kg|mol|kPa|MPa|Hz)\b"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"\d+(?:[.,]\d+)?\s*(?:km|cm|mm|kg|°C)\b"#, options: .regularExpression) != nil { return true }
        return false
    }

    /// x² or CO₂. A footnote on a long word is not a formula.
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

    private static func fold(_ text: String) -> String {
        let stripped = String(text.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !CharacterSet.nonBaseCharacters.contains($0)
        })
        return stripped.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).lowercased()
    }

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
