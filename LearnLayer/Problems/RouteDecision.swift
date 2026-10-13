//
//  RouteDecision.swift
//  LearnLayer
//

import Foundation

/// Which model answers first. A cheap classifier decides. Fast is used only
/// when it says the item is reading and does not need the strong model.
/// Anything else, including a failed classification, is strong. An obvious
/// equation or unit skips the classifier and is strong. A math or science
/// subject does the same. A subject never forces the fast model.
enum RouteDecision {
    struct Outcome: Equatable {
        var needsStrongModel: Bool
        /// Shown in the evaluation: "equation", "unit", or the classifier's sentence.
        var reason: String
        /// reading, calculation, figure_data, mixed, or unclassified.
        var kind: String
    }

    struct Classification: Equatable {
        var kind: String
        var needsStrong: Bool
        var reason: String

        static let kinds: Set<String> = ["reading", "calculation", "figure_data", "mixed"]

        var isReading: Bool { kind == "reading" && !needsStrong }

        /// The JSON object, or nil when `kind` is missing or not one of the four.
        static func parsed(from content: String) -> Classification? {
            guard let start = content.firstIndex(of: "{"), let end = content.lastIndex(of: "}") else { return nil }
            guard let object = try? JSONSerialization.jsonObject(with: Data(content[start...end].utf8)) as? [String: Any] else {
                return nil
            }
            guard let kind = object["kind"] as? String, kinds.contains(kind) else { return nil }
            let needsStrong = object["needs_strong"] as? Bool ?? object["needsStrong"] as? Bool
            guard let needsStrong else { return nil }
            return Classification(kind: kind, needsStrong: needsStrong, reason: (object["reason"] as? String) ?? "")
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
                kind: classification?.kind ?? "unclassified"
            )
        }
        guard let classification, Classification.kinds.contains(classification.kind) else {
            return Outcome(needsStrongModel: true, reason: "classifier failed", kind: "unclassified")
        }
        if classification.isReading {
            let reason = classification.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            return Outcome(needsStrongModel: false, reason: reason.isEmpty ? "reading" : reason, kind: "reading")
        }
        let reason = classification.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return Outcome(
            needsStrongModel: true,
            reason: reason.isEmpty ? classification.kind : reason,
            kind: classification.kind
        )
    }

    /// "Math" / "Física" / "数学" lean toward the strong model. "História" does not.
    static func subjectPushesStrong(_ subject: String) -> Bool {
        let name = fold(subject)
        if name.contains("macs") { return true }
        let stems = ["math", "matem", "phys", "fisic", "chem", "quim", "calc", "algebr", "geometr", "statist", "biolog", "geolog"]
        if stems.contains(where: { name.contains($0) }) { return true }
        let native = ["数学", "物理", "化学", "生物", "幾何", "几何", "统计", "統計", "رياضيات", "فيزياء", "كيمياء", "أحياء"]
        return native.contains { subject.contains($0) }
    }

    private static func hasEquation(_ text: String) -> Bool {
        if text.range(of: #"\\(?:frac|dfrac|tfrac|int|sum|lim|sqrt|binom|cdot|times|leq|geq|neq|infty)"#, options: .regularExpression) != nil {
            return true
        }
        if text.range(of: #"[∫√π∞≤≥≠≈∈∑∏∂∇=^]"#, options: .regularExpression) != nil { return true }
        if hasAttachedFormulaDigit(text) { return true }
        if text.range(of: #"[A-Za-z](?:\s*')?\s*\(\s*[A-Za-z]\s*\)"#, options: .regularExpression) != nil { return true }
        // 2x, x2. A year followed by a word ("1820 a") is not this: the letter is not glued to the digit.
        if text.range(of: #"\d[A-Za-z]\b|\b[A-Za-z]\d"#, options: .regularExpression) != nil { return true }
        return false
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
