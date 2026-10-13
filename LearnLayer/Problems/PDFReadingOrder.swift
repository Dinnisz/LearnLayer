//
//  PDFReadingOrder.swift
//  LearnLayer
//

import Foundation

/// Puts a line of PDF glyphs back into left-to-right order. Exam maths is
/// often stored backwards inside one line ("[-1, 0]" comes out "]0 ,1-["),
/// while the rest of the line is already in reading order.
enum PDFReadingOrder {
    struct Glyph {
        var x: Double
        var y: Double
        var character: String
    }

    /// The line as stored, unless glyphs sit to the left of earlier ones, in
    /// which case the whole line is sorted left to right. A bracket run and an
    /// equation whose operators were stored out of order are the same case.
    static func reorder(_ glyphs: [Glyph]) -> String {
        guard isOutOfOrder(glyphs) else { return glyphs.map(\.character).joined() }
        return glyphs.sorted { $0.x < $1.x }.map(\.character).joined()
    }

    /// Lines from the glyphs. A line that is only operators (`+`, `=`) joins
    /// the line above it and is then ordered by x, so a sign drawn on its own
    /// baseline lands in the equation instead of being dropped.
    static func assemble(_ glyphs: [Glyph]) -> String {
        var lines: [[Glyph]] = [[]]
        for glyph in glyphs {
            if glyph.character == "\n" || glyph.character == "\r" {
                lines.append([])
                continue
            }
            lines[lines.count - 1].append(glyph)
        }
        var merged: [[Glyph]] = []
        for line in lines where !line.isEmpty || merged.isEmpty {
            if isOperatorLine(line), let index = merged.indices.last, !merged[index].isEmpty {
                merged[index].append(contentsOf: line)
            } else if !line.isEmpty {
                merged.append(line)
            }
        }
        return merged.map(reorder).joined(separator: "\n")
    }

    /// Inserts operator glyphs a gap search found, between the tokens they sit in.
    static func inserting(_ operators: [(x: Double, y: Double, text: String)], into glyphs: [Glyph]) -> [Glyph] {
        var result = glyphs
        for item in operators {
            let text = operatorText(item.text)
            guard let text, !text.isEmpty else { continue }
            let occupied = result.contains { abs($0.x - item.x) < 1.2 && abs($0.y - item.y) < 3 && $0.character == text }
            if occupied { continue }
            result.append(Glyph(x: item.x, y: item.y, character: text))
        }
        return result
    }

    /// "+" or "=" (and the other relation signs) when that is all the gap holds.
    static func operatorText(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 3 else { return nil }
        let signs = trimmed.filter { "+\u{2212}\u{2013}-=\u{2260}\u{2248}<>\u{2264}\u{2265}\u{00D7}\u{00B7}".contains($0) }
        return signs.isEmpty ? nil : String(signs)
    }

    /// A multiple-choice stem whose last clause was stored after the options
    /// ("… à reta (A) … (D) … DH e que passa no ponto G?") reads stem, then options.
    static func stemBeforeOptions(_ text: String) -> String {
        guard let options = try? NSRegularExpression(pattern: #"\([A-Ea-e]\)"#) else { return text }
        let ns = text as NSString
        let found = options.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard found.count >= 2, let last = found.last else { return text }
        let first = found[0].range.location
        let stem = ns.substring(to: first).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stem.isEmpty, let end = stem.last, end != "?", end != ".", end != "!" else { return text }
        let after = last.range.location + last.range.length
        let rest = ns.substring(from: after)
        guard let regex = try? NSRegularExpression(pattern: #"\s+(\p{L}{2,}(?:\s+\p{L}+)+[?.!]?)\s*$"#),
              let match = regex.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
              match.numberOfRanges == 2, let clauseRange = Range(match.range(at: 1), in: rest) else { return text }
        let clause = String(rest[clauseRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clause.hasPrefix("(") else { return text }
        let bodyEnd = rest.distance(from: rest.startIndex, to: clauseRange.lowerBound)
        let optionBody = (ns.substring(with: NSRange(location: first, length: after - first)) + String(rest.prefix(bodyEnd)))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stem + " " + clause + "\n" + optionBody
    }

    private static func isOperatorLine(_ glyphs: [Glyph]) -> Bool {
        let chars = glyphs.map(\.character).joined().filter { !$0.isWhitespace }
        guard !chars.isEmpty else { return false }
        return chars.allSatisfy { "+\u{2212}\u{2013}-=\u{2260}\u{2248}<>\u{2264}\u{2265}\u{00D7}\u{00B7}".contains($0) }
    }

    /// A glyph sits to the left of one that was stored before it.
    private static func isOutOfOrder(_ glyphs: [Glyph]) -> Bool {
        var last = -Double.greatestFiniteMagnitude
        for glyph in glyphs where glyph.character != " " {
            if glyph.x + 0.4 < last { return true }
            last = max(last, glyph.x)
        }
        return false
    }
}
