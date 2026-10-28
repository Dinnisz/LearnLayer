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
        var lines: [Int]
        /// The label it starts with.
        let label: String
        /// The start label's top.
        var top: CGFloat
        /// The next question's (or section's) top, when there is one below.
        var end: CGFloat?
        /// The page's footer top (page number, "Página 3/16"), when one is below.
        let footer: CGFloat?
        /// Left and right of the question's column.
        let columnLeft: CGFloat
        let columnRight: CGFloat?
        /// Its text, rows top to bottom.
        var text: String
        /// The lines' union.
        var frame: CGRect
        /// The sub-item tapped ("2.1") when the question has numbered parts;
        /// then `lines`, `top`, `end`, `text` and `frame` are that part's alone.
        var part: String? = nil
        /// What the parts share: the question's lines above its first part
        /// (the statement, a function's definition, a figure).
        var stem: [Int] = []
        var stemText: String = ""
        var stemFrame: CGRect? = nil
    }

    /// "Pergunta 3", "Questão 2", "3.", "(2)", "I.2)", "Exercício 4". A table
    /// row "Questão 1 2 3 4" is not one, and "2.5 m" or "1.1." are not either.
    static let labelPattern = try! NSRegularExpression(
        pattern: #"^\s*(?:[*★✱•▪■]\s*)?((?:Questão|Questao|QUESTÃO|QUESTAO|Pergunta|PERGUNTA|Exercício|Exercicio|Problema|Question|Exercise|Problem)\s+\d{1,2}\b(?![ \t]+\d{1,2}(?:[ \t]|$))(?![.,]\d)|(?:[IVX]+|[Il1]{1,3})\.\s?\d+\)|\(?[1-9]\d?[\.\)](?=\s|$))"#
    )

    /// A numbered part of question N: "2.1.", "★ 2.2)", or one of two alternative
    /// items, "5.(AE2018)". It needs the closing
    /// dot or parenthesis, so a measure ("2.5 m") is not one.
    static let partPattern = try! NSRegularExpression(
        pattern: #"^\s*(?:[*★✱•▪■]\s*)?(\d{1,2})\.(?:(\d{1,2})(?:\.|\))|\((AE\d{4})\))(?=\s|$)"#
    )

    /// "2.1" for a line starting "2.1. Averigue…", when it belongs to question `number`.
    static func partLabel(of text: String, in number: Int) -> String? {
        let ns = text as NSString
        guard let m = partPattern.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              Int(ns.substring(with: m.range(at: 1))) == number else { return nil }
        let tail = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : "(" + ns.substring(with: m.range(at: 3)) + ")"
        return ns.substring(with: m.range(at: 1)) + "." + tail
    }

    /// "8.5" for any line starting "8.5." / "5.(AE2018)": a part whose own
    /// question label sits on another page.
    static func anyPart(of text: String) -> String? {
        let ns = text as NSString
        guard let m = partPattern.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return partLabel(of: text, in: Int(ns.substring(with: m.range(at: 1))) ?? -1)
    }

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
        let whole = NSRange(location: 0, length: ns.length)
        // A part ("2.1.") starts where its digits do, after any mark.
        let start = labelPattern.firstMatch(in: line.text, range: whole)?.range(at: 1) ?? partPattern.firstMatch(in: line.text, range: whole)?.range(at: 1)
        guard let start, ns.length > 0 else { return line.rect.minX }
        let before = start.location
        guard before > 0 else { return line.rect.minX }
        return line.rect.minX + line.rect.width * CGFloat(before) / CGFloat(ns.length)
    }

    /// An answer option ("A. 3 kΩ", "(B) 3e", "c) x = 2").
    static func isOption(_ text: String) -> Bool {
        text.range(of: #"^\s*\(?[A-Ea-e][.)](?:\s*\S|$)"#, options: .regularExpression) != nil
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
        // A page that continues a question (its own label is on the page
        // before) has only numbered parts: those are then the labels. Where a
        // page numbers its parts (1.4.), a "(1)" inside a table or a list is
        // an item of the question, not a question.
        let numbersParts = lines.contains { anyPart(of: $0.text) != nil }
        let plain: (String) -> String? = { text in
            let found = label(of: text)
            return numbersParts && found?.hasPrefix("(") == true ? nil : found
        }
        return select(lines, at: point, labelling: plain) ?? select(lines, at: point, labelling: { plain($0) ?? anyPart(of: $0) })
    }

    private static func select(_ lines: [Line], at point: CGPoint, labelling label: (String) -> String?) -> Band? {
        let h = lineHeight(lines)
        // Labels, and the columns their left edges make (an indented "1."
        // inside a question is a list item: only the leftmost labels of a
        // column count).
        // Two labels on one row are a table's cells ("(2) igual | (2) 1379"),
        // or an answer grid, not questions.
        let candidates = lines.indices.filter { label(lines[$0].text) != nil }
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
            .filter { labelX(lines[$0]) >= columnLeft - h && labelX(lines[$0]) <= columnLeft + (anyPart(of: lines[$0].text) != nil ? 4 : 1.2) * h && inColumn(lines[$0].rect) }
            .sorted { lines[$0].rect.minY < lines[$1].rect.minY }
        guard let start = labels.last(where: { lines[$0].rect.minY <= point.y + h * 0.5 }) else { return nil }
        let startRect = lines[start].rect
        let startLabel = label(lines[start].text) ?? ""

        let after = labels.filter { lines[$0].rect.minY > startRect.minY + h * 0.5 }
        // The next question: the next number when the numbering can be
        // followed; otherwise the next label at the same indent (a list of
        // options "I.", "II." read as "1." sits further in).
        let startX = labelX(lines[start])
        // (A label further left, a question after a part, ends it too.)
        let sameIndent = after.filter { labelX(lines[$0]) <= startX + h }
        var endIndex = sameIndent.first ?? after.first
        if let n = number(in: startLabel), let next = after.first(where: { number(in: label(lines[$0].text)) == n + 1 }) {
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
        let ordered = inside.sorted { lines[$0].rect.minY < lines[$1].rect.minY }
        func union(_ indices: [Int]) -> CGRect { indices.reduce(CGRect.null) { $0.union(lines[$1].rect) } }
        func text(_ indices: [Int]) -> String { readingOrder(indices.map { lines[$0] }, lineHeight: h) }
        var band = Band(
            lines: ordered, label: startLabel, top: startRect.minY, end: end, footer: footer,
            columnLeft: columnLeft, columnRight: columnRight, text: text(ordered), frame: union(ordered)
        )

        // A question with numbered parts (2.1, 2.2): a tap inside a part
        // gives that part alone, with the statement above as its context; a
        // tap on the statement gives the statement alone.
        guard let n = number(in: startLabel), startLabel.range(of: #"^\d+\.\d+$"#, options: .regularExpression) == nil else { return band }
        let parts = ordered.filter { partLabel(of: lines[$0].text, in: n) != nil && labelX(lines[$0]) <= columnLeft + 6 * h }
        guard let firstPart = parts.first else { return band }
        let firstTop = lines[firstPart].rect.minY
        let stem = ordered.filter { lines[$0].rect.midY < firstTop - h * 0.1 }
        if point.y < firstTop - h * 0.5 {
            band.lines = stem
            band.end = firstTop
            band.text = text(stem)
            band.frame = union(stem)
            return band
        }
        let tapped = parts.last(where: { lines[$0].rect.minY <= point.y + h * 0.5 }) ?? firstPart
        let tappedTop = lines[tapped].rect.minY
        let nextTop = parts.first(where: { lines[$0].rect.minY > tappedTop + h * 0.5 }).map { lines[$0].rect.minY }
        let mine = ordered.filter { i in lines[i].rect.midY >= tappedTop - h * 0.3 && (nextTop.map { lines[i].rect.midY < $0 - h * 0.1 } ?? true) }
        band.part = partLabel(of: lines[tapped].text, in: n)
        band.lines = mine
        band.top = tappedTop
        band.end = nextTop ?? end
        band.text = text(mine)
        band.frame = union(mine)
        band.stem = stem
        band.stemText = text(stem)
        if !stem.isEmpty {
            let u = union(stem)
            band.stemFrame = CGRect(x: u.minX, y: u.minY, width: u.width, height: max(u.height, firstTop - u.minY))
        }
        return band
    }

    /// The largest share of the page one question may take before the span
    /// is distrusted (a missed label or an unbroken ink run makes it the page).
    static let maxPageShare: CGFloat = 0.7

    /// Whether a vertical span `top...bottom` looks wrong for one question:
    /// most of the page, or less than a line and a half when text sits there.
    static func isSuspect(top: CGFloat, bottom: CGFloat, pageHeight: CGFloat, lineHeight: CGFloat) -> Bool {
        let height = bottom - top
        return height > pageHeight * maxPageShare || height < lineHeight * 1.6
    }

    /// The vertical span of the block of lines around `point`, from the text
    /// alone: the fallback when the numbering gave no (or a doubtful) span.
    /// It grows up and down through lines that follow each other closely (or
    /// are bridged by a `figure`), stops at another question's label, a new
    /// section, and never takes the footer. If the block is still most of the
    /// page it is retried with tighter spacing.
    static func segment(_ lines: [Line], at point: CGPoint, pageHeight: CGFloat, figures: [CGRect] = []) -> (top: CGFloat, bottom: CGFloat)? {
        let h = lineHeight(lines)
        // The column under the point: lines sharing its horizontal span.
        let under = lines.filter { $0.rect.minX - h <= point.x && $0.rect.maxX + h >= point.x }
        guard let spanLeft = under.map(\.rect.minX).min(), let spanRight = under.map(\.rect.maxX).max() else { return nil }
        let column = lines.filter { line in
            let overlap = min(line.rect.maxX, spanRight) - max(line.rect.minX, spanLeft)
            return overlap >= min(line.rect.width, spanRight - spanLeft) * 0.5 && !isFooter(line.text)
        }.sorted { $0.rect.minY < $1.rect.minY }
        guard !column.isEmpty else { return nil }
        let anchor = column.indices.min { abs(column[$0].rect.midY - point.y) < abs(column[$1].rect.midY - point.y) } ?? 0

        func bridged(_ from: CGFloat, _ to: CGFloat) -> Bool {
            figures.contains { $0.minY <= to && $0.maxY >= from }
        }
        func span(gap: CGFloat) -> (top: CGFloat, bottom: CGFloat) {
            var first = anchor, last = anchor
            // Up, to the question's own label when it is reached.
            if label(of: column[first].text) == nil {
                while first > 0 {
                    let above = column[first - 1].rect, here = column[first].rect
                    if here.minY - above.maxY > gap, !bridged(above.maxY, here.minY) { break }
                    if isSection(column[first - 1].text) { break }
                    first -= 1
                    if label(of: column[first].text) != nil { break }
                }
            }
            // Down, to the next label or section.
            while last < column.count - 1 {
                let here = column[last].rect, below = column[last + 1].rect
                if below.minY - here.maxY > gap, !bridged(here.maxY, below.minY) { break }
                if label(of: column[last + 1].text) != nil || isSection(column[last + 1].text) { break }
                last += 1
            }
            var bottom = column[last].rect.maxY
            // A figure hanging under the last line belongs to it.
            for figure in figures where figure.minY <= bottom + gap && figure.maxY > bottom { bottom = figure.maxY }
            return (column[first].rect.minY, bottom)
        }
        var result = span(gap: 1.8 * h)
        for factor in [1.4, 1.1] as [CGFloat] where result.bottom - result.top > pageHeight * maxPageShare {
            result = span(gap: factor * h)
        }
        return result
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
