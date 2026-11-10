//
//  FunctionGraph.swift
//  LearnLayer
//

import Foundation

/// A curve for a function study, read from the formulas themselves.
/// Bolzano, the intermediate-value theorem, continuity, monotonicity, extrema,
/// limits and roots are the same picture in every language: a function of one
/// variable, values at the ends of an interval, and a level the curve crosses.
enum FunctionGraph {
    struct Piece {
        var text: String
        /// 1-based card, when this text is one step. Nil is the question or the answer.
        var step: Int?
    }

    struct Spec {
        var name: String
        var expression: String
        var variable: String
        var xMin: Double
        var xMax: Double
        var marks: [ExplanationScript.Graph.Mark]
        var curveStep: Int?
    }

    /// Physics, chemistry and text subjects are not a function graph.
    /// An empty or unrecognised subject is decided by the formulas.
    static func accepts(subject: String?) -> Bool {
        let folded = (subject ?? "")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en"))
            .lowercased()
        if folded.isEmpty { return true }
        let blocked = [
            "fisic", "physic", "quimic", "chemi", "biolog", "geolog", "histor",
            "filosof", "philosoph", "portugu", "literat", "geograf", "geograph", "econom",
        ]
        return !blocked.contains { folded.contains($0) }
    }

    /// The curve, the endpoint values and the crossing, or nil when the text
    /// has no plottable function of one variable.
    static func spec(pieces: [Piece]) -> Spec? {
        let flat = pieces.map { Piece(text: flatten($0.text), step: $0.step) }
        guard let definition = definition(in: flat) else { return nil }
        let samples = evaluations(of: definition.name, in: flat)
        let window = domain(in: flat.map(\.text).joined(separator: "\n"), around: samples.map(\.x))
        var marks: [ExplanationScript.Graph.Mark] = samples.map { sample in
            let y = value(definition.expression, variable: definition.variable, at: sample.x) ?? sample.y
            return ExplanationScript.Graph.Mark(
                role: "value", x: sample.x, y: y, label: sample.label, step: sample.step
            )
        }
        if let crossing = crossing(
            expression: definition.expression, variable: definition.variable, name: definition.name,
            samples: samples, pieces: flat
        ) {
            marks.append(crossing)
        }
        return Spec(
            name: definition.name, expression: definition.expression, variable: definition.variable,
            xMin: window.0, xMax: window.1, marks: marks, curveStep: definition.step
        )
    }

    // MARK: Definition

    private struct Definition {
        var name: String
        var variable: String
        var expression: String
        var step: Int?
    }

    private static func definition(in pieces: [Piece]) -> Definition? {
        guard let regex = try? NSRegularExpression(
            pattern: #"(?<![A-Za-z])([A-Za-z])\s*\(\s*([A-Za-z])\s*\)\s*=\s*((?:\\.|[^\n;<>])+)"#
        ) else { return nil }
        var found: [Definition] = []
        for piece in pieces {
            let text = piece.text
            let range = NSRange(text.startIndex..., in: text)
            for match in regex.matches(in: text, range: range) {
                guard match.numberOfRanges == 4,
                      let nameRange = Range(match.range(at: 1), in: text),
                      let variableRange = Range(match.range(at: 2), in: text),
                      let rawRange = Range(match.range(at: 3), in: text) else { continue }
                let name = String(text[nameRange])
                let variable = String(text[variableRange]).lowercased()
                let raw = cut(String(text[rawRange]))
                let ascii = formulaASCII(raw)
                guard let parsed = try? Expression(ascii), parsed.variables == Set([variable]) else { continue }
                found.append(Definition(name: name, variable: variable, expression: ascii, step: piece.step))
            }
        }
        let summed = sums(of: found, in: pieces)
        let summedNames = Set(summed.map(\.name))
        found.append(contentsOf: summed)
        let scored = found.map { item -> (Definition, Int) in
            let uses = evaluations(of: item.name, in: pieces).count
            return (item, uses)
        }
        return scored.max { lhs, rhs in
            // g(x) = f(x) + x, with opposite signs at the ends, is the curve the
            // theorem is about. A picture of f, or of the line y = −x, is not.
            let leftSum = summedNames.contains(lhs.0.name) && changesSign(lhs.0, in: pieces)
            let rightSum = summedNames.contains(rhs.0.name) && changesSign(rhs.0, in: pieces)
            if leftSum != rightSum { return rightSum }
            if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
            return lhs.0.expression.count < rhs.0.expression.count
        }?.0
    }

    /// `g(x) = f(x) + x` once `f` has a closed form in the same text.
    private static func sums(of bases: [Definition], in pieces: [Piece]) -> [Definition] {
        guard let regex = try? NSRegularExpression(
            pattern: #"(?<![A-Za-z])([A-Za-z])\s*\(\s*([A-Za-z])\s*\)\s*=\s*([A-Za-z])\s*\(\s*\2\s*\)\s*([+\-])\s*([^;\n<>=]+)"#
        ) else { return [] }
        var found: [Definition] = []
        for piece in pieces {
            let text = piece.text
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard match.numberOfRanges == 6,
                      let nameRange = Range(match.range(at: 1), in: text),
                      let variableRange = Range(match.range(at: 2), in: text),
                      let baseRange = Range(match.range(at: 3), in: text),
                      let opRange = Range(match.range(at: 4), in: text),
                      let termRange = Range(match.range(at: 5), in: text) else { continue }
                let name = String(text[nameRange])
                let variable = String(text[variableRange]).lowercased()
                let base = String(text[baseRange])
                guard name != base else { continue }
                let term = formulaASCII(cut(String(text[termRange])))
                let candidates = bases.filter { $0.name == base && $0.variable == variable }
                for baseDefinition in candidates {
                    let ascii = "(\(baseDefinition.expression))\(text[opRange])(\(term))"
                    guard let parsed = try? Expression(ascii), parsed.variables == Set([variable]) else { continue }
                    let built = Definition(name: name, variable: variable, expression: ascii, step: piece.step)
                    // f(x) = −x makes g(x) = f(x) + x the zero line. The endpoints
                    // say otherwise, so that base is not the function being added.
                    guard agreesWithEndpoints(built, in: pieces) else { continue }
                    found.append(built)
                }
            }
        }
        return found
    }

    /// The written endpoints, not the curve. A sum that is identically zero
    /// while the solution says g(−1) = 5/2 and g(0) = 4 − e³ is the wrong f.
    private static func agreesWithEndpoints(_ definition: Definition, in pieces: [Piece]) -> Bool {
        let samples = evaluations(of: definition.name, in: pieces)
        guard samples.count >= 2 else { return true }
        for sample in samples {
            guard let y = value(definition.expression, variable: definition.variable, at: sample.x) else { return false }
            let tolerance = max(0.15 * max(abs(sample.y), 1), 0.2)
            if abs(y - sample.y) > tolerance { return false }
        }
        return true
    }

    private static func changesSign(_ definition: Definition, in pieces: [Piece]) -> Bool {
        let samples = evaluations(of: definition.name, in: pieces)
        return samples.contains { $0.y > 0 } && samples.contains { $0.y < 0 }
    }

    /// The question and one part, in the order a curve is read from them.
    static func pieces(question: String, part: ProblemSolution.Part?) -> [Piece] {
        var pieces = [Piece(text: question, step: nil)]
        guard let part else { return pieces }
        for text in [part.asks, part.topic ?? "", part.hint, part.answer.text, part.answerLatex ?? ""] + part.steps {
            pieces.append(Piece(text: text, step: nil))
        }
        for (index, card) in (part.cards ?? []).enumerated() {
            let text = [card.title, card.note ?? "", card.latex].joined(separator: "\n")
            pieces.append(Piece(text: text, step: index + 1))
        }
        return pieces
    }

    /// The curve of a sign-changing auxiliary function, laid out by the app.
    /// Nil when the closed form does not meet the written endpoints, so a
    /// picture of the zero line is not offered in place of g.
    static func illustration(
        question: String, part: ProblemSolution.Part, model: ExplanationScript.Graph?, language: String
    ) -> Illustration? {
        let seeded = seeding(pieces(question: question, part: part), with: model)
        guard let spec = spec(pieces: seeded) else { return nil }
        let values = spec.marks.filter { $0.role == "value" }
        guard values.contains(where: { $0.y > 0 }), values.contains(where: { $0.y < 0 }) else { return nil }
        var template = IllustrationTemplate(kind: .function, f: spec.expression, xMin: spec.xMin, xMax: spec.xMax)
        template.marks = values.map { IllustrationTemplate.Mark(x: format($0.x), text: $0.label) }
        let built = template.compile(language: language)
        guard !built.elements.isEmpty else { return nil }
        let scene = Illustration(
            title: spec.name, width: 10, height: 6,
            parameters: built.parameters, elements: built.elements, template: template
        )
        guard CompiledIllustration(scene).isDrawable else { return nil }
        return scene
    }

    /// The model's curve, named by its y label, so `g(x) = f(x) + x` can use that f.
    static func seeding(_ pieces: [Piece], with graph: ExplanationScript.Graph?) -> [Piece] {
        guard let graph, let name = plottedName(graph.yLabel),
              let parsed = graph.parsed, parsed.variables == Set([graph.variable]) else { return pieces }
        var copy = pieces
        copy.append(Piece(text: "\(name)(\(graph.variable))=\(graph.expression)", step: nil))
        return copy
    }

    /// "f(x)" or "f" — the function a graph's vertical axis names.
    static func plottedName(_ label: String) -> String? {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        guard let regex = try? NSRegularExpression(pattern: #"^([A-Za-z])(?:\s*\(\s*[A-Za-z]\s*\))?$"#),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              match.numberOfRanges == 2, let range = Range(match.range(at: 1), in: trimmed) else { return nil }
        return String(trimmed[range])
    }

    // MARK: Endpoint values

    private struct Sample {
        var x: Double
        var y: Double
        var label: String
        var step: Int?
        var comparedTo: Double?
        var above: Bool?
    }

    private static func evaluations(of name: String, in pieces: [Piece]) -> [Sample] {
        let pattern = "(?<![A-Za-z])" + NSRegularExpression.escapedPattern(for: name)
            + #"\s*\(\s*(-?\d+(?:[.,]\d+)?)\s*\)\s*=\s*((?:\\.|[^\n;<>])+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var samples: [Sample] = []
        for piece in pieces {
            let text = piece.text
            let range = NSRange(text.startIndex..., in: text)
            for match in regex.matches(in: text, range: range) {
                guard match.numberOfRanges == 3,
                      let xRange = Range(match.range(at: 1), in: text),
                      let rawRange = Range(match.range(at: 2), in: text),
                      let x = Double(text[xRange].replacingOccurrences(of: ",", with: ".")) else { continue }
                let raw = cut(String(text[rawRange]))
                let ascii = formulaASCII(raw)
                guard let parsed = try? Expression(ascii), parsed.variables.isEmpty,
                      let y = finite(parsed.evaluate([:])) else { continue }
                let relation = relation(after: match.range, in: text)
                let shown = display(raw)
                let sign: String
                if let relation {
                    sign = " " + relation.symbol + " " + format(relation.level)
                } else {
                    sign = y > 0 ? " > 0" : y < 0 ? " < 0" : " = 0"
                }
                let label = "\(name)(\(display(String(text[xRange])))) = \(shown)" + sign
                samples.append(Sample(
                    x: x, y: y, label: label, step: piece.step,
                    comparedTo: relation?.level, above: relation.map { $0.above }
                ))
            }
        }
        var unique: [Sample] = []
        for sample in samples where !unique.contains(where: { abs($0.x - sample.x) < 1e-9 }) {
            unique.append(sample)
        }
        return unique
    }

    private struct Relation {
        var above: Bool
        var level: Double
        var symbol: String
    }

    /// The inequality written just after the value: `> 0`, `< 0`, `\geq 3`.
    private static func relation(after match: NSRange, in text: String) -> Relation? {
        let start = match.location + match.length
        guard start < (text as NSString).length else { return nil }
        let tail = (text as NSString).substring(from: start)
        guard let regex = try? NSRegularExpression(
            pattern: #"^\s*(?:\\(?:geq|ge|leq|le|gt|lt)|>=|<=|>|<)\s*(-?\d+(?:[.,]\d+)?)"#
        ), let found = regex.firstMatch(in: tail, range: NSRange(tail.startIndex..., in: tail)),
              found.numberOfRanges == 2,
              let symbolRange = Range(NSRange(location: found.range.location, length: found.range(at: 1).location - found.range.location), in: tail),
              let levelRange = Range(found.range(at: 1), in: tail),
              let level = Double(tail[levelRange].replacingOccurrences(of: ",", with: ".")) else { return nil }
        let symbol = tail[symbolRange].replacingOccurrences(of: "\\", with: "")
            .trimmingCharacters(in: .whitespaces)
        let above = symbol == ">" || symbol == ">=" || symbol == "gt" || symbol == "geq" || symbol == "ge"
        let written = above ? (symbol.contains("=") || symbol == "geq" || symbol == "ge" ? "≥" : ">")
            : (symbol.contains("=") || symbol == "leq" || symbol == "le" ? "≤" : "<")
        return Relation(above: above, level: level, symbol: written)
    }

    // MARK: The level the curve crosses

    private static func crossing(
        expression: String, variable: String, name: String, samples: [Sample], pieces: [Piece]
    ) -> ExplanationScript.Graph.Mark? {
        if samples.count < 2 {
            return crossingOnTheInterval(expression: expression, variable: variable, name: name, pieces: pieces)
        }
        let level = targetLevel(samples: samples, name: name, pieces: pieces)
        let ordered = samples.sorted { $0.x < $1.x }
        guard let left = ordered.first, let right = ordered.last, right.x > left.x else { return nil }
        let leftValue = value(expression, variable: variable, at: left.x) ?? left.y
        let rightValue = value(expression, variable: variable, at: right.x) ?? right.y
        guard let root = root(of: expression, variable: variable, from: left.x, to: right.x, level: level, left: leftValue, right: rightValue)
        else { return nil }
        let step = levelStep(name: name, level: level, pieces: pieces)
        return ExplanationScript.Graph.Mark(
            role: "crossing", x: root, y: level,
            label: "\(name) = \(format(level))", step: step
        )
    }

    /// A stated level and an interval, when the ends themselves are not evaluated.
    private static func crossingOnTheInterval(
        expression: String, variable: String, name: String, pieces: [Piece]
    ) -> ExplanationScript.Graph.Mark? {
        guard let level = statedLevel(name: name, pieces: pieces) else { return nil }
        let text = pieces.map(\.text).joined(separator: "\n")
        guard let interval = intervals(in: text).filter({ $0.1 > $0.0 }).min(by: { $0.1 - $0.0 < $1.1 - $1.0 }),
              let left = value(expression, variable: variable, at: interval.0),
              let right = value(expression, variable: variable, at: interval.1),
              let root = root(of: expression, variable: variable, from: interval.0, to: interval.1, level: level, left: left, right: right)
        else { return nil }
        return ExplanationScript.Graph.Mark(
            role: "crossing", x: root, y: level,
            label: "\(name) = \(format(level))", step: levelStep(name: name, level: level, pieces: pieces)
        )
    }

    /// The constant the two ends are compared with, otherwise 0 when the signs differ.
    private static func targetLevel(samples: [Sample], name: String, pieces: [Piece]) -> Double {
        let compared = samples.compactMap(\.comparedTo)
        if let first = compared.first, compared.allSatisfy({ abs($0 - first) < 1e-9 }),
           samples.contains(where: { $0.above == true }), samples.contains(where: { $0.above == false }) {
            return first
        }
        if samples.contains(where: { $0.y > 0 }), samples.contains(where: { $0.y < 0 }) { return 0 }
        if let stated = statedLevel(name: name, pieces: pieces) { return stated }
        return 0
    }

    /// `h(c) = 0` or `h(x) = 3`: a constant the solution says the function equals.
    private static func statedLevel(name: String, pieces: [Piece]) -> Double? {
        let pattern = "(?<![A-Za-z])" + NSRegularExpression.escapedPattern(for: name)
            + #"\s*\(\s*[A-Za-z]\s*\)\s*=\s*(-?\d+(?:[.,]\d+)?)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        for piece in pieces {
            let text = piece.text
            guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  match.numberOfRanges == 2,
                  let levelRange = Range(match.range(at: 1), in: text),
                  let level = Double(text[levelRange].replacingOccurrences(of: ",", with: ".")) else { continue }
            return level
        }
        return nil
    }

    /// The step that says the function equals the level inside the interval, not an endpoint value.
    private static func levelStep(name: String, level: Double, pieces: [Piece]) -> Int? {
        let pattern = "(?<![A-Za-z])" + NSRegularExpression.escapedPattern(for: name)
            + #"\s*\(\s*[A-Za-z]\s*\)\s*=\s*(-?\d+(?:[.,]\d+)?)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        var step: Int?
        for piece in pieces {
            let text = piece.text
            guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  match.numberOfRanges == 2,
                  let levelRange = Range(match.range(at: 1), in: text),
                  let found = Double(text[levelRange].replacingOccurrences(of: ",", with: ".")),
                  abs(found - level) < 1e-6 else { continue }
            if let pieceStep = piece.step { step = pieceStep }
        }
        return step
    }

    private static func root(
        of expression: String, variable: String, from low: Double, to high: Double, level: Double,
        left: Double, right: Double
    ) -> Double? {
        guard (left - level) * (right - level) < 0 else { return nil }
        var a = low, b = high
        var fa = left - level, fb = right - level
        for _ in 0..<60 {
            let mid = (a + b) / 2
            guard let y = value(expression, variable: variable, at: mid) else { return nil }
            let fm = y - level
            if abs(fm) < 1e-7 || abs(b - a) < 1e-6 { return mid }
            if fa * fm <= 0 { b = mid; fb = fm } else { a = mid; fa = fm }
        }
        _ = fb
        return (a + b) / 2
    }

    private static func value(_ expression: String, variable: String, at x: Double) -> Double? {
        guard let parsed = try? Expression(expression) else { return nil }
        return finite(parsed.evaluate([variable: x]))
    }

    // MARK: Domain

    private static func domain(in text: String, around xs: [Double]) -> (Double, Double) {
        let finiteIntervals = intervals(in: text).filter { $0.1 > $0.0 && $0.1 - $0.0 < 1e6 }
        let covering = finiteIntervals.filter { interval in xs.allSatisfy { $0 >= interval.0 - 1e-6 && $0 <= interval.1 + 1e-6 } }
        if let interval = (covering.isEmpty ? finiteIntervals : covering).min(by: { $0.1 - $0.0 < $1.1 - $1.0 }) {
            let span = interval.1 - interval.0
            let pad = max(0.25, span * 0.05)
            return (interval.0 - pad, interval.1 + pad)
        }
        if let low = xs.min(), let high = xs.max(), high > low {
            let pad = max(0.25, (high - low) * 0.15)
            return (low - pad, high + pad)
        }
        return (-5, 5)
    }

    /// "[0, 4]", "]-2; 5[", and "0 ≤ x ≤ 4" ("0 <= x <= 4", "0 \\le x \\le 4") as a question writes them.
    static func intervals(in text: String) -> [(Double, Double)] {
        let normalised = text.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")
        guard let regex = try? NSRegularExpression(
            pattern: #"[\[\]\(]\s*(-?\d+(?:[.,]\d+)?)\s*[,;]\s*(-?\d+(?:[.,]\d+)?)\s*[\[\]\)]"#
        ) else { return [] }
        return regex.matches(in: normalised, range: NSRange(normalised.startIndex..., in: normalised)).compactMap { match in
            pair(match, in: normalised)
        } + chainedIntervals(in: normalised)
    }

    /// "a ≤ x ≤ b" (or with <, <=, ⩽, \\le, \\leq, \\lt): the interval between the bounds.
    static func chainedIntervals(in text: String) -> [(Double, Double)] {
        let below = #"(?:<=|≤|⩽|<|\\leqslant|\\leq|\\le|\\lt)"#
        let number = #"(-?\d+(?:[.,]\d+)?)"#
        guard let regex = try? NSRegularExpression(
            pattern: number + #"\s*"# + below + #"\s*[A-Za-z]\s*"# + below + #"\s*"# + number
        ) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { pair($0, in: text) }
    }

    private static func pair(_ match: NSTextCheckingResult, in normalised: String) -> (Double, Double)? {
        guard match.numberOfRanges == 3,
              let lowRange = Range(match.range(at: 1), in: normalised),
              let highRange = Range(match.range(at: 2), in: normalised),
              let low = Double(normalised[lowRange].replacingOccurrences(of: ",", with: ".")),
              let high = Double(normalised[highRange].replacingOccurrences(of: ",", with: ".")) else { return nil }
        return (low, high)
    }

    // MARK: Formulas

    private static func flatten(_ text: String) -> String {
        var text = text
        for token in ["\\left", "\\right", "\\,", "\\;", "\\!", "\\ "] {
            text = text.replacingOccurrences(of: token, with: "")
        }
        text = text.replacingOccurrences(of: #"\\color\{[^{}]*\}"#, with: "", options: .regularExpression)
        return text.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")
    }

    /// LaTeX reduced to the ASCII the expression parser reads.
    static func formulaASCII(_ text: String) -> String {
        var text = flatten(text)
        let superscripts: [Character: Character] = [
            "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9",
        ]
        var expanded = ""
        for character in text {
            if let digit = superscripts[character] {
                expanded.append("^")
                expanded.append(digit)
            } else {
                expanded.append(character)
            }
        }
        text = expanded
        text = text.replacingOccurrences(of: #"e\s*\^\s*\{([^{}]*)\}"#, with: "exp($1)", options: .regularExpression)
        text = text.replacingOccurrences(of: #"e\s*\^\s*(\d+)"#, with: "exp($1)", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\^\s*\{([^{}]*)\}"#, with: "^($1)", options: .regularExpression)
        let frac = try? NSRegularExpression(pattern: #"\\(?:tfrac|dfrac|frac)\s*\{([^{}]+)\}\{([^{}]+)\}"#)
        while let frac, let match = frac.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let a = Range(match.range(at: 1), in: text),
              let b = Range(match.range(at: 2), in: text),
              let whole = Range(match.range, in: text) {
            text.replaceSubrange(whole, with: "(\(text[a]))/(\(text[b]))")
        }
        for (from, to) in [("\\cdot", "*"), ("\\times", "*"), ("\\ln", "ln"), ("\\log", "log"), ("\\sin", "sin"), ("\\cos", "cos"), ("\\exp", "exp"), ("\\sqrt", "sqrt")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        text = text.replacingOccurrences(of: #"\\[A-Za-z]+"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        return FunctionPlot.asciiMath(text)
    }

    /// The value as the solution writes it, in the characters a label draws:
    /// `\frac{5}{2}` is `5/2`, `4-e^{3}` is `4−e³`.
    private static func display(_ text: String) -> String {
        LatexText.unicode(flatten(text)).trimmingCharacters(in: .whitespaces)
    }

    private static func cut(_ raw: String) -> String {
        var raw = raw.trimmingCharacters(in: .whitespaces)
        // "4 - exp(...)" is the formula. "4 - exp(...), para x" is prose after it.
        // A function name is not the prose that ends the formula.
        for name in ["exp", "sin", "cos", "tan", "ln", "log", "sqrt", "abs", "sinh", "cosh", "tanh", "asin", "acos", "atan", "floor", "sign"] {
            raw = raw.replacingOccurrences(of: " \(name)", with: name)
        }
        if let stop = raw.range(of: #"\\(?:quad|iff|text|implies)|\\\\|\s+[A-Za-zÀ-ÿ]{2,}"#, options: .regularExpression) {
            raw = String(raw[..<stop.lowerBound])
        }
        while let last = raw.last, ".,;".contains(last) { raw.removeLast() }
        return raw.trimmingCharacters(in: .whitespaces)
    }

    private static func finite(_ value: Double) -> Double? {
        value.isFinite ? value : nil
    }

    private static func format(_ value: Double) -> String {
        if abs(value) < 1e-9 { return "0" }
        if abs(value - value.rounded()) < 1e-9 { return String(Int(value.rounded())) }
        return String(format: "%g", value)
    }
}
