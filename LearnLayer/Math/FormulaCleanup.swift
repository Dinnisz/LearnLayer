//
//  FormulaCleanup.swift
//  LearnLayer
//

import Foundation

/// The formula reader's LaTeX made into the app's: spaced-out names joined, `\mathrm` words as
/// text or functions, primes, piecewise definitions as `cases`, Portuguese function names where
/// the page prints them. A port of Tools/LocalOCR/mathocr_clean.py, rule for rule, in its order.
nonisolated enum FormulaCleanup {
    private static let pt = [("arcsin", "arcsen"), ("arctan", "arctg"), ("sinh", "senh"), ("sin", "sen"), ("tan", "tg"), ("cot", "cotg")]
    private static let fun = "sen|arcsen|tg|arctg|cotg|senh|sin|cos|tan|cot|arcsin|arccos|arctan|sinh|cosh|tanh|ln|log|exp|lim|max|min|sgn"
    private static let std = "sin|cos|tan|cot|arcsin|arccos|arctan|sinh|cosh|tanh|ln|log|exp|lim|max|min"
    private static let underset = #"\\underset\s*\{([^{}]*)\}\s*\{\s*\\(lim|max|min|sup|inf)\s*\}"#

    /// - pageText: the page's own text around the formula; nil takes the Portuguese names for the sine family.
    static func clean(_ raw: String, pageText: String?) -> String {
        var s = trim(raw)
        s = trim(sub(s, #"^\\\[|\\\]$"#, "")); s = trim(sub(s, #"^\$+|\$+$"#, ""))
        s = trim(sub(s, #"^\\begin\{(aligned|gathered)\}(.*?)(\\\\\s*)?\\end\{\1\}$"#, .dotMatchesLineSeparators) { $0(2) })
        let whole = s
        s = trim(sub(s, #"^\{(.*)\}\s*(\\\\)?$"#, .dotMatchesLineSeparators) { g in
            group(whole, from: 0) == rightTrimmed(whole) ? g(1) : g(0)
        })
        // Spaced letters joined inside \operatorname, \mathrm, \text, \mathsf.
        s = sub(s, #"\\(operatorname\*?|mathrm|text|mathsf)\s*\{([^{}]*)\}"#) { g in
            let name = g(1).hasSuffix("*") ? String(g(1).dropLast()) : g(1)
            let body = trim(sub(g(2), #"(?<=[A-Za-zÀ-ÿ])\s+(?=[A-Za-zÀ-ÿ])"#, "").replacingOccurrences(of: "~", with: " "))
            let tail = g(1).hasPrefix("op") ? "" : (trimEnd(g(2)).hasSuffix("~") ? " " : "")
            return "\\" + name + "{" + body + tail + "}"
        }
        s = sub(s, #"\{\s*\\sf\s+([^{}]*)\}"#) { "\\text{" + sub($0(1), #"\s+"#, "") + "}" }
        s = sub(s, #"\{\\sf\s*([^{}]*)\}"#) { "\\text{" + $0(1) + "}" }; s = sub(s, #"\\mathsf\{"#, "\\text{")
        s = sub(s, #"\\(boldsymbol|mathbf|bf)\s*\{([^{}]*)\}"#) { $0(2) }
        s = sub(s, #"\\phantom\s*\{[^{}]*\}"#, "")
        // \mathrm{word}: a function or text.
        s = sub(s, #"\\(mathrm|text)\{\s*("# + fun + #")\s*\}"#) { "\\operatorname{" + $0(2) + "}" }
        s = sub(s, #"\\mathrm\{"#, "\\text{")
        s = sub(s, #"\\text\{\s*\}"#, "")
        // \underset{X}{\lim} → \lim_{X}
        s = sub(s, underset) { "\\" + $0(2) + "_{" + $0(1) + "}" }
        // Primes.
        s = sub(s, #"\^\s*\{\s*((?:\\prime\s*)+)\}"#) { String(repeating: "'", count: $0(1).components(separatedBy: "prime").count - 1) }
        s = sub(s, #"\^\s*\\prime"#, "'")
        // Piecewise: \left\{ \begin{aligned|array} … \end{…} \right. → cases.
        s = sub(s, #"\\left\\\{\s*\\begin\{(aligned|array)\}(\s*\{[lcr\s]*\})?(.*?)\\end\{\1\}\s*\\right\."#, .dotMatchesLineSeparators) { cases($0(3)) }
        s = sub(s, #"\\begin\{(cases)\}(.*?)\\end\{cases\}"#, .dotMatchesLineSeparators) { cases($0(2)) }
        s = sub(s, #"\{\s*\\left\\\{\s*\\begin\{cases\}"#, "\\begin{cases}")
        s = sub(s, #"\\displaystyle\s*"#, ""); s = s.replacingOccurrences(of: "\\dfrac", with: "\\frac").replacingOccurrences(of: "\\cfrac", with: "\\frac")
        s = sub(s, #"\\operatorname\{("# + std + #")\}"#) { "\\" + $0(1) }
        s = sub(s, underset) { "\\" + $0(2) + "_{" + $0(1) + "}" }
        // Plain TeX the reader writes for a root's index and a fraction of single tokens: «\root 3 \of {x-1}»,
        // «\frac 1 x», which the typesetter does not take.
        s = sub(s, #"\\root\s*(?:\{([^{}]*)\}|([A-Za-z0-9]+))\s*\\of\s*"#) { "\\sqrt[" + trim($0(1).isEmpty ? $0(2) : $0(1)) + "]" }
        s = sub(s, #"\\frac\s*([A-Za-z0-9])(?=\s*[{\\A-Za-z0-9])"#) { "\\frac{" + $0(1) + "}" }
        s = sub(s, #"\\frac\s*(\{[^{}]*\})\s*([A-Za-z0-9])"#) { "\\frac" + $0(1) + "{" + $0(2) + "}" }
        // An item's label the crop took in front of the formula («\text{( q )} \, \, \frac…»): the label is the
        // line's, not the formula's.
        let unlabelled = sub(s, #"^\s*\\(?:text|mathrm)\s*\{\s*\(?\s*(?:[a-z]|[ivx]{1,4})\s*\)\s*\}(?:\s*(?:\\[,;:! ]|\\q?quad|~))*\s*"#, "")
        if !trim(unlabelled).isEmpty { s = unlabelled }
        s = sub(s, #"^\s*[:;]\s*"#, "")
        s = trim(sub(s, #"(\\\\\s*)+$"#, ""))
        // Portuguese names: only where the page prints the Portuguese form (no page text: always).
        for (en, pt) in pt {
            let use = pageText.map { text in found(#"(?<![a-z])"# + pt + #"(?![a-z])"#, in: text) && !found(#"(?<![a-z])"# + en + #"(?![a-z])"#, in: text) } ?? true
            if use { s = sub(s, #"\\(?:operatorname\{)?"# + en + #"(?:\})?(?![A-Za-z])"#, "\\operatorname{" + pt + "}") }
        }
        return trim(s)
    }

    /// The rows of a piecewise body, cells unwrapped, the value before its "se" condition.
    private static func cases(_ body: String) -> String {
        var out: [String] = []
        for row in body.components(separatedBy: "\\\\") {
            let cells = row.components(separatedBy: "&").map { trim($0) }
                .map { cell in sub(cell, #"^\{\s*(\{\s*\})?\s*(.*?)\s*\}$"#, .dotMatchesLineSeparators) { $0(2) } }
                .filter { !$0.isEmpty && $0 != "{}" }
            guard !cells.isEmpty else { continue }
            let k = cells.firstIndex { $0.hasPrefix("\\text{se") } ?? cells.count
            let left = cells[..<k].joined(separator: " "), right = cells[k...].joined(separator: " ")
            out.append(left + (right.isEmpty ? "" : " & " + right))
        }
        return "\\begin{cases}" + out.joined(separator: " \\\\ ") + "\\end{cases}"
    }

    // MARK: Python's helpers

    /// `_group`: the offset just after the brace that closes the one at `start` (in scalars).
    private static func group(_ s: String, from start: Int) -> Int {
        let scalars = Array(s.unicodeScalars)
        var depth = 0
        for index in start..<scalars.count {
            if scalars[index] == "{" { depth += 1 } else if scalars[index] == "}" {
                depth -= 1
                if depth == 0 { return index + 1 }
            }
        }
        return scalars.count
    }

    /// `len(s.rstrip('\\ ').rstrip())`, in scalars.
    private static func rightTrimmed(_ s: String) -> Int {
        var scalars = Array(s.unicodeScalars)
        while let last = scalars.last, last == "\\" || last == " " { scalars.removeLast() }
        while let last = scalars.last, CharacterSet.whitespacesAndNewlines.contains(last) { scalars.removeLast() }
        return scalars.count
    }

    private static func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    private static func trimEnd(_ s: String) -> String {
        var scalars = Array(s.unicodeScalars)
        while let last = scalars.last, CharacterSet.whitespacesAndNewlines.contains(last) { scalars.removeLast() }
        return String(String.UnicodeScalarView(scalars))
    }

    private static func found(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func sub(_ s: String, _ pattern: String, _ literal: String) -> String {
        sub(s, pattern) { _ in literal }
    }

    /// `re.sub` with a function: every match replaced by what `make` builds from its groups (absent ones are "").
    private static func sub(_ s: String, _ pattern: String, _ options: NSRegularExpression.Options = [], _ make: (_ group: (Int) -> String) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return s }
        let ns = s as NSString
        var out = ""
        var last = 0
        for match in regex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: match.range.location - last))
            out += make { index in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
            last = match.range.location + match.range.length
        }
        return out + ns.substring(from: last)
    }
}
