//
//  FlattenedMath.swift
//  LearnLayer
//

import Foundation

/// Spots PDF or Accessibility text whose maths lost its layout: a sum read as «n k=1 k 2 = n(n + 1) 4»,
/// a root of a fraction as «arcsen x 1+x2». Such text cannot be typeset as it is; the model reads
/// the picture instead and the question is drawn from its LaTeX.
nonisolated enum FlattenedMath {
    /// Signs that only a sum, a product, an integral or the brace of a piecewise definition leaves behind.
    private static let structuralSigns = CharacterSet(charactersIn: "∑∏∫∮⎧⎨⎩⎪⎡⎢⎣⎤⎥⎦")

    private static let functionNames = #"(?:arcsen|arcsin|arccos|arctg|arctan|senh|sinh|cosh|tgh|tanh|sen|sin|cos|tg|tan|cotg|cot|ln|log|lim|exp)"#

    static func looksFlattened(_ text: String) -> Bool {
        if text.unicodeScalars.contains(where: structuralSigns.contains) { return true }
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        if lines.contains(where: lineLooksFlattened) { return true }
        // A PDF's text layer puts each piece of a display formula on a line of its own («n», «k=1», «k», «2»):
        // the run of lines with no word of prose, read as one line.
        var pieces: [String] = []
        for line in lines + [""] {
            let bare = line.replacingOccurrences(of: functionNames, with: " ", options: [.regularExpression, .caseInsensitive])
            // An option ("A) 12 V") is a line of its own, never a piece of the formula above it.
            let isOption = line.range(of: #"^\(?[A-Ea-e][.)]\s"#, options: .regularExpression) != nil
            if !line.isEmpty, !isOption, bare.range(of: #"[A-Za-zÀ-ÿ]{4,}"#, options: .regularExpression) == nil {
                pieces.append(line)
                continue
            }
            if pieces.count >= 2, lineLooksFlattened(pieces.joined(separator: " ")) { return true }
            pieces = []
        }
        // The numerator and the denominator of a fraction, each on a line of its own.
        var run = 0
        for line in lines {
            run = line.count <= 2 && line.range(of: #"^[a-z0-9]{1,2}$"#, options: .regularExpression) != nil ? run + 1 : 0
            if run >= 3 { return true }
        }
        return false
    }

    /// A line that is only a formula (no word of prose) and shows the marks of lost layout: a
    /// letter with its exponent apart («k 2»), a closing bracket followed by a stray term («(cosh x) x»),
    /// a bound of a sum with no sign («n k=1»), a function with its exponent glued on («1+x2»),
    /// an exponent glued between letters («e2t») or a derivative laid flat («dy dt»).
    static func lineLooksFlattened(_ line: String) -> Bool {
        guard isFormulaOnly(line) else { return false }
        func has(_ pattern: String) -> Bool { line.range(of: pattern, options: .regularExpression) != nil }
        if has(#"^[a-z]\s+[a-z]\s*=\s*\d"#) { return true }
        if has(#"\b[a-z]\s+\d\b"#) || has(#"\)\s+(?:\d\b|[a-z]\b)"#) || has(#"\b\d\s+\("#) { return true }
        if has(#"\b"# + functionNames + #"\b"#), has(#"\b\d*[+\-]?\d*[a-z]\d\b"#) || has(#"\s\d$"#) { return true }
        // An exponent glued between two letters («ye2t» for y·e^{2t}, «y2et» for y²eᵗ) and a derivative's
        // fraction laid flat («dy dt» for dy/dt): CDI3 2025/26, question 2, went to the model as such text.
        if has(#"[a-zα-ω]\d+[a-zα-ω]"#) || has(#"\bd[a-z]\s+d[a-z]\b"#) { return true }
        return false
    }

    /// Nothing in the line is a word of prose: its letters come in runs of up to three, or are a function's name.
    private static func isFormulaOnly(_ line: String) -> Bool {
        let bare = line.replacingOccurrences(of: functionNames, with: " ", options: [.regularExpression, .caseInsensitive])
        guard bare.range(of: #"[A-Za-zÀ-ÿ]{4,}"#, options: .regularExpression) == nil else { return false }
        let tokens = bare.split(separator: " ")
        guard tokens.count >= 3 || line.count != bare.count else { return false }
        return bare.range(of: #"[0-9=+\-−×·/^()]"#, options: .regularExpression) != nil
    }
}
