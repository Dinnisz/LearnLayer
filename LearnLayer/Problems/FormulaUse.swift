//
//  FormulaUse.swift
//  LearnLayer
//

import Foundation

/// Which course formulas belong beside the steps. A name the steps never
/// use, and a formula whose algebra never appears, stays off the stage.
enum FormulaUse {
    static func isReferenced(name: String, latex: String, in haystack: String) -> Bool {
        let hay = fold(haystack)
        let title = fold(name).trimmingCharacters(in: .whitespacesAndNewlines)
        if title.count >= 8, hay.contains(title) { return true }
        let words = title.split { !$0.isLetter }.map(String.init).filter { $0.count >= 5 && !generic.contains($0) }
        if words.contains(where: { hay.contains($0) }) { return true }
        let chunk = compact(latex)
        let body = compact(haystack)
        // The whole formula, not an 8-character slice: a slice of one identity
        // shows up inside unrelated algebra and pulls that identity on stage.
        return chunk.count >= 4 && body.contains(chunk)
    }

    /// Structural TeX, dropped so two different formulas don't match on `\frac`.
    private static func compact(_ latex: String) -> String {
        var text = latex.lowercased()
        for word in ["dfrac", "tfrac", "frac", "left", "right", "color", "text", "mathrm", "mathbf", "displaystyle", "begin", "end", "aligned", "qquad", "quad"] {
            text = text.replacingOccurrences(of: "\\\(word)", with: " ")
        }
        return String(text.filter { $0.isLetter || $0.isNumber })
    }

    private static let generic: Set<String> = [
        "limite", "limites", "notavel", "notable", "regra", "produto", "product", "rule",
        "formula", "formulas", "derivada", "derivative", "teorema", "theorem",
    ]

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
    }
}
