//
//  LocalTranscriptionRepair.swift
//  LearnLayer
//

import Foundation

/// Rules that repair what Vision makes of units and small formulas, and set what is plainly
/// an equation as maths. Vision does not report glyph positions inside a word, so a
/// subscript or a power is a guess from the shape of the text (a capital R, V, I or L followed
/// by a digit or one or two letters, in a question about circuits). Only text outside `$…$` is touched.
nonisolated enum Repair {
    static func apply(_ text: String, context: LocalTranscriber.Context, isOption: Bool) -> String {
        let text = cleaned(text)
        let parts = text.components(separatedBy: "$")
        var out: [String] = []
        let hasMath = parts.count > 1
        for (index, part) in parts.enumerated() {
            if index % 2 == 1 { out.append(part); continue }
            var s = part
            s = ohms(s, electrical: context.electrical)
            if !hasMath { s = equations(s, electrical: context.electrical, isOption: isOption) }
            out.append(s)
        }
        return joinWrapped(out.enumerated().map { $0.offset % 2 == 1 ? "$" + $0.element + "$" : $0.element }.joined())
    }

    /// Letters Vision takes from Cyrillic for Latin ones that look the same, and the badge that
    /// marks some items in the exams, which is not part of the question.
    static func cleaned(_ text: String) -> String {
        var s = lookalikes(text)
        s = s.replacingOccurrences(of: #"^\s*[*✱★]\s*"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"^[JO0]uestão"#, with: "Questão", options: .regularExpression)
        // Roman numerals of the propositions: Vision reads the second I as an l.
        s = s.replacingOccurrences(of: #"(?<=\bI e )Il\b"#, with: "II", options: .regularExpression)
        s = s.replacingOccurrences(of: #"^I[lI1]\.(?=\s)"#, with: "II.", options: .regularExpression)
        s = s.replacingOccurrences(of: #"^I[lI1][lI1]\.(?=\s)"#, with: "III.", options: .regularExpression)
        return s
    }

    static func lookalikes(_ text: String) -> String {
        let map: [Character: Character] = [
            "А": "A", "В": "B", "С": "C", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O", "Р": "P", "Т": "T", "Х": "X",
            "а": "a", "с": "c", "е": "e", "о": "o", "р": "p", "х": "x", "і": "i", "з": "3",
        ]
        return String(text.map { map[$0] ?? $0 })
    }

    static func joinWrapped(_ text: String) -> String {
        text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    // MARK: Ohms

    /// "kD", "kR", "kS", "kQ", "k2", "kl" after a number are always a kilo-ohm; so are "kg", "kn",
    /// "ks", "kd" when the question is about a circuit (where a mass would have been a "kg").
    static func ohms(_ text: String, electrical: Bool) -> String {
        var s = text
        s = s.replacingOccurrences(of: #"(?<=\d)\s*([kKM])\s?[DRSQ2lI1]\b"#, with: "$1Ω", options: .regularExpression)
        if electrical {
            s = s.replacingOccurrences(of: #"(?<=\d)\s*([kM])\s?(?:g|n|s|d|ð|A|\u{2126})\b"#, with: "$1Ω", options: .regularExpression)
            s = s.replacingOccurrences(of: #"(?<=\d)\s?Ω"#, with: " Ω", options: .regularExpression)
        }
        // A kilo-ohm is written "k" and the sign, with a space after the number.
        s = s.replacingOccurrences(of: #"(\d)\s*([kM])Ω"#, with: "$1 $2Ω", options: .regularExpression)
        s = s.replacingOccurrences(of: "KΩ", with: "kΩ")
        return s
    }

    // MARK: Equations

    private static let symbol = #"^[RVILCPQ](?:\d{1,2}|[A-Za-z]{1,2})$"#
    private static let number = #"^[-−–]?\d+(?:[.,]\d+)?(?:/\d+)?$"#
    private static let operators: Set<String> = ["=", "+", "-", "−", "–", "×", "/", "≈"]
    private static let units: Set<String> = ["V", "A", "mA", "μA", "µA", "kΩ", "Ω", "MΩ", "mV", "kV", "mH", "H", "F", "μF", "µF", "nF", "pF", "Hz", "kHz", "W", "mW", "ms", "s"]

    /// Equations in a circuit question ("Rab = 3 kΩ", "V5 = 20 V") and the formulas of an option
    /// ("(A) e + 3") as maths. Prose is left as it was.
    static func equations(_ text: String, electrical: Bool, isOption: Bool) -> String {
        var words = text.split(separator: " ", omittingEmptySubsequences: true).flatMap { splitGlued(String($0)) }
        var prefix = ""
        if isOption, let label = LocalTranscriber.Cell.label(of: text), !words.isEmpty {
            prefix = label
            words.removeFirst()
            if words.isEmpty { return text }
            if let latex = optionFormula(words, electrical: electrical) { return prefix + " $" + latex + "$" }
        }
        guard electrical else { return text }
        var out: [String] = []
        var index = 0
        while index < words.count {
            let word = words[index]
            guard word.range(of: symbol, options: .regularExpression) != nil, isEquationStart(words, at: index) else {
                out.append(word); index += 1; continue
            }
            var run: [String] = []
            var end = index
            while end < words.count, isMathy(words[end], after: run.last) { run.append(words[end]); end += 1 }
            while let last = run.last, operators.contains(last) { run.removeLast(); end -= 1 }
            out.append("$" + latex(run) + "$")
            index = max(end, index + 1)
        }
        return (prefix.isEmpty ? "" : prefix + " ") + out.joined(separator: " ")
    }

    /// "20V" → "20", "V": a number with its unit written together.
    private static func splitGlued(_ word: String) -> [String] {
        guard let r = word.range(of: #"^([-−–]?\d+(?:[.,]\d+)?)(V|A|mA|kΩ|MΩ|Ω|mV|mH|kHz|Hz|W|ms)$"#, options: .regularExpression) else { return [word] }
        let whole = String(word[r])
        guard let split = whole.firstIndex(where: { !($0.isNumber || "-−–.,".contains($0)) }) else { return [word] }
        return [String(whole[..<split]), String(whole[split...])]
    }

    private static func isEquationStart(_ words: [String], at index: Int) -> Bool {
        if index + 1 < words.count, ["=", "≈"].contains(words[index + 1]) { return true }
        if index > 0, ["=", "≈"].contains(words[index - 1]) { return true }
        return false
    }

    private static func isMathy(_ word: String, after previous: String?) -> Bool {
        if operators.contains(word) { return true }
        if word.range(of: number, options: .regularExpression) != nil { return true }
        if word.range(of: symbol, options: .regularExpression) != nil { return true }
        if units.contains(word), let previous, previous.range(of: number, options: .regularExpression) != nil { return true }
        return false
    }

    private static func latex(_ run: [String]) -> String {
        var out = ""
        for word in run {
            if word.range(of: symbol, options: .regularExpression) != nil {
                out += (out.isEmpty ? "" : " ") + String(word.prefix(1)) + "_{" + word.dropFirst() + "}"
            } else if units.contains(word) {
                out += "\\," + unit(word)
            } else if word.range(of: number, options: .regularExpression) != nil {
                out += (out.isEmpty ? "" : " ") + word.replacingOccurrences(of: ",", with: "{,}").replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: "−", with: "-")
            } else {
                out += (out.isEmpty ? "" : " ") + word
            }
        }
        return out
    }

    private static func unit(_ word: String) -> String {
        switch word {
        case "Ω": return "\\Omega"
        case "kΩ": return "\\mathrm{k}\\Omega"
        case "MΩ": return "\\mathrm{M}\\Omega"
        default: return "\\mathrm{" + word + "}"
        }
    }

    /// The body of a multiple-choice option when it is a formula and not words: no word of four
    /// letters, and a digit or an operator in it.
    private static func optionFormula(_ words: [String], electrical: Bool) -> String? {
        let body = words.joined(separator: " ")
        if body.range(of: #"[A-Za-zÀ-ÿ]{4,}"#, options: .regularExpression) != nil { return nil }
        guard body.range(of: #"\d|[=+^]"#, options: .regularExpression) != nil else { return nil }
        if electrical { return nil }
        var s = body
        s = s.replacingOccurrences(of: #"(?<![A-Za-z])([kxn])?\s?[EÉ]\s?R(?![A-Za-z])"#, with: "$1 \\\\in \\\\mathbb{R}", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?<![A-Za-z0-9])([a-zA-Z])(\d)(?![\d,.])"#, with: "$1^{$2}", options: .regularExpression)
        return s
    }
}
