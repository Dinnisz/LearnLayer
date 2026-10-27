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

    // MARK: Where angles sit

    /// Spoken and written names of an angle, folded to one key.
    private static let angleNames: [String: String] = [
        "alfa": "alfa", "α": "alfa", "alpha": "alfa", "beta": "beta", "β": "beta",
        "gama": "gama", "γ": "gama", "gamma": "gama", "teta": "teta", "θ": "teta", "theta": "teta",
        "fi": "fi", "φ": "fi", "phi": "fi",
    ]

    /// (angle, vertex) claims such as "o ângulo alfa está em O", "α aparece em B",
    /// "alfa, com vértice em C". The vertex is one capital letter, as figures label points.
    static func angleLocations(in text: String) -> [(angle: String, point: String)] {
        let folded = text.folding(options: [.diacriticInsensitive], locale: nil)
        let names = "alfa|alpha|beta|gama|gamma|teta|theta|fi|phi|α|β|γ|θ|φ"
        let pattern = "(?<![A-Za-z])((?i:\(names)))(?![A-Za-z])[^.;!?]{0,60}?"
            + "(?i:\\b(?:esta|fica|aparece|situa-se|e|tem o vertice|com vertice|de vertice|vertice|is|at|sits)\\b)?"
            + "[^.;!?]{0,25}?(?i:\\b(?:em|no ponto|no vertice|at)\\s+)([A-Z])\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = folded as NSString
        return regex.matches(in: folded, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            let raw = ns.substring(with: match.range(at: 1)).lowercased()
            guard let angle = angleNames[raw] else { return nil }
            return (angle, ns.substring(with: match.range(at: 2)))
        }
    }

    /// Angles the speech puts at two different vertices ("alfa: O, B"). An angle has one
    /// vertex, so this is the model correcting itself mid-answer.
    static func conflictingAngleLocations(spoken: String) -> [String] {
        var seen: [String: [String]] = [:]
        var order: [String] = []
        for claim in angleLocations(in: spoken) {
            if seen[claim.angle] == nil { order.append(claim.angle) }
            if !(seen[claim.angle] ?? []).contains(claim.point) { seen[claim.angle, default: []].append(claim.point) }
        }
        return order.compactMap { angle in
            let points = seen[angle] ?? []
            return points.count > 1 ? "\(angle): " + points.joined(separator: ", ") : nil
        }
    }

    /// Angle positions the speech states that the steps and figure description never give.
    /// A source supports "alfa at B" when it states the same, or names the angle with B
    /// close by (e.g. "α, em B", "ângulo OBC = α"). No sources, nothing to judge by.
    static func unsupportedAngleLocations(spoken: String, sources: String) -> [String] {
        let known = sources.folding(options: [.diacriticInsensitive], locale: nil)
        guard !known.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let stated = Set(angleLocations(in: known).map { "\($0.angle)@\($0.point)" })
        var flagged: [String] = []
        for claim in angleLocations(in: spoken) {
            let key = "\(claim.angle)@\(claim.point)"
            if stated.contains(key) || flagged.contains(key) { continue }
            if mentionsNear(angle: claim.angle, point: claim.point, in: known) { continue }
            flagged.append(key)
        }
        return flagged.map { $0.replacingOccurrences(of: "@", with: " at ") }
    }

    private static func mentionsNear(angle: String, point: String, in text: String) -> Bool {
        let spellings = angleNames.filter { $0.value == angle }.map { NSRegularExpression.escapedPattern(for: $0.key) }
        let names = spellings.joined(separator: "|")
        // The angle within 12 characters of the point, either way round, or a three-letter
        // angle name with the point in the middle ("OBC") next to the symbol.
        let patterns = [
            "(?i:\(names))[^.;\\n]{0,12}\\b\(point)\\b",
            "\\b\(point)\\b[^.;\\n]{0,12}(?i:\(names))",
            "\\b[A-Z]\(point)[A-Z]\\b[^.;\\n]{0,8}(?i:\(names))",
        ]
        return patterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }

    /// Phrases that mean the speech is correcting itself while talking.
    private static let selfCorrections = ["alias,", "quer dizer", "na verdade", "ou melhor", "corrijo", "enganei-me", "perdao,", "i mean", "actually,"]

    static func selfCorrections(spoken: String) -> [String] {
        let said = normalized(spoken)
        return selfCorrections.filter { said.contains($0) }
    }

    /// Everything that looks wrong in a spoken reply against its sources. Empty when clean.
    /// The caller logs these; nothing here calls a model.
    static func issues(spoken: String, sources: String) -> [String] {
        unsupportedRelations(spoken: spoken, sources: sources).map { "relation: \($0)" }
            + conflictingAngleLocations(spoken: spoken).map { "angle moves: \($0)" }
            + unsupportedAngleLocations(spoken: spoken, sources: sources).map { "angle not in sources: \($0)" }
            + selfCorrections(spoken: spoken).map { "self-correction: \($0)" }
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }

    private static func containsWord(_ text: String, _ word: String) -> Bool {
        text.range(of: "\\b\(word)\\b", options: .regularExpression) != nil
    }
}
