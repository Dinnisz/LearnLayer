//
//  TextLayerMath.swift
//  LearnLayer
//

import Foundation

/// Spots a PDF text layer whose maths or figure came out as debris, which `FlattenedMath` does not catch:
/// the pieces of a tall bracket («⌠ | { | ⌡»), a matrix read row by row («( \1 0−1 1 0−1 \ )», «0 2 0»),
/// an exponent glued to its base («eAt», «= x2», «(−1)n»), a set or root the line cannot hold («{x∈R : …}»,
/// «]−√2,√2[∪{2}»), a circuit's labels in the sentence («X 1 CLK 1J 1K C1 Q1»).
/// Such text is not shown as it is: the question is read from its picture (`LocalQuestionReader`, then the
/// cloud's fast reading).
nonisolated enum TextLayerMath {
    /// Pieces of a bracket, brace or integral drawn in parts (U+239B…U+23B3), and the integral's two halves.
    private static let bracketPieces = CharacterSet(charactersIn: "\u{2320}\u{2321}")
        .union(CharacterSet(charactersIn: ("\u{239B}" as Unicode.Scalar)...("\u{23B3}" as Unicode.Scalar)))

    /// Short words of prose that are not maths, in Portuguese and English.
    private static let shortWords: Set<String> = [
        "a", "o", "e", "é", "à", "ao", "as", "os", "de", "da", "do", "em", "um", "se", "no", "na", "ou", "que",
        "an", "of", "to", "in", "is", "if", "or", "on", "at", "be", "by", "it",
    ]

    static func looksGarbled(_ text: String) -> Bool {
        if text.unicodeScalars.contains(where: bracketPieces.contains) { return true }
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if lostTeXSymbols(text) { return true }
        // A backslash before a digit, a space or a bracket is a matrix's bracket, not LaTeX («\{0}» is a set).
        if has(#"\\(?=[\s\d)]|$)"#) { return true }
        // An exponent set on the line: «eAt», «= x2», «(2−x2)», «(−1)n», «(x+1)2».
        if has(#"\be[A-Z][a-z]\b"#) || has(#"(?:=\s*|[−\-+*/·(])[a-z][23](?![\w(])"#) || has(#"\)(?:[a-z]|[23])(?![\w(])"#) {
            return true
        }
        // Primes read as zeros by the PDF's font: «y00 + 2y0 + 10y = tet + 1» is y'' + 2y' + 10y = teᵗ + 1
        // (CDI3 2024/25, ⌥-clicked in Preview on 8 Nov 2026). «y00»/«y000» is never a word or a number (lower case only: «S00», «Q00» are states of a circuit).
        if has(#"\b[a-z]0{2,3}\b"#) { return true }
        // A set or a root the line cannot hold: set-builder «{x∈R : …}», a union «[∪{2}», a root «√2» (its bar is lost).
        if has(#"\{[^{}]*∈[^{}]*[:|]"#) || has(#"[\[\]{}()]\s*∪|∪\s*[\[\]{(]"#) || text.contains("√") { return true }
        // A fraction set on the line: «(4 5 ,g(4 5 ))» is (4/5, g(4/5)), its bar lost and its digits apart.
        if has(#"[(\[,;]\s*[−-]?\d+\s+\d+\s*[,;)\]]"#) { return true }
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        // Bars that stand alone are the middle of a tall bracket.
        if tokens.filter({ $0 == "|" }).count >= 2 { return true }
        // A lone letter right after a closing brace or bracket is an exponent or index fallen off its line («} n»).
        for (previous, token) in zip(tokens, tokens.dropFirst())
        where token.count == 1 && token.first?.isLetter == true && !shortWords.contains(token.lowercased())
            && (previous.last == "}" || previous.last == "]") {
            return true
        }
        // A matrix row: three or more lone digits in a row.
        if run(in: tokens, length: 3, where: { $0.range(of: #"^[−-]?\d$"#, options: .regularExpression) != nil }) { return true }
        // A figure's labels: «CLK», «1J», «C1», «Q0», «Z», at least two with a letter and a digit.
        if labelRun(in: tokens) { return true }
        // Maths with no word of prose for a long stretch; an option's letter («B)») starts a new one.
        return run(in: tokens, length: 8) { token in
            let bare = token.trimmingCharacters(in: .punctuationCharacters)
            let isOption = token.range(of: #"^\(?[A-Ha-h][.)]$"#, options: .regularExpression) != nil
            return token.count <= 2 && !isOption && !shortWords.contains(bare.lowercased())
        }
    }

    /// A TeX paper whose fonts carry no Unicode map: its symbols come out as other characters — a prime as
    /// «f 0(x)», an arrow as «R ! R», «≠» as «6=», «∈» as «x 2 R», a root as «px2», «∀» as «8n» — an exponent
    /// sits on the line («x3/2ex»), a symbol is lost («pA () = (2 )», «tg x  x»), and accents are read through the
    /// wrong code page («combinaÁ„o», «polinÛmio»), a matrix space loses its «×» («M3 3(R)»).
    static func lostTeXSymbols(_ text: String) -> Bool {
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        return has(#"\b[a-zA-Z] 0\("#) || has(#"[\w)] ! [\w(]"#) || has(#"(?<![\d.])6= ?[\w(−-]"#)
            || has(#"\b[A-Za-z] 2 [A-Z]"#) || has(#"\bp[xyz]\d*\b"#) || has(#"\b8[a-z]\b"#)
            || has(#"\b[a-z]\d/\d"#) || has(#"\p{Ll}[ÀÁÂÃÈÉÊÌÍÒÓÔÕÙÚÛ„]"#)
            || has(#"[A-Za-z] \(\s*\)"#) || has(#"\(\d+ \)"#) || has(#"\b[A-Za-z] {2,}[A-Za-z]\b"#)
            // A space of matrices whose «×» is lost, with «∈» read as «2» before it, words glued: «A2M3 3(R)», «Mn n(R)».
            || has(#"(?<![a-z])M[0-9a-z]{1,2} [0-9a-z]{1,2} ?\([RCKQ]\)"#)
    }

    private static func run(in tokens: [String], length: Int, where matches: (String) -> Bool) -> Bool {
        var count = 0
        for token in tokens {
            count = matches(token) ? count + 1 : 0
            if count >= length { return true }
        }
        return false
    }

    private static func labelRun(in tokens: [String]) -> Bool {
        var count = 0, mixed = 0
        for token in tokens {
            guard token.range(of: #"^(?:CLK|[A-Z]{1,2}\d{1,2}|\d{1,2}[A-Z]{1,2}|[A-Z]|\d)$"#, options: .regularExpression) != nil else {
                count = 0; mixed = 0
                continue
            }
            count += 1
            if token.contains(where: \.isNumber), token.contains(where: \.isLetter) { mixed += 1 }
            if count >= 4, mixed >= 2 { return true }
        }
        return false
    }
}
