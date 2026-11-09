//
//  FormulaConfidence.swift
//  LearnLayer
//

import Foundation
import SwiftMath

/// Whether a formula read on the Mac is sure enough to show without the cloud's reading. `verdict` runs where the
/// formulas are read, off the main actor; whether SwiftMath typesets it is checked on the main actor (`accepts`).
nonisolated enum FormulaConfidence {
    /// The least sure token of a reading that is shown on its own.
    static let minLogprob = -1.0
    /// Down to this, a reading is shown only when a second reading of a different crop agrees with it.
    static let confirmableLogprob = -2.0
    /// And then only when the reading as a whole is sure: one doubtful token, not many.
    static let confirmableMeanLogprob = -0.3
    /// Words in `\text{…}` past which the crop was prose, which Vision reads better.
    static let maxTextWords = 4

    enum Verdict: Equatable, Sendable {
        case sure
        case unsure(Doubt)

        var isSure: Bool { self == .sure }
    }

    enum Doubt: Equatable, Sendable {
        /// One token or so below `minLogprob`: a second reading of another crop may confirm it.
        case lowConfidence
        /// Too unsure to be confirmed.
        case unconfident
        /// Part of a formula, or one the crop cut (an empty denominator, an empty brace): a wider crop may read it.
        case incomplete(String)
        /// The decoder said the same long run again and again.
        case looped
        /// The decoder hit its token cap or its clock before its end token: the reading is not whole.
        case cutOff
        /// Prose read as a formula.
        case prose
        /// Not typeset, or its digits are not the page's.
        /// (Typesetting is only checked by `accepts` and by the question reader, on the main actor.)
        case mismatch(String)

        var description: String {
            switch self {
            case .lowConfidence: return "low confidence"
            case .unconfident: return "unconfident"
            case .incomplete(let why): return "incomplete: " + why
            case .looped: return "looped"
            case .cutOff: return "cut off by the decoder's limit"
            case .prose: return "prose"
            case .mismatch(let why): return why
            }
        }
    }

    /// - latex: the cleaned LaTeX.
    /// - referenceText: the text the formula should come from; its digits bound the formula's.
    /// - regionText: what Vision read where the formula is; a function letter it read ("f(") must be in the formula.
    /// - confirmed: a second reading of another crop gave the same formula.
    @MainActor
    static func accepts(_ latex: String, reading: FormulaReader.Reading, referenceText: String?, regionText: String? = nil, confirmed: Bool = false) -> Bool {
        verdict(latex, reading: reading, referenceText: referenceText, regionText: regionText, confirmed: confirmed).isSure && typesets(latex)
    }

    /// All but the typesetting: the reading is whole, it is maths, it agrees with what Vision and the page say, and
    /// its least sure token is sure enough (or, a little less sure, `confirmed`).
    static func verdict(_ latex: String, reading: FormulaReader.Reading, referenceText: String?, regionText: String? = nil, confirmed: Bool = false) -> Verdict {
        switch reading.stop {
        case .end: break
        case .repeated: return .unsure(.looped)
        case .limit: return .unsure(.cutOff)
        }
        if let why = incompleteness(latex) { return .unsure(.incomplete(why)) }
        if textWords(latex) > maxTextWords { return .unsure(.prose) }
        if let regionText, let letter = missingFunctionLetter(latex, seen: regionText) { return .unsure(.incomplete("no \(letter)(")) }
        if let regionText, let sign = missingBigOperator(latex, seen: regionText) { return .unsure(.incomplete("no \(sign)")) }
        // The digits come from the question's text or from what Vision read there; a text without digits does not count.
        // Vision misses the small limits of ∑, ∏, ∫, lim, so their digits are not asked of what it read.
        func hasDigits(_ text: String?) -> Bool { text?.contains { $0.isASCII && $0.isNumber } ?? false }
        if hasDigits(referenceText) || hasDigits(regionText),
           !(hasDigits(referenceText) && digits(latex, within: referenceText!)),
           !(hasDigits(regionText) && digits(withoutLimits(latex), within: regionText!)) { return .unsure(.mismatch("digits")) }
        if reading.minLogprob >= minLogprob { return .sure }
        guard reading.minLogprob >= confirmableLogprob, reading.meanLogprob >= confirmableMeanLogprob else { return .unsure(.unconfident) }
        return confirmed ? .sure : .unsure(.lowConfidence)
    }

    // MARK: Structure

    /// Why the formula is only a piece of one, or nil when it is whole: unbalanced, an empty argument, an empty
    /// brace or `cases`, a stray `\underbrace`, starting or ending on a relation (the rest is in another crop), or a
    /// power or index with no base.
    static func incompleteness(_ latex: String) -> String? {
        guard balanced(latex, open: "(", close: ")"), balanced(latex, open: "{", close: "}") else { return "unbalanced" }
        if count(#"\\left(?![A-Za-z])"#, in: latex) != count(#"\\right(?![A-Za-z])"#, in: latex) { return "\\left without \\right" }
        if !environmentsMatch(latex) { return "\\begin without \\end" }
        if found(#"\\left\\\{\s*\\right\s*\."#, in: latex) { return "empty brace" }
        if found(#"\\begin\{(cases|array|aligned|matrix|pmatrix)\}(\{[lcr\s]*\})?\s*\\end\{\1\}"#, in: latex) { return "empty cases" }
        if hasHollowRow(latex) { return "hollow row" }
        if hasEmptyArgument(latex) { return "empty argument" }
        if found(#"\\(underbrace|overbrace)\s*\{"#, in: latex), !labelledBraces(latex) { return "stray brace" }
        let core = latex.replacingOccurrences(of: #"(\s|\\[,;:!]|\\ |~|\\quad|\\qquad)+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        // A sign may start a formula ("+∞", "−1"); it may not end one.
        let relation = #"=|<|>|\\(?:leq?|geq?|neq|in|cup|cap|times|cdot|setminus|subseteq|subset|to|approx|Rightarrow|Leftrightarrow)(?![A-Za-z])"#
        if found("^(?:" + relation + ")", in: core) { return "starts on a relation" }
        // A power or an index with nothing under it: the limits of a ∑, ∏ or ∫ whose sign the crop left out
        // (teste1a 2: «^ { k = 1 } k ( k - 1 ) = …» for \sum_{k=1}^{n} k(k-1) = …).
        if found(#"(?:^|[=<>(\[,&])\s*[\^_]"#, in: core) { return "orphan script" }
        let end = core.replacingOccurrences(of: #"[\s.,;]+$"#, with: "", options: .regularExpression)
        if found("(?:" + relation + #"|:|-|\+)$"#, in: end) { return "ends on a relation" }
        return nil
    }

    static func balanced(_ latex: String, open: Character, close: Character) -> Bool {
        var depth = 0
        for character in latex {
            if character == open { depth += 1 } else if character == close {
                depth -= 1
                if depth < 0 { return false }
            }
        }
        return depth == 0
    }

    /// A row of a `cases`, `array` or `aligned` with no maths in it, only words or nothing (a last empty row after
    /// `\\` aside), or a `cases` row with nothing before its `&`: the crop took a piece of the brace's rows, or the
    /// recogniser read a row's maths as words («& \text{sen ( ard )}»).
    static func hasHollowRow(_ latex: String) -> Bool {
        guard let pattern = try? NSRegularExpression(
            pattern: #"\\begin\{(cases|array|aligned|gathered|matrix|pmatrix|bmatrix)\}(?:\s*\{[lcr|\s]*\})?(.*?)\\end\{\1\}"#,
            options: .dotMatchesLineSeparators
        ) else { return false }
        func bare(_ text: String) -> String {
            text.replacingOccurrences(of: #"\\(?:text|textrm|textit|textnormal|mbox)\s*\{[^{}]*\}"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"^\s*\[\s*[\d.]*\s*(?:pt|em|ex|mm)\s*\]"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\\(?:[,;:! ]|quad|qquad|hfill)|~|[{}\s&.,;:]"#, with: "", options: .regularExpression)
        }
        let ns = latex as NSString
        for match in pattern.matches(in: latex, range: NSRange(location: 0, length: ns.length)) {
            let isCases = ns.substring(with: match.range(at: 1)) == "cases"
            var rows = ns.substring(with: match.range(at: 2)).components(separatedBy: #"\\"#)
            if let last = rows.last, last.replacingOccurrences(of: #"\\(?:[,;:! ]|quad|qquad)|~|[{}\s]"#, with: "", options: .regularExpression).isEmpty {
                rows.removeLast()
            }
            for row in rows {
                if bare(row).isEmpty { return true }
                if isCases, row.contains("&"), bare(row.components(separatedBy: "&")[0]).isEmpty { return true }
            }
        }
        return false
    }

    /// Each `\begin{x}` closed by its `\end{x}`, in order.
    private static func environmentsMatch(_ latex: String) -> Bool {
        guard let pattern = try? NSRegularExpression(pattern: #"\\(begin|end)\{([A-Za-z*]+)\}"#) else { return true }
        let ns = latex as NSString
        var open: [String] = []
        for match in pattern.matches(in: latex, range: NSRange(location: 0, length: ns.length)) {
            let name = ns.substring(with: match.range(at: 2))
            if ns.substring(with: match.range(at: 1)) == "begin" { open.append(name) } else if open.popLast() != name { return false }
        }
        return open.isEmpty
    }

    /// A `\frac` with an empty numerator or denominator, an empty `\sqrt`, or an empty power or index.
    private static func hasEmptyArgument(_ latex: String) -> Bool {
        let characters = Array(latex)
        var index = 0
        func skipSpaces(_ i: Int) -> Int { var i = i; while i < characters.count, characters[i].isWhitespace { i += 1 }; return i }
        /// The group starting at `i` ("{…}"), as its content and the index after it; nil when there is none.
        func group(at i: Int) -> (content: String, end: Int)? {
            let i = skipSpaces(i)
            guard i < characters.count, characters[i] == "{" else { return nil }
            var depth = 0, j = i
            while j < characters.count {
                if characters[j] == "{" && (j == 0 || characters[j - 1] != "\\") { depth += 1 }
                if characters[j] == "}" && (j == 0 || characters[j - 1] != "\\") {
                    depth -= 1
                    if depth == 0 { return (String(characters[(i + 1)..<j]), j + 1) }
                }
                j += 1
            }
            return nil
        }
        func isEmpty(_ content: String) -> Bool {
            content.replacingOccurrences(of: #"\s|\\[,;:!]|~"#, with: "", options: .regularExpression).isEmpty
        }
        while index < characters.count {
            let character = characters[index]
            if character == "\\" {
                var end = index + 1
                while end < characters.count, characters[end].isLetter { end += 1 }
                let name = String(characters[(index + 1)..<end])
                if ["frac", "dfrac", "tfrac", "cfrac"].contains(name) {
                    guard let first = group(at: end) else { return true }
                    guard let second = group(at: first.end) else { return true }
                    if isEmpty(first.content) || isEmpty(second.content) { return true }
                } else if name == "sqrt" {
                    var at = skipSpaces(end)
                    if at < characters.count, characters[at] == "[" {
                        while at < characters.count, characters[at] != "]" { at += 1 }
                        at += 1
                    }
                    if let argument = group(at: at), isEmpty(argument.content) { return true }
                }
                index = max(end, index + 2)
                continue
            }
            if character == "^" || character == "_", let argument = group(at: index + 1), isEmpty(argument.content) { return true }
            index += 1
        }
        return false
    }

    /// Every `\underbrace{…}` has its label under it, and every `\overbrace{…}` above it: a bare one is the
    /// recogniser's reading of a fraction bar or a brace the crop cut.
    private static func labelledBraces(_ latex: String) -> Bool {
        guard let pattern = try? NSRegularExpression(pattern: #"\\(underbrace|overbrace)\s*\{"#) else { return true }
        let ns = latex as NSString
        for match in pattern.matches(in: latex, range: NSRange(location: 0, length: ns.length)) {
            var depth = 0, j = match.range.location + match.range.length - 1
            while j < ns.length {
                let c = ns.character(at: j)
                if c == 0x7B { depth += 1 } else if c == 0x7D { depth -= 1; if depth == 0 { break } }
                j += 1
            }
            let rest = ns.substring(from: min(ns.length, j + 1)).trimmingCharacters(in: .whitespaces)
            if !(rest.hasPrefix("_") || rest.hasPrefix("^")) { return false }
        }
        return true
    }

    /// Words of two letters or more inside `\text{…}`.
    static func textWords(_ latex: String) -> Int {
        guard let pattern = try? NSRegularExpression(pattern: #"\\text\s*\{([^{}]*)\}"#) else { return 0 }
        let ns = latex as NSString
        return pattern.matches(in: latex, range: NSRange(location: 0, length: ns.length)).reduce(0) { total, match in
            total + ns.substring(with: match.range(at: 1)).split(whereSeparator: \.isWhitespace)
                .filter { $0.filter(\.isLetter).count >= 2 }.count
        }
    }

    /// The words inside `\text{…}`, letters only, lower-cased.
    static func textWordList(_ latex: String) -> [String] {
        guard let pattern = try? NSRegularExpression(pattern: #"\\text\s*\{([^{}]*)\}"#) else { return [] }
        let ns = latex as NSString
        return pattern.matches(in: latex, range: NSRange(location: 0, length: ns.length)).flatMap { match in
            ns.substring(with: match.range(at: 1)).split(whereSeparator: { !$0.isLetter }).map { $0.lowercased() }
        }
    }

    /// A letter Vision read just before a bracket ("f(x)", "k(k − 1)") that the formula does not have: the crop
    /// left the function's name out.
    static func missingFunctionLetter(_ latex: String, seen: String) -> Character? {
        guard let pattern = try? NSRegularExpression(pattern: #"(?<![\p{L}\\])([A-Za-z])\s*\("#) else { return nil }
        let ns = seen as NSString
        for match in pattern.matches(in: seen, range: NSRange(location: 0, length: ns.length)) {
            let letter = ns.substring(with: match.range(at: 1))
            if !found(#"(?<![A-Za-z\\])"# + letter + #"(?![A-Za-z])"#, in: latex) { return Character(letter) }
        }
        return nil
    }

    /// A ∑, ∏ or ∫ Vision read that the formula does not have: the crop left the sign out, and its limits with it.
    static func missingBigOperator(_ latex: String, seen: String) -> Character? {
        let signs: [(Character, String)] = [
            ("∑", #"\\(?:sum|Sigma)(?![A-Za-z])"#), ("Σ", #"\\(?:sum|Sigma)(?![A-Za-z])"#),
            ("∏", #"\\(?:prod|Pi)(?![A-Za-z])"#), ("Π", #"\\(?:prod|Pi)(?![A-Za-z])"#),
            ("∫", #"\\(?:int|iint|oint)(?![A-Za-z])"#),
        ]
        return signs.first { seen.contains($0.0) && !found($0.1, in: latex) }?.0
    }

    // MARK: Agreement

    /// SwiftMath parses it, with the app's own commands (\sen, \arctg…).
    @MainActor
    static func typesets(_ latex: String) -> Bool {
        MathSymbols.register()
        var error: NSError?
        return MTMathListBuilder.build(fromString: LatexText.normalized(latex), error: &error) != nil && error == nil
    }

    /// Every digit of the formula is in the text, as many times or more. Vision reads a 0 as "O" and a 1 as
    /// "l" or "I" in formulas: those letters may stand for those digits.
    static func digits(_ latex: String, within text: String) -> Bool {
        var available: [Character: Int] = [:]
        var lookalikes: [Character: Int] = [:]
        for character in text {
            if character.isASCII && character.isNumber { available[character, default: 0] += 1 }
            else if character == "O" { lookalikes["0", default: 0] += 1 }
            else if character == "l" || character == "I" || character == "|" { lookalikes["1", default: 0] += 1 }
        }
        for character in latex where character.isASCII && character.isNumber {
            if let count = available[character], count > 0 { available[character] = count - 1 }
            else if let count = lookalikes[character], count > 0 { lookalikes[character] = count - 1 }
            else { return false }
        }
        return true
    }

    /// The formula without the limits under and over its big operators (`\sum _ { k = 1 } ^ { n }` → `\sum`).
    static func withoutLimits(_ latex: String) -> String {
        let script = #"\s*[_^]\s*(?:\{[^{}]*\}|\\[A-Za-z]+|\S)"#
        return latex.replacingOccurrences(of: #"(\\(?:sum|prod|int|iint|oint|lim|bigcup|bigcap)(?![A-Za-z])(?:\\limits)?)(?:"# + script + #"){1,2}"#,
                                          with: "$1", options: .regularExpression)
    }

    /// Two readings say the same, spacing aside.
    static func agree(_ a: String, _ b: String) -> Bool {
        func bare(_ s: String) -> String { s.replacingOccurrences(of: #"\\[,;:! ]|~|\s"#, with: "", options: .regularExpression) }
        let left = bare(a)
        return !left.isEmpty && left == bare(b)
    }

    // MARK: Helpers

    private static func found(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func count(_ pattern: String, in text: String) -> Int {
        (try? NSRegularExpression(pattern: pattern))?.numberOfMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length)) ?? 0
    }
}
