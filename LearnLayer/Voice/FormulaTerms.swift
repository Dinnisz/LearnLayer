//
//  FormulaTerms.swift
//  LearnLayer
//

import Foundation

/// A box in a formula or a graph, origin at the top left, y growing downward.
nonisolated struct MarkRect: Equatable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

/// One symbol in a formula, including its subscript. `v_0` is base `v`, sub `0`.
nonisolated struct FormulaAtom: Equatable, Sendable {
    var base: String
    var sub: String?
    var sup: String?
    var rect: MarkRect
}

/// Where a spoken symbol sits inside LaTeX, so a highlight can land on it.
nonisolated enum FormulaTerms {
    static func atoms(in latex: String, fontSize: Double = 20) -> [FormulaAtom] {
        layout(strip(latex), fontSize: fontSize, x: 0, y: 0).atoms
    }

    static func bounds(in latex: String, fontSize: Double = 20) -> MarkRect {
        let placed = layout(strip(latex), fontSize: fontSize, x: 0, y: 0)
        return MarkRect(x: 0, y: 0, width: max(placed.width, fontSize), height: max(placed.height, fontSize))
    }

    /// The first symbol that is `term`. `v0`, `v_0`, and `v_{0}` are the same symbol.
    /// A bare `a` does not match the `a` inside `\alpha` or `v_0`.
    static func box(for term: String, in latex: String, fontSize: Double = 20) -> MarkRect? {
        let want = key(term)
        guard !want.base.isEmpty else { return nil }
        return atoms(in: latex, fontSize: fontSize).first { atom in
            atom.base.lowercased() == want.base && atom.sub == want.sub
        }?.rect
    }

    static func key(_ term: String) -> (base: String, sub: String?) {
        var text = term.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: "$", with: "")
        text = text.replacingOccurrences(of: "\\", with: "")
        text = text.replacingOccurrences(of: "{", with: "")
        text = text.replacingOccurrences(of: "}", with: "")
        text = text.replacingOccurrences(of: " ", with: "")
        guard !text.isEmpty else { return ("", nil) }
        if let mark = text.firstIndex(of: "_") {
            let base = String(text[..<mark])
            let sub = String(text[text.index(after: mark)...])
            return (base.lowercased(), sub.isEmpty ? nil : sub)
        }
        let scalars = Array(text)
        if let digit = scalars.firstIndex(where: \.isNumber), digit > 0, scalars[digit...].allSatisfy(\.isNumber) {
            return (String(scalars[..<digit]).lowercased(), String(scalars[digit...]))
        }
        return (text.lowercased(), nil)
    }

    private static func strip(_ latex: String) -> String {
        latex.replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "\\(", with: "")
            .replacingOccurrences(of: "\\)", with: "")
    }

    private static func layout(_ source: String, fontSize: Double, x: Double, y: Double) -> (atoms: [FormulaAtom], width: Double, height: Double) {
        var atoms: [FormulaAtom] = []
        var cursor = x
        var height = fontSize
        var index = source.startIndex
        while index < source.endIndex {
            let character = source[index]
            if character.isWhitespace {
                index = source.index(after: index)
                continue
            }
            if character == "\\" {
                let commandStart = source.index(after: index)
                var commandEnd = commandStart
                while commandEnd < source.endIndex, source[commandEnd].isLetter { commandEnd = source.index(after: commandEnd) }
                let command = String(source[commandStart..<commandEnd])
                index = commandEnd
                if command == "frac" {
                    let numerator = readGroup(&index, source)
                    let denominator = readGroup(&index, source)
                    let top = layout(numerator, fontSize: fontSize * 0.72, x: cursor, y: y)
                    let bottom = layout(denominator, fontSize: fontSize * 0.72, x: cursor, y: y + fontSize * 0.85)
                    atoms.append(contentsOf: top.atoms)
                    atoms.append(contentsOf: bottom.atoms)
                    cursor += max(top.width, bottom.width) + fontSize * 0.15
                    height = max(height, fontSize * 1.7)
                    continue
                }
                if command.isEmpty || ["left", "right", "big", "Big"].contains(command) {
                    if index < source.endIndex, "()[]|.".contains(source[index]) { index = source.index(after: index) }
                    continue
                }
                if [",", ";", ":", "!", " ", "quad", "qquad"].contains(command) {
                    cursor += fontSize * (command.hasPrefix("q") ? 0.8 : 0.25)
                    continue
                }
                var atom = atom(command, x: cursor, y: y, fontSize: fontSize)
                attachScripts(to: &atom, index: &index, source: source, fontSize: fontSize)
                atoms.append(atom)
                cursor += atom.rect.width + fontSize * 0.08
                height = max(height, atom.rect.height)
                continue
            }
            if character == "{" {
                let group = readGroup(&index, source)
                let inner = layout(group, fontSize: fontSize, x: cursor, y: y)
                atoms.append(contentsOf: inner.atoms)
                cursor += inner.width
                height = max(height, inner.height)
                continue
            }
            if character == "}" {
                index = source.index(after: index)
                continue
            }
            if "=_+-*/()[]".contains(character) {
                cursor += fontSize * 0.42
                index = source.index(after: index)
                continue
            }
            if character.isNumber {
                var end = index
                while end < source.endIndex, source[end].isNumber { end = source.index(after: end) }
                var atom = atom(String(source[index..<end]), x: cursor, y: y, fontSize: fontSize)
                index = end
                attachScripts(to: &atom, index: &index, source: source, fontSize: fontSize)
                atoms.append(atom)
                cursor += atom.rect.width + fontSize * 0.08
                height = max(height, atom.rect.height)
                continue
            }
            if character.isLetter {
                var atom = atom(String(character), x: cursor, y: y, fontSize: fontSize)
                index = source.index(after: index)
                attachScripts(to: &atom, index: &index, source: source, fontSize: fontSize)
                atoms.append(atom)
                cursor += atom.rect.width + fontSize * 0.08
                height = max(height, atom.rect.height)
                continue
            }
            index = source.index(after: index)
        }
        return (atoms, max(0, cursor - x), height)
    }

    private static func atom(_ base: String, x: Double, y: Double, fontSize: Double) -> FormulaAtom {
        let width = fontSize * 0.62 * Double(max(base.count, 1)) * (base.count > 2 ? 0.5 : 1)
        return FormulaAtom(base: base, sub: nil, sup: nil, rect: MarkRect(x: x, y: y, width: width, height: fontSize))
    }

    private static func attachScripts(to atom: inout FormulaAtom, index: inout String.Index, source: String, fontSize: Double) {
        if index < source.endIndex, source[index] == "_" {
            index = source.index(after: index)
            atom.sub = readScript(&index, source)
            atom.rect.width += fontSize * 0.28 * Double(max(atom.sub?.count ?? 1, 1))
            atom.rect.height += fontSize * 0.32
        }
        if index < source.endIndex, source[index] == "^" {
            index = source.index(after: index)
            atom.sup = readScript(&index, source)
            atom.rect.width += fontSize * 0.22
        }
    }

    private static func readScript(_ index: inout String.Index, _ source: String) -> String {
        guard index < source.endIndex else { return "" }
        if source[index] == "{" { return readGroup(&index, source) }
        if source[index] == "\\" {
            let start = source.index(after: index)
            var end = start
            while end < source.endIndex, source[end].isLetter { end = source.index(after: end) }
            index = end
            return String(source[start..<end])
        }
        let character = source[index]
        index = source.index(after: index)
        return String(character)
    }

    /// Reads `{...}` and returns the inside. The index moves past the closing brace.
    /// A missing brace reads one character.
    private static func readGroup(_ index: inout String.Index, _ source: String) -> String {
        guard index < source.endIndex else { return "" }
        if source[index] != "{" {
            let character = source[index]
            index = source.index(after: index)
            return String(character)
        }
        index = source.index(after: index)
        var depth = 1
        let start = index
        while index < source.endIndex, depth > 0 {
            if source[index] == "{" { depth += 1 }
            else if source[index] == "}" { depth -= 1 }
            if depth > 0 { index = source.index(after: index) }
        }
        let inner = String(source[start..<index])
        if index < source.endIndex, source[index] == "}" { index = source.index(after: index) }
        return inner
    }
}

/// A point on a curve the app can evaluate, in the same box space as the graph view.
enum PlotTerms {
    static func box(
        x value: Double, expression: String, variable: String, xMin: Double, xMax: Double,
        width: Double, height: Double, inset: Double = 28
    ) -> MarkRect? {
        guard value.isFinite, xMax > xMin, width > inset * 2, height > inset * 2 else { return nil }
        guard let parsed = try? Expression(expression) else { return nil }
        let yValue = parsed.evaluate([variable: value])
        guard yValue.isFinite else { return nil }
        var low = yValue
        var high = yValue
        for step in 0...20 {
            let sample = xMin + (xMax - xMin) * Double(step) / 20
            let y = parsed.evaluate([variable: sample])
            guard y.isFinite else { continue }
            low = min(low, y)
            high = max(high, y)
        }
        if high <= low { high = low + 1 }
        let plotW = width - inset * 2
        let plotH = height - inset * 2
        let px = inset + (value - xMin) / (xMax - xMin) * plotW
        let py = inset + (high - yValue) / (high - low) * plotH
        let side = 10.0
        return MarkRect(x: px - side / 2, y: py - side / 2, width: side, height: side)
    }
}

/// A word or a line on the PDF page. The line index is what the highlight aims at.
nonisolated enum PageTerms {
    static func line(of term: String, in page: String) -> Int? {
        let lines = page.components(separatedBy: .newlines)
        for (index, line) in lines.enumerated() {
            if SpeechSync.wordRange(of: term, in: line) != nil { return index }
        }
        return nil
    }
}
