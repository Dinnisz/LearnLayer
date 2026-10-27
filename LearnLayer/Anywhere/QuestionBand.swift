//
//  QuestionBand.swift
//  LearnLayer
//

import CoreGraphics
import Foundation

/// Which lines of a page are the question at a point, from the lines' text
/// and position alone (read through Accessibility or from a picture). The
/// question runs from its label ("Questão 2", "3.") to the next question's
/// label or a new section; the exam's header above the first question, an
/// answer table ("Questão 1 2 3 4"), and the page's footer are never in it.
nonisolated enum QuestionBand {
    struct Line: Sendable, Codable, Equatable {
        var text: String
        var rect: CGRect
    }

    struct Band: Sendable {
        /// Indices into the lines given, top to bottom.
        let lines: [Int]
        /// The label it starts with.
        let label: String
        /// The start label's top.
        let top: CGFloat
        /// The next question's (or section's) top, when there is one below.
        let end: CGFloat?
        /// The page's footer top (page number, "Página 3/16"), when one is below.
        let footer: CGFloat?
        /// Left and right of the question's column.
        let columnLeft: CGFloat
        let columnRight: CGFloat?
        /// Its text, rows top to bottom.
        let text: String
        /// The lines' union.
        let frame: CGRect
    }

    /// "Pergunta 3", "Questão 2", "3.", "(2)", "I.2)", "Exercício 4". A table
    /// row "Questão 1 2 3 4" is not one, and "2.5 m" or "1.1." are not either.
    static let labelPattern = try! NSRegularExpression(
        pattern: #"^\s*(?:[*★✱•▪■]\s*)?((?:Questão|Questao|QUESTÃO|QUESTAO|Pergunta|PERGUNTA|Exercício|Exercicio|Problema|Question|Exercise|Problem)\s+\d{1,2}\b(?![ \t]+\d{1,2}(?:[ \t]|$))(?![.,]\d)|(?:[IVX]+|[Il1]{1,3})\.\s?\d+\)|\(?\d{1,2}[\.\)](?=\s|$))"#
    )

    static let sectionPattern = try! NSRegularExpression(
        pattern: #"^\s*(?:GRUPO|Grupo|Group|GROUP|PARTE|Parte|Part|PART|Section|SECTION|Secção|Seccao|SECÇÃO|SECCAO)\s+(?:[IVX]+|[A-D]|\d{1,2})\b"#
    )

    /// A page's running footer: its number, "Página 3/16", "3 / 16", "– FIM –".
    static let footerPattern = try! NSRegularExpression(
        pattern: #"(?i)^\s*(?:[-–—]?\s*\d{1,3}\s*[-–—]?|\d{1,3}\s*/\s*\d{1,3}|p[áa]g(?:ina)?\.?\s*\d+.*|.*\bp[áa]gina\s+\d+\s*(?:/|de|of)\s*\d+.*|page\s+\d+.*|[-–—]?\s*fim\s*[-–—]?)\s*$"#
    )

    static func label(of text: String) -> String? {
        let ns = text as NSString
        guard let match = labelPattern.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
    }

    /// Where the label itself starts on its line: past a mark drawn before
    /// it ("★ 3.", the national exams' starred items), estimated from the
    /// characters' share of the line's width.
    static func labelX(_ line: Line) -> CGFloat {
        let ns = line.text as NSString
        guard let match = labelPattern.firstMatch(in: line.text, range: NSRange(location: 0, length: ns.length)), ns.length > 0 else { return line.rect.minX }
        let before = match.range(at: 1).location
        guard before > 0 else { return line.rect.minX }
        return line.rect.minX + line.rect.width * CGFloat(before) / CGFloat(ns.length)
    }

    static func isSection(_ text: String) -> Bool {
        sectionPattern.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    static func isFooter(_ text: String) -> Bool {
        footerPattern.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    /// The question's number in its label ("Questão 4" → 4, "I.2)" → 2).
    static func number(in label: String?) -> Int? {
        guard let label else { return nil }
        return label.split(whereSeparator: { !$0.isNumber }).last.flatMap { Int($0) }
    }

    /// The typical height of one line of text.
    static func lineHeight(_ lines: [Line]) -> CGFloat {
        let heights = lines.map(\.rect.height).filter { $0 > 2 }.sorted()
        return heights.isEmpty ? 16 : max(8, min(40, heights[heights.count / 2]))
    }

    /// The question at `point`, or nil when no question label is above it in
    /// its column (the header, or a page with no numbered questions).
    static func select(_ lines: [Line], at point: CGPoint) -> Band? {
        let h = lineHeight(lines)
        // Labels, and the columns their left edges make (an indented "1."
        // inside a question is a list item: only the leftmost labels of a
        // column count).
        // Two labels on one row are a table's cells ("(2) igual | (2) 1379"),
        // or an answer grid, not questions.
        let candidates = lines.indices.filter { label(of: lines[$0].text) != nil }
        let labelled = candidates.filter { i in
            !candidates.contains { j in j != i && abs(lines[j].rect.midY - lines[i].rect.midY) < h * 0.5 }
        }
        guard !labelled.isEmpty else { return nil }
        var columns: [CGFloat] = []
        for x in labelled.map({ labelX(lines[$0]) }).sorted() {
            if let last = columns.last, x - last < 6 * h { continue }
            columns.append(x)
        }
        // Columns side by side, not a list item's indent or a table's cells:
        // a third of the page apart, with a gutter no line of text crosses.
        let pageWidth = (lines.map(\.rect.maxX).max() ?? 0) - (lines.map(\.rect.minX).min() ?? 0)
        columns = columns.reduce(into: [CGFloat]()) { kept, x in
            guard let last = kept.last else { kept.append(x); return }
            let crossing = lines.filter { $0.rect.minX < x - h && $0.rect.maxX > x + h }.count
            if x - last >= max(6 * h, pageWidth * 0.33), crossing <= 1 { kept.append(x) }
        }
        guard let columnLeft = columns.last(where: { $0 <= point.x + h }) ?? columns.first else { return nil }
        let columnRight = columns.first(where: { $0 > columnLeft + h }).map { $0 - h }
        func inColumn(_ rect: CGRect) -> Bool {
            rect.maxX > columnLeft - 2 * h && (columnRight.map { rect.minX < $0 } ?? true)
        }
        let labels = labelled
            .filter { labelX(lines[$0]) >= columnLeft - h && labelX(lines[$0]) <= columnLeft + 1.2 * h && inColumn(lines[$0].rect) }
            .sorted { lines[$0].rect.minY < lines[$1].rect.minY }
        guard let start = labels.last(where: { lines[$0].rect.minY <= point.y + h * 0.5 }) else { return nil }
        let startRect = lines[start].rect
        let startLabel = label(of: lines[start].text) ?? ""

        let after = labels.filter { lines[$0].rect.minY > startRect.minY + h * 0.5 }
        // The next question: the next number when the numbering can be
        // followed; otherwise the next label at the same indent (a list of
        // options "I.", "II." read as "1." sits further in).
        let startX = labelX(lines[start])
        let sameIndent = after.filter { abs(labelX(lines[$0]) - startX) <= h }
        var endIndex = sameIndent.first ?? after.first
        if let n = number(in: startLabel), let next = after.first(where: { number(in: label(of: lines[$0].text)) == n + 1 }) {
            endIndex = [next, endIndex].compactMap { $0 }.min { lines[$0].rect.minY < lines[$1].rect.minY }
        }
        let section = lines.indices
            .filter { isSection(lines[$0].text) && inColumn(lines[$0].rect) && lines[$0].rect.minY > startRect.maxY - 1 }
            .min { lines[$0].rect.minY < lines[$1].rect.minY }
        let end = [endIndex.map { lines[$0].rect.minY }, section.map { lines[$0].rect.minY }].compactMap { $0 }.min()

        // The footer: a footer-like line below everything else in the band.
        let below = lines.indices.filter {
            let r = lines[$0].rect
            return r.midY > startRect.maxY && (end.map { r.midY < $0 } ?? true)
        }
        let contentBottom = below.filter { !isFooter(lines[$0].text) }.map { lines[$0].rect.maxY }.max() ?? startRect.maxY
        let footers = below.filter { isFooter(lines[$0].text) && lines[$0].rect.minY >= contentBottom - h * 0.2 }
        let footer = footers.map { lines[$0].rect.minY }.min()

        let inside = lines.indices.filter {
            let r = lines[$0].rect
            guard r.midY >= startRect.minY - h * 0.3 else { return false }
            if let end, r.midY >= end - h * 0.1 { return false }
            if let footer, r.minY >= footer - 1 { return false }
            return inColumn(r)
        }
        let frame = inside.reduce(CGRect.null) { $0.union(lines[$1].rect) }
        return Band(
            lines: inside.sorted { lines[$0].rect.minY < lines[$1].rect.minY },
            label: startLabel, top: startRect.minY, end: end, footer: footer,
            columnLeft: columnLeft, columnRight: columnRight,
            text: readingOrder(inside.map { lines[$0] }, lineHeight: h), frame: frame
        )
    }

    /// Lines on the same row joined, rows top to bottom.
    static func readingOrder(_ lines: [Line], lineHeight: CGFloat) -> String {
        var rows: [[Line]] = []
        for line in lines.sorted(by: { $0.rect.midY < $1.rect.midY }) {
            if let last = rows.last?.first, abs(last.rect.midY - line.rect.midY) < lineHeight * 0.5 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { $0.sorted { $0.rect.minX < $1.rect.minX }.map(\.text).joined(separator: " ") }.joined(separator: "\n")
    }
}
