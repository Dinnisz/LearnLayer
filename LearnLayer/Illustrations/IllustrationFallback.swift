//
//  IllustrationFallback.swift
//  LearnLayer
//

import Foundation

/// A picture when the model drew free-form twice and the app refused it.
/// A function of x, or a table of measurements, is laid out by the template
/// the stage already knows how to draw.
enum IllustrationFallback {
    static func scene(groupText: String, part: ProblemSolution.Part, language: String) -> Illustration? {
        if let expression = functionOfX(in: part) {
            let template = IllustrationTemplate(kind: .function, f: expression, xMin: -2, xMax: 4)
            return compiled(template, title: part.topic ?? part.asks, language: language)
        }
        if let template = series(in: groupText) {
            return compiled(template, title: part.topic ?? part.asks, language: language)
        }
        return nil
    }

    /// An expression in x alone, from the checked answer or a step formula.
    static func functionOfX(in part: ProblemSolution.Part) -> String? {
        var candidates: [String] = []
        if let expression = part.answer.expression { candidates.append(expression) }
        for card in part.cards ?? [] where !card.latex.isEmpty { candidates.append(card.latex) }
        candidates.append(contentsOf: part.steps)
        for raw in candidates {
            let ascii = asciiExpression(raw)
            guard let parsed = try? Expression(ascii), parsed.variables == Set(["x"]) else { continue }
            return ascii
        }
        return nil
    }

    private static func series(in text: String) -> IllustrationTemplate? {
        guard IllustrationProvider.hasDataTable(text) else { return nil }
        guard let regex = try? NSRegularExpression(pattern: #"-?\d+(?:[.,]\d+)?"#) else { return nil }
        var points: [IllustrationTemplate.Point] = []
        for line in text.components(separatedBy: .newlines) {
            let range = NSRange(line.startIndex..., in: line)
            let numbers = regex.matches(in: line, range: range).compactMap { match -> Double? in
                guard let span = Range(match.range, in: line) else { return nil }
                return Double(line[span].replacingOccurrences(of: ",", with: "."))
            }
            guard numbers.count >= 2 else { continue }
            points.append(.init(x: numbers[0], y: numbers[1], text: nil, answer: false))
        }
        guard points.count >= 2 else { return nil }
        return IllustrationTemplate(kind: .series, points: points, xName: "x", yName: "y", connect: false, fit: "linear")
    }

    private static func compiled(_ template: IllustrationTemplate, title: String, language: String) -> Illustration? {
        let built = template.compile(language: language)
        guard !built.elements.isEmpty else { return nil }
        return Illustration(
            title: title.isEmpty ? "Figure" : title, width: 10, height: 6,
            parameters: built.parameters, elements: built.elements, template: template
        )
    }

    /// A step's LaTeX reduced to the ASCII the expression parser reads.
    private static func asciiExpression(_ text: String) -> String {
        var text = text
        let swaps = [
            ("\\left", ""), ("\\right", ""), ("\\cdot", "*"), ("\\times", "*"),
            ("\\,", ""), ("\\;", ""), ("\\!", ""), ("{", ""), ("}", ""),
            ("\\frac", ""),
        ]
        for (from, to) in swaps { text = text.replacingOccurrences(of: from, with: to) }
        text = text.replacingOccurrences(of: "\\", with: "")
        if let range = text.range(of: #"=\s*([^=]+)$"#, options: .regularExpression) {
            let tail = text[range].dropFirst()
            let trimmed = tail.trimmingCharacters(in: .whitespaces)
            if trimmed.contains("x") { text = trimmed }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
