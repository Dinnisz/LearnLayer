//
//  VisualAid.swift
//  LearnLayer
//

import Foundation

/// Whether a picture would make an explanation clearer. The fast model (Haiku)
/// decides; the app draws. A curve it can't plot is dropped.
struct VisualAid: Codable, Equatable {
    enum Kind: String, Codable {
        case none, graph, diagram
    }

    var kind: Kind
    /// y as ASCII in `variable` ("x^2 - 4*x + 1"), when `kind` is graph.
    var expression: String?
    var variable: String?
    var xMin: Double?
    var xMax: Double?
    var xLabel: String?
    var yLabel: String?

    init(
        kind: Kind, expression: String? = nil, variable: String? = nil, xMin: Double? = nil, xMax: Double? = nil,
        xLabel: String? = nil, yLabel: String? = nil
    ) {
        self.kind = kind
        self.expression = expression
        self.variable = variable
        self.xMin = xMin
        self.xMax = xMax
        self.xLabel = xLabel
        self.yLabel = yLabel
    }

    /// The curve to draw, or nil when it doesn't parse or isn't finite.
    var plot: ExplanationScript.Graph? {
        guard kind == .graph, let expression, !expression.isEmpty else { return nil }
        let variable = (variable?.isEmpty == false ? variable! : "x")
        return FunctionPlot.make(
            expression: expression, variable: variable,
            xMin: xMin ?? -5, xMax: xMax ?? 5,
            xLabel: xLabel, yLabel: yLabel
        )
    }
}

/// What Haiku is asked: a picture or not, never a solution.
enum VisualAidPrompt {
    static let version = "1"

    static func system(language: String) -> String {
        """
        You decide whether a picture would make a worked solution clearer. You do not \
        solve the question and you do not repeat its answer.

        Reply with JSON only. "kind":
        - "graph" when a single curve y = f(x) would help: a function and its \
        variation, a derivative's sign, a trajectory, a rate. "expression" is that \
        curve in ASCII the app can plot (+ - * / ^, sqrt, abs, ln, exp, sin, cos, pi), \
        with every constant already substituted, so the only name is "variable" \
        ("x" or "t"). "xMin" and "xMax" are the interval the question is about. \
        "xLabel" and "yLabel" are short axis names, in \(language).
        - "diagram" when a sketch that is not one curve would help (forces on a body, \
        a geometric figure, a timeline) and the exam does not already print it.
        - "none" when words are enough, the exam already shows the figure, or the \
        subject is a language, literature or philosophy. Never invent a graph for a \
        text answer.
        For "none" and "diagram", the other fields are null.
        """
    }

    static func user(groupText: String, subject: String, part: ProblemSolution.Part) -> String {
        var message = "Subject: \(subject)\n\nQuestion:\n" + String(groupText.prefix(4000))
        message += "\n\nPart \(part.label): \(part.asks)"
        let steps = part.steps.prefix(4).joined(separator: "\n")
        if !steps.isEmpty { message += "\n\nSteps so far:\n" + steps }
        if !part.answer.text.isEmpty { message += "\n\nAnswer: " + part.answer.text }
        return message
    }

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["kind", "expression", "variable", "xMin", "xMax", "xLabel", "yLabel"],
        "properties": [
            "kind": ["type": "string", "enum": ["none", "graph", "diagram"]],
            "expression": ["type": ["string", "null"]],
            "variable": ["type": ["string", "null"]],
            "xMin": ["type": ["number", "null"]],
            "xMax": ["type": ["number", "null"]],
            "xLabel": ["type": ["string", "null"]],
            "yLabel": ["type": ["string", "null"]],
        ],
    ]
}

extension DiskCache where Value == VisualAid {
    static let visualAids = DiskCache(fileName: "visual-aids.json", maxEntries: 100)
}

/// One short Haiku call per question, saved, so opening it again costs nothing.
enum VisualAidProvider {
    static func aid(groupText: String, subject: String, part: ProblemSolution.Part) async throws -> VisualAid {
        let key = DiskCache<VisualAid>.key(
            for: (ExplanationProvider.usesMock ? "mock-" : "") + VisualAidPrompt.version,
            groupText, part.label, part.answer.text
        )
        return try await DiskCache<VisualAid>.visualAids.script(for: key) {
            guard !ExplanationProvider.usesMock else { return VisualAid(kind: .none) }
            guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw ExplanationProvider.Failure.missingKey }
            return try await OpenRouterClient(apiKey: apiKey, model: AISettings.defaultModel)
                .visualAid(groupText: groupText, subject: subject, part: part, language: SolutionProvider.language(of: groupText))
        }
    }
}

/// A function exercise in maths, plotted by the app from the question or the
/// solution, without a model, when the solution itself shows no curve.
enum FunctionPlot {
    static func isMath(_ subject: String) -> Bool {
        let folded = subject.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        return ["matemat", "math", "calculus", "calculo"].contains { folded.contains($0) }
    }

    static func mentionsFunction(_ text: String) -> Bool {
        let lower = text.lowercased()
        if lower.contains("função") || lower.contains("funcao") || lower.contains("function") { return true }
        return lower.range(of: #"\bf\s*'?\s*\(\s*[a-z]\s*\)"#, options: .regularExpression) != nil
    }

    /// The curve for this part, or nil when it isn't a maths function exercise,
    /// the solution already draws the branches, or no expression can be plotted.
    static func graph(question: String, subject: String?, part: ProblemSolution.Part?) -> ExplanationScript.Graph? {
        guard isMath(subject ?? "") else { return nil }
        if part?.continuity != nil { return nil }
        let blob = [question, part?.asks, part?.topic].compactMap { $0 }.joined(separator: "\n")
        guard mentionsFunction(blob) || part?.signTable != nil else { return nil }
        if let found = expression(in: question) ?? expression(in: part?.asks ?? "") {
            let (low, high) = domain(in: question, around: part?.signTable)
            return make(expression: found.expression, variable: found.variable, xMin: low, xMax: high)
        }
        if let table = part?.signTable, let row = tableExpression(table) {
            return make(expression: row.expression, variable: row.variable, xMin: row.xMin, xMax: row.xMax)
        }
        if let expression = part?.answer.expression, let parsed = try? Expression(expression),
           parsed.variables.count == 1, let variable = parsed.variables.first {
            let (low, high) = domain(in: question, around: part?.signTable)
            return make(expression: expression, variable: variable, xMin: low, xMax: high)
        }
        return nil
    }

    static func make(
        expression: String, variable: String, xMin: Double, xMax: Double, xLabel: String? = nil, yLabel: String? = nil
    ) -> ExplanationScript.Graph? {
        guard xMax > xMin, xMin.isFinite, xMax.isFinite else { return nil }
        let graph = ExplanationScript.Graph(
            xLabel: (xLabel?.isEmpty == false ? xLabel! : variable),
            yLabel: (yLabel?.isEmpty == false ? yLabel! : "y"),
            variable: variable, expression: expression, xMin: xMin, xMax: xMax,
            parameters: [], draggable: nil, area: nil, showsCar: false
        )
        return graph.isDrawable ? graph : nil
    }

    /// "f(x) = …" up to the next clause, in ASCII, when it plots.
    static func expression(in text: String) -> (expression: String, variable: String)? {
        guard let regex = try? NSRegularExpression(pattern: #"f\s*\(\s*([A-Za-z])\s*\)\s*=\s*([^;\n]+)"#) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges == 3,
              let variableRange = Range(match.range(at: 1), in: text),
              let expressionRange = Range(match.range(at: 2), in: text) else { return nil }
        let variable = String(text[variableRange]).lowercased()
        var raw = String(text[expressionRange])
        // "1,5x" keeps its comma; ", x ∈ ℝ", " no intervalo" and a final period do not.
        if let cut = raw.range(
            of: #"\s+(para|se|com|onde|where|for|when|no|na|em)\b|\s*,\s*(?![0-9])|\.\s"#,
            options: .regularExpression
        ) {
            raw = String(raw[..<cut.lowerBound])
        }
        raw = raw.trimmingCharacters(in: .whitespaces)
        while let last = raw.last, ".,;".contains(last) { raw.removeLast() }
        let ascii = asciiMath(raw)
        guard let parsed = try? Expression(ascii), parsed.variables.isSubset(of: [variable]) else { return nil }
        return (ascii, variable)
    }

    /// Squares and minus signs as the plotter writes them.
    static func asciiMath(_ text: String) -> String {
        var result = ""
        for character in text {
            switch character {
            case "²": result += "^2"
            case "³": result += "^3"
            case "⁴": result += "^4"
            case "−", "–", "—": result += "-"
            case "×", "·", "⋅": result += "*"
            case " ": continue
            default: result.append(character)
            }
        }
        return result
    }

    /// The function's own row, not its derivative, when the table gives one.
    private static func tableExpression(_ table: SignTable) -> (expression: String, variable: String, xMin: Double, xMax: Double)? {
        let rows = table.rows
        func isDerivative(_ name: String) -> Bool { name.contains("'") || name.contains("′") }
        let chosen = rows.first { row in
            guard let expression = row.expression, !expression.isEmpty, !isDerivative(row.name) else { return false }
            return (try? Expression(expression))?.variables.isSubset(of: [Expression.asciiSubscripts(table.variable)]) == true
        }
        guard let chosen, let expression = chosen.expression else { return nil }
        let (low, high) = domain(in: "", around: table)
        return (expression, Expression.asciiSubscripts(table.variable), low, high)
    }

    private static func domain(in text: String, around table: SignTable?) -> (Double, Double) {
        if let interval = interval(in: text) { return interval }
        let values = (table?.points ?? []).compactMap(\.value).filter(\.isFinite)
        if let low = values.min(), let high = values.max() {
            if high - low < 1e-6 { return (low - 4, high + 4) }
            let pad = max(1, (high - low) * 0.2)
            return (low - pad, high + pad)
        }
        return (-5, 5)
    }

    /// "[0, 4]" or "]-2; 5[" as the question writes the domain.
    private static func interval(in text: String) -> (Double, Double)? {
        guard let regex = try? NSRegularExpression(
            pattern: #"[\[\]]\s*(-?\d+(?:[.,]\d+)?)\s*[,;]\s*(-?\d+(?:[.,]\d+)?)\s*[\[\]]"#
        ), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges == 3,
              let lowRange = Range(match.range(at: 1), in: text),
              let highRange = Range(match.range(at: 2), in: text),
              let low = Double(text[lowRange].replacingOccurrences(of: ",", with: ".")),
              let high = Double(text[highRange].replacingOccurrences(of: ",", with: ".")),
              high > low else { return nil }
        let pad = max(0.5, (high - low) * 0.05)
        return (low - pad, high + pad)
    }
}
