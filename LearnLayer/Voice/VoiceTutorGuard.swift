//
//  VoiceTutorGuard.swift
//  LearnLayer
//

import Foundation

/// Cheap local checks on a spoken reply, against what is actually on screen: a curve is
/// drawn only when the steps use that function, and a geometric relation is spoken only
/// when the steps or the figure description state it. No network, no model.
nonisolated enum VoiceTutorGuard {
    /// Function names a plot expression can use, and the words a step uses for each.
    private static let functionWords: [String: [String]] = [
        "sin": ["sin", "sen", "seno"], "cos": ["cos", "coseno", "cosseno"],
        "tan": ["tan", "tg", "tangente"], "cot": ["cot", "cotg", "cotangente"],
        "ln": ["ln", "log", "logaritmo"], "exp": ["exp", "e^", "exponencial"],
        "sqrt": ["sqrt", "raiz", "raiz quadrada", "√"], "abs": ["abs", "módulo", "modulo", "|"],
    ]

    /// Whether the plot's function is one the sources talk about. With no sources there is
    /// nothing to judge by, so the plot stays.
    static func plotIsUsed(expression: String, variable: String, sources: String) -> Bool {
        let text = normalized(sources)
        guard !text.isEmpty else { return true }
        let expr = expression.lowercased()
        var named = false
        for (name, words) in functionWords where containsWord(expr, name) {
            named = true
            if !words.contains(where: { text.contains($0) }) { return false }
        }
        // a^x: an exponential only when the steps write one.
        let flat = expr.replacingOccurrences(of: " ", with: "")
        if flat.contains("^\(variable.lowercased())") || flat.contains("^(\(variable.lowercased()))") {
            if !text.contains("^") && !text.contains("exponencial") && !text.contains("exp") { return false }
        }
        if named { return true }
        // A plain polynomial or ratio: every number it carries (besides 0, 1, 2) is in the text.
        let digits = expr.split(whereSeparator: { !($0.isNumber || $0 == ".") }).map(String.init)
        for number in digits where !["0", "1", "2", ""].contains(number) {
            if !text.contains(number) { return false }
        }
        return true
    }

    /// The reply without plots of a function the steps never use. Marks keep their own
    /// offsets, so dropping one does not move the others.
    static func droppingUnusedPlots(_ reply: VoiceTutorReply, sources: String) -> VoiceTutorReply {
        var copy = reply
        copy.drawing = reply.drawing.filter { command in
            guard case .plot(let expression, let variable, _, _) = command.kind else { return true }
            return plotIsUsed(expression: expression, variable: variable, sources: sources)
        }
        return copy
    }

    /// Geometric relations the speech asserts (words and the sources' own words for them).
    private static let relations: [(name: String, spoken: [String], source: [String])] = [
        ("symmetric", ["simétric", "simetric", "simétrico"], ["simétric", "simetric", "symmetric", "reflet"]),
        ("midpoint", ["ponto médio", "ponto medio", "meio de"], ["médio", "medio", "midpoint", "metade"]),
        ("perpendicular", ["perpendicular"], ["perpendicular", "⊥", "perp", "90"]),
        ("parallel", ["paralel"], ["paralel", "parallel", "∥"]),
        ("bisector", ["bissetriz", "mediatriz"], ["bissetriz", "mediatriz", "bisector"]),
        ("collinear", ["alinhad", "colinear", "colineares", "esta entre", "estao entre", "entre eles", "entre elas", "fica entre"],
         ["alinhad", "colinear", "collinear", "esta entre", "estao entre", "between", "entre eles", "entre elas"]),
        ("diameter", ["diametro", "diametralmente"], ["diametro", "diameter"]),
        ("right angle", ["ângulo reto", "angulo reto", "ângulo recto"], ["reto", "recto", "right angle", "90"]),
    ]

    /// Relations the spoken text states that neither the steps, the question nor the figure
    /// description mention. Empty means nothing looks invented.
    static func unsupportedRelations(spoken: String, sources: String) -> [String] {
        let said = normalized(spoken)
        let known = normalized(sources)
        guard !known.isEmpty else { return [] }
        return relations.compactMap { relation in
            guard relation.spoken.contains(where: { said.contains(normalized($0)) }) else { return nil }
            return relation.source.contains(where: { known.contains(normalized($0)) }) ? nil : relation.name
        }
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }

    private static func containsWord(_ text: String, _ word: String) -> Bool {
        text.range(of: "\\b\(word)\\b", options: .regularExpression) != nil
    }
}
