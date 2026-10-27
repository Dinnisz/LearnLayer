//
//  RouteDecision.swift
//  LearnLayer
//

import Foundation

/// Which model answers first. A cheap classifier decides. Fast is used when
/// it says the item is reading. `needs_strong` on a reading item still stays
/// fast unless the reason cites a calculation or figure data. Anything else,
/// including a failed classification, is strong. An obvious equation or unit
/// skips the classifier and is strong. Math, physics and chemistry do the same. Garbled OCR and multiple-choice options that repeat
/// each other's wording do too. A comparison across two texts or excerpts
/// does too. A subject never forces the fast model.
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

    /// LaTeX, an equation, a unit, garbled OCR, options that repeat each other,
    /// or a comparison of two texts. Nil for a year, a decree, a line number,
    /// or a manuscript. Those go to the classifier.
    static func hardOverride(groupText: String) -> Outcome? {
        if comparesTwoTexts(groupText) {
            return Outcome(needsStrongModel: true, reason: "two texts", kind: "reading")
        }
        let text = westernDigits(groupText)
        if hasEquation(text) { return Outcome(needsStrongModel: true, reason: "equation", kind: "calculation") }
        if hasUnit(text) { return Outcome(needsStrongModel: true, reason: "unit", kind: "calculation") }
        if isCalculation(text) { return Outcome(needsStrongModel: true, reason: "calculation", kind: "calculation") }
        if isGarbled(groupText) { return Outcome(needsStrongModel: true, reason: "garbled text", kind: "unclassified") }
        if hasNearIdenticalOptions(groupText) {
            return Outcome(needsStrongModel: true, reason: "similar options", kind: "reading")
        }
        return nil
    }

    /// A subject the app already knows. `ModelRouting.choice` ignores the route outside
    /// `.other`, so the classifier cannot change the model there; it would only cost a call
    /// and up to 20 s. Maths, physics and chemistry are strong. Biology, geology and the
    /// reading subjects start fast, which keeps the reading checks that can escalate them.
    /// Behind `CostFlags.skipsClassifierForKnownSubject` (off): the classifier also routes a
    /// figure or an unreadable page to the strong model, which this does not.
    /// Nil for an empty or unfamiliar subject: those still go to the classifier.
    static func knownSubject(_ subject: String?) -> Outcome? {
        switch ModelRouting.area(of: subject) {
        case .math, .physicsChemistry:
            return Outcome(needsStrongModel: true, reason: "known subject", kind: "calculation")
        case .biologyGeology:
            return Outcome(needsStrongModel: false, reason: "known subject", kind: "unclassified")
        case .reading:
            return Outcome(needsStrongModel: false, reason: "known subject", kind: "reading")
        case .other:
            return nil
        }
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

    /// "Compare the two excerpts", "Texto A" with "Texto B", or line ranges
    /// cited from two different works. One excerpt stays with the classifier.
    static func comparesTwoTexts(_ text: String) -> Bool {
        let folded = fold(text)
        let compare = folded.range(
            of: #"\b(?:compar\w*|contrast\w*|confront\w*|vergleich\w*|cotej\w*)\b"#,
            options: .regularExpression
        ) != nil
        if hasPluralSource(folded), compare || lineRangeCount(in: folded) >= 2 { return true }
        if compare, hasDistinctTextLabels(folded) { return true }
        if compare, lineRangesInDifferentSources(folded) { return true }
        return false
    }

    /// "Math" / "Física" / "Química" / "数学" lean toward the strong model. "História" does not.
    /// Biology and Geology do not either: their reading items (a text, a
    /// figure's caption) go to the fast model when the classifier says reading;
    /// their calculations are caught by the equation and unit checks and by the
    /// classifier, and anything it can't classify is strong.
    static func subjectPushesStrong(_ subject: String) -> Bool {
        let name = fold(subject)
        if name.contains("macs") { return true }
        let stems = ["math", "matem", "phys", "fisic", "chem", "quim", "calc", "algebr", "geometr", "statist"]
        if stems.contains(where: { name.contains($0) }) { return true }
        let native = ["数学", "物理", "化学", "幾何", "几何", "统计", "統計", "رياضيات", "فيزياء", "كيمياء"]
        return native.contains { subject.contains($0) }
    }

    /// "dois excertos", "two passages", "both excerpts", "deux extraits".
    private static func hasPluralSource(_ folded: String) -> Bool {
        let pattern = #"\b(?:dois|duas|two|deux|zwei|both|beiden|ambos|ambas|dos)\s+(?:\w+\s+){0,3}(?:textos|excertos|excerpts|texts|passages|extraits|documents|poemas|poems|fragmentos|pasajes)\b"#
        return folded.range(of: pattern, options: .regularExpression) != nil
    }

    /// "Texto A" and "Texto B", or "Text 1" and "Text 2".
    private static func hasDistinctTextLabels(_ folded: String) -> Bool {
        let pattern = #"\b(?:texto|text|texte|excerpt|excerto|document|documento|passage|poema|poem)\s+([a-d1-4])\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(folded.startIndex..., in: folded)
        var labels: Set<String> = []
        for match in regex.matches(in: folded, range: range) {
            guard match.numberOfRanges > 1, let label = Range(match.range(at: 1), in: folded) else { continue }
            labels.insert(String(folded[label]))
        }
        return labels.count >= 2
    }

    private static func lineRangeCount(in folded: String) -> Int {
        let pattern = #"\b(?:linhas|lines|lignes|versos|verses|lineas)\s+\d+\s*(?:a|to|–|-|—)\s*\d+\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        let range = NSRange(folded.startIndex..., in: folded)
        return regex.numberOfMatches(in: folded, range: range)
    }

    /// "(linhas 11 a 16)" after one title and "(linhas 23 a 27)" after another.
    private static func lineRangesInDifferentSources(_ folded: String) -> Bool {
        let pattern = #"\b(?:linhas|lines|lignes|versos|verses|lineas)\s+\d+\s*(?:a|to|–|-|—)\s*\d+\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let ns = folded as NSString
        let matches = regex.matches(in: folded, range: NSRange(location: 0, length: ns.length))
        guard matches.count >= 2 else { return false }
        let bags = matches.prefix(4).map { wordsBefore($0.range, in: ns) }
        for index in bags.indices {
            for other in bags.indices where other > index {
                let left = bags[index].subtracting(bags[other]).subtracting(genericSourceWords)
                let right = bags[other].subtracting(bags[index]).subtracting(genericSourceWords)
                if left.contains(where: { $0.count >= 6 }), right.contains(where: { $0.count >= 6 }) { return true }
            }
        }
        return false
    }

    /// Words that name a line or a text in general, not which text it is.
    private static let genericSourceWords: Set<String> = [
        "compare", "compara", "comparar", "comparez", "comparer", "comparison", "comparacao",
        "contrast", "contraste", "excerto", "excertos", "excerpt", "excerpts", "texto", "textos",
        "texte", "textes", "passage", "passages", "linhas", "lignes", "versos", "lineas",
        "mesmo", "mesma", "same", "autre", "other",
    ]

    private static func wordsBefore(_ range: NSRange, in text: NSString) -> Set<String> {
        let start = max(0, range.location - 140)
        let slice = text.substring(with: NSRange(location: start, length: range.location - start))
        let words = slice.split { !$0.isLetter }.map(String.init).filter { $0.count >= 6 }
        return Set(words.suffix(14))
    }

    /// OCR of logic symbols: `P, P Q R R" /`. A year or "(A) (B) (C) (D)" is not this.
    private static func isGarbled(_ text: String) -> Bool {
        if containsSymbolSoup(text) { return true }
        return text.split(whereSeparator: \.isNewline).contains { isLowLetterRatio(String($0)) }
    }

    /// Four or more isolated letters with a quote or a slash in the same run.
    private static func containsSymbolSoup(_ text: String) -> Bool {
        let pattern = #"(?:(?<![A-Za-z])[A-Za-z](?![A-Za-z])[\s,;:."“”«»'/\\]*){4,}"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: range) {
            guard let span = Range(match.range, in: text) else { continue }
            let piece = text[span]
            if piece.contains(where: { "\"“”«»/\\".contains($0) }) { return true }
        }
        return false
    }

    /// A line of punctuation with almost no words, and not a decree or a year.
    private static func isLowLetterRatio(_ segment: String) -> Bool {
        let compact = segment.filter { !$0.isWhitespace }
        guard compact.count >= 8 else { return false }
        if segment.split(whereSeparator: { !$0.isLetter }).contains(where: { $0.count >= 5 }) { return false }
        let letters = compact.filter(\.isLetter).count
        let digits = compact.filter(\.isNumber).count
        guard letters >= 2, Double(digits) / Double(compact.count) < 0.4 else { return false }
        guard Double(letters) / Double(compact.count) < 0.45 else { return false }
        return compact.contains { "\"“”'«»/\\|*_=^~`".contains($0) }
    }

    /// "(A) determinada pelo dever" and "(B) conforme ao dever" share most of their words.
    private static func hasNearIdenticalOptions(_ text: String) -> Bool {
        let options = optionTexts(text)
        guard options.count >= 2 else { return false }
        let bags = options.map { Set(contentWords($0)) }
        for index in bags.indices {
            for other in bags.indices where other > index {
                let left = bags[index], right = bags[other]
                guard left.count >= 2, right.count >= 2 else { continue }
                let shared = left.intersection(right)
                guard shared.contains(where: { $0.count >= 4 }) else { continue }
                let overlap = Double(shared.count) / Double(min(left.count, right.count))
                if overlap >= 0.5 { return true }
            }
        }
        return false
    }

    /// Bodies of options that start a line: "(A) …" or "A) …".
    private static func optionTexts(_ text: String) -> [String] {
        var bodies: [String] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.range(of: #"^\(?[A-H]\)"#, options: .regularExpression) != nil else { continue }
            bodies.append(contentsOf: splitOptionLine(trimmed))
        }
        return bodies
    }

    private static func splitOptionLine(_ line: String) -> [String] {
        let pattern = #"(?:^|\s)\(?([A-H])\)\s*"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = line as NSString
        let matches = regex.matches(in: line, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return [] }
        var bodies: [String] = []
        for (index, match) in matches.enumerated() {
            let start = match.range.location + match.range.length
            let end = index + 1 < matches.count ? matches[index + 1].range.location : ns.length
            guard end >= start else { continue }
            let body = ns.substring(with: NSRange(location: start, length: end - start))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty { bodies.append(body) }
        }
        return bodies
    }

    private static func contentWords(_ text: String) -> [String] {
        fold(text).split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 }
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

    /// A pH or pOH the student has to calculate. Similar option wording does not make it a reading item.
    private static func isCalculation(_ text: String) -> Bool {
        let folded = fold(text)
        guard folded.range(of: #"\b(?:ph|poh)\b"#, options: .regularExpression) != nil else { return false }
        return folded.range(of: #"\b(?:calcul\w*|determin\w*|compute\w*|valor|concentrac\w*)\b"#, options: .regularExpression) != nil
    }

    /// 2x, x2. Not 20o / 20º / 1ª (a degree or an ordinal read by OCR), and not "1820 a".
    /// Not a figure label "2A": coefficients are lowercase, fault and diagram labels are uppercase.
    private static func hasGluedCoefficient(_ text: String) -> Bool {
        if let regex = try? NSRegularExpression(pattern: #"\d([a-z])\b"#) {
            let range = NSRange(text.startIndex..., in: text)
            for match in regex.matches(in: text, range: range) {
                guard let letterRange = Range(match.range(at: 1), in: text) else { continue }
                if text[letterRange] == "o" { continue }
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
