//
//  GraphRelevance.swift
//  LearnLayer
//

import Foundation

/// Whether a curve explains this part. A proof by induction or a sum over the
/// naturals is not a continuous curve, so any curve there is decoration. A
/// derivative's sign or a limit is the shape of a curve, so when no formula
/// can be plotted the app sketches that shape itself.
enum GraphRelevance {
    /// The text the decision reads: the item and the part, not the rest of the group.
    static func text(question: String, part: ProblemSolution.Part?) -> String {
        FunctionGraph.pieces(question: question, part: part).map(\.text).joined(separator: "\n")
    }

    /// A curve here would only decorate: induction, or a sum or sequence over the naturals.
    static func isDecorative(_ text: String) -> Bool {
        let folded = fold(text)
        let induction = ["inducao", "induction", "induktion", "induccion", "recurrence", "hereditar"]
        if induction.contains(where: folded.contains) { return true }
        let sum = folded.contains("\\sum") || folded.contains("∑") || folded.contains("somatorio")
        let naturals = folded.contains("ℕ") || folded.contains("\\mathbb{n}") || folded.contains("natural")
        return sum && naturals && !explainsShape(folded)
    }

    /// A schematic curve for a derivative's sign or a limit, when the part
    /// reasons about the shape of a function it does not write out.
    static func sketch(_ text: String) -> ExplanationScript.Graph? {
        let flat = flatten(text)
        return derivativeSketch(flat) ?? limitSketch(flat)
    }

    // MARK: Derivative sign

    /// True when the part says the function falls ("g'(c) < 0"), false when it
    /// rises ("f′(x) > 0"), nil when it states no first derivative's sign.
    static func statedFall(_ text: String) -> Bool? {
        derivativeSign(flatten(text)).map(\.falls)
    }

    /// Whether a curve goes the way the stated sign says: strictly, with no
    /// flat stretch, across the middle half of its window. A curve that rises
    /// where the part says it falls contradicts the explanation beside it.
    static func agrees(_ graph: ExplanationScript.Graph, falls: Bool) -> Bool {
        guard graph.xMax > graph.xMin, let parsed = graph.parsed else { return false }
        let span = graph.xMax - graph.xMin
        let ys = (0...16).map { graph.y(at: graph.xMin + span * (0.25 + 0.5 * Double($0) / 16), expression: parsed) }
        guard ys.allSatisfy(\.isFinite), let low = ys.min(), let high = ys.max(), high - low > 1e-9 else { return false }
        let least = (high - low) * 0.005
        return zip(ys, ys.dropFirst()).allSatisfy { falls ? $0 - $1 > least : $1 - $0 > least }
    }

    private struct DerivativeSign {
        var name: String
        var argument: String?
        var falls: Bool
    }

    private static func derivativeSign(_ text: String) -> DerivativeSign? {
        let pattern = #"(?<![A-Za-z])([a-zA-Z])\s*['′](?!['′])\s*(?:\(\s*([^()]{1,6}?)\s*\))?\s*(<|>|≤|≥|\\lt|\\gt|\\leq?|\\geq?)\s*0(?!\d|[.,]\d)"#
        guard let match = firstMatch(pattern, in: text), let name = match[1], let sign = match[3] else { return nil }
        let falls = sign.contains("<") || sign.contains("≤") || sign.contains("lt") || sign.contains("le")
        return DerivativeSign(name: name, argument: match[2], falls: falls)
    }

    /// "g'(c) < 0" or "f′(x) > 0": the function falls or rises there. At a
    /// named point c the sketch marks c on the axis and brackets (c − δ, c + δ).
    private static func derivativeSketch(_ text: String) -> ExplanationScript.Graph? {
        guard let sign = derivativeSign(text) else { return nil }
        let point = sign.argument.flatMap { $0.count <= 3 && $0 != "x" && $0 != "t" ? $0 : nil }
        let variable = sign.argument == "t" ? "t" : "x"
        let center = 2.5, delta = 0.9
        let expression = sign.falls ? "3 - 0.8*(x-2.5) - 0.06*(x-2.5)^3" : "3 + 0.8*(x-2.5) + 0.06*(x-2.5)^3"
        var marks: [ExplanationScript.Graph.Mark] = []
        if let point {
            let slope = sign.falls ? -1.0 : 1.0
            func y(_ offset: Double) -> Double { 3 + slope * (0.8 * offset + 0.06 * offset * offset * offset) }
            marks = [
                .init(role: "value", x: center - delta, y: y(-delta), label: "\(point) − δ", step: nil),
                .init(role: "crossing", x: center, y: 0, label: point, step: nil),
                .init(role: "value", x: center + delta, y: y(delta), label: "\(point) + δ", step: nil),
            ]
        }
        return FunctionPlot.make(
            expression: expression, variable: "x", xMin: 0, xMax: 5,
            xLabel: variable, yLabel: "\(sign.name)(\(variable))", marks: marks
        )
    }

    // MARK: Limits

    /// "lim x→+∞ f(x) = 2" levels off; "lim x→a f(x) = +∞" climbs a wall.
    private static func limitSketch(_ text: String) -> ExplanationScript.Graph? {
        let infinity = #"[+-]?\s*(?:\\infty|∞|infinity)"#
        let pattern = #"lim\w*\s*_?\{?\s*([a-zA-Z])\s*(?:\\to|\\rightarrow|→|->)\s*("# + infinity + #"|[^\s{}=]{1,8})\s*\}?\s*([a-zA-Z])?\s*(?:\([^()]{0,12}\))?\s*=\s*("# + infinity + #"|[+-]?\d+(?:[.,]\d+)?)"#
        guard let match = firstMatch(pattern, in: text),
              let variable = match[1], let target = match[2], let result = match[4] else { return nil }
        let name = match[3] ?? "f"
        let yLabel = "\(name)(\(variable))"
        let towardsInfinity = isInfinite(target)
        if isInfinite(result) {
            let down = result.trimmingCharacters(in: .whitespaces).hasPrefix("-")
            return FunctionPlot.make(
                expression: down ? "-1/x^2" : "1/x^2", variable: "x", xMin: -2.5, xMax: 2.5,
                xLabel: variable, yLabel: yLabel
            )
        }
        guard towardsInfinity, let level = Double(result.replacingOccurrences(of: ",", with: ".")), level.isFinite else { return nil }
        let left = target.trimmingCharacters(in: .whitespaces).hasPrefix("-")
        let expression = "\(level) + 2/(1 + x^2)"
        let (xMin, xMax) = left ? (-8.0, 0.5) : (-0.5, 8.0)
        let asymptoteX = left ? xMin + (xMax - xMin) * 0.25 : xMin + (xMax - xMin) * 0.75
        let mark = ExplanationScript.Graph.Mark(
            role: "crossing", x: asymptoteX, y: level, label: "y = " + result.trimmingCharacters(in: .whitespaces), step: nil
        )
        return FunctionPlot.make(
            expression: expression, variable: "x", xMin: xMin, xMax: xMax,
            xLabel: variable, yLabel: yLabel, marks: [mark]
        )
    }

    // MARK: Text

    private static func explainsShape(_ folded: String) -> Bool {
        folded.contains("lim") || folded.range(of: #"[a-z]\s*['′]"#, options: .regularExpression) != nil
    }

    private static func isInfinite(_ text: String) -> Bool {
        text.contains("∞") || text.contains("infty") || text.contains("infinity")
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
    }

    private static func flatten(_ text: String) -> String {
        var text = text
        for token in ["\\left", "\\right", "\\,", "\\;", "\\!", "\\ ", "\\displaystyle", "\\limits", "$"] {
            text = text.replacingOccurrences(of: token, with: "")
        }
        text = text.replacingOccurrences(of: "^{\\prime}", with: "'").replacingOccurrences(of: "\\prime", with: "'")
        return text.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")
    }

    /// Capture groups of the first match; a group that did not take part is nil.
    private static func firstMatch(_ pattern: String, in text: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
    }
}
