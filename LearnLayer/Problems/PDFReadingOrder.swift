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

    /// The line as stored. Two baselines in one stored line are kept apart:
    /// sorting them together zips the question into the options
    /// ("(QAu) al3 dxa"). A maths line is sorted only when it is actually
    /// jumbled, so one bad bound does not permute "(B) x + 3y = 33".
    /// Readable prose keeps its order. A backwards interval inside a sentence
    /// is still turned around.
    static func reorder(_ glyphs: [Glyph]) -> String {
        let bands = baselines(of: glyphs.filter { $0.character != "\n" && $0.character != "\r" })
        guard !bands.isEmpty else { return glyphs.map(\.character).joined() }
        return bands.map(reorderBand).joined(separator: bands.count > 1 ? "\n" : "")
    }

    private static func reorderBand(_ glyphs: [Glyph]) -> String {
        guard isMathLine(glyphs) else {
            guard isOutOfOrder(glyphs) else { return glyphs.map(\.character).joined() }
            return restoringBrackets(glyphs)
        }
        // A short equation is sorted whenever a glyph is out of place, so a
        // coefficient stored after its variable ("x y 3" with 3 to the left of
        // y) is put back. A long line still needs a real jumble: one bad bound
        // must not permute it. A trailing 0 whose bound landed in the middle
        // ("3x 0y") is parked at the end, with "=" in front of it.
        let prepared = parkingStrayZero(glyphs)
        let ordered = isOutOfOrder(prepared) && shouldSort(prepared) ? prepared.sorted { $0.x < $1.x } : prepared
        return fillingOperators(ordered).map(\.character).joined()
    }

    /// The constant 0 of "= 0" when its glyph was given a position in the
    /// middle of the equation (before a variable, or as the leading 0 of
    /// "03"). It moves to the right, and "=" is written in front of it when
    /// the line has none.
    private static func parkingStrayZero(_ glyphs: [Glyph]) -> [Glyph] {
        let text = glyphs.map(\.character).joined()
        if text.contains(where: { "=\u{2260}".contains($0) }) { return glyphs }
        let order = glyphs.indices.filter { glyphs[$0].character != " " }.sorted { glyphs[$0].x < glyphs[$1].x }
        guard let stray = order.indices.first(where: { listIndex in
            let glyph = glyphs[order[listIndex]]
            guard glyph.character == "0", listIndex + 1 < order.count else { return false }
            if listIndex > 0, glyphs[order[listIndex - 1]].character.allSatisfy(\.isNumber) { return false }
            let next = glyphs[order[listIndex + 1]].character
            if next.contains(where: \.isLetter) { return true }
            guard next.allSatisfy(\.isNumber) else { return false }
            return order[(listIndex + 1)...].contains { glyphs[$0].character.contains(where: \.isLetter) }
        }) else { return glyphs }
        var copy = glyphs
        let index = order[stray]
        let maxX = copy.map(\.x).max() ?? 0
        copy[index].x = maxX + 8
        // "=" only when another sign is already there. A line with no signs
        // still gets "+" and "=" from the gap pass.
        if text.contains(where: { "+\u{2212}\u{2013}<>".contains($0) }) {
            copy.append(Glyph(x: maxX + 4, y: copy[index].y, character: "="))
        }
        return copy
    }

    /// A maths line with no + or =, and a gap wide enough to have held one.
    /// The gap before a final 0 is "=", and the other gaps are "+".
    private static func fillingOperators(_ glyphs: [Glyph]) -> [Glyph] {
        let text = glyphs.map(\.character).joined()
        if text.contains(where: { "+\u{2212}\u{2013}-=<>".contains($0) }) { return glyphs }
        guard text.contains(where: { "xyz".contains($0) }), text.contains(where: \.isNumber) else { return glyphs }
        let sorted = glyphs.sorted { $0.x < $1.x }
        let items = sorted.enumerated().filter { $0.element.character != " " }
        guard items.count >= 3 else { return glyphs }
        var gaps: [Double] = []
        for pair in zip(items, items.dropFirst()) {
            gaps.append(pair.1.element.x - pair.0.element.x)
        }
        let typical = gaps.sorted()[gaps.count / 3]
        let threshold = max(typical * 2.8, 16)
        var inserted = sorted
        for pair in zip(items, items.dropFirst()).reversed() {
            let gap = pair.1.element.x - pair.0.element.x
            guard gap > threshold else { continue }
            let last = pair.1.offset == items.last?.offset
            let sign = last && pair.1.element.character == "0" ? "=" : "+"
            let glyph = Glyph(
                x: (pair.0.element.x + pair.1.element.x) / 2,
                y: pair.0.element.y,
                character: sign
            )
            inserted.insert(glyph, at: pair.1.offset)
        }
        return inserted
    }

    private static func shouldSort(_ glyphs: [Glyph]) -> Bool {
        let count = glyphs.filter { $0.character != " " }.count
        if count <= 16 { return true }
        return inversionShare(glyphs) >= 0.2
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
            let glyph = Glyph(x: item.x, y: item.y, character: text)
            // Into the gap, by x, without moving the glyphs already there.
            // Never between two letters: a bad bound must not split a word.
            if let index = result.firstIndex(where: { abs($0.y - item.y) < 4 && $0.x > item.x && $0.character != "\n" && $0.character != "\r" }) {
                let previous = index > 0 ? result[index - 1].character : ""
                if !splitsAWord(previous, result[index].character) {
                    result.insert(glyph, at: index)
                }
            } else if let index = result.lastIndex(where: { abs($0.y - item.y) < 4 && $0.character != "\n" && $0.character != "\r" }) {
                result.insert(glyph, at: index + 1)
            } else {
                result.append(glyph)
            }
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
        guard let regex = try? NSRegularExpression(pattern: #"\s+(\p{L}{1,}(?:\s+\p{L}+)+\s*[?.!]?)\s*$"#),
              let match = regex.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
              match.numberOfRanges == 2, let clauseRange = Range(match.range(at: 1), in: rest) else { return text }
        let clause = String(rest[clauseRange])
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+([?.!])$"#, with: "$1", options: .regularExpression)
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

    /// Glyphs that share a baseline. A sign that sits a little off the line
    /// (`+` drawn on its own baseline) joins the nearest line.
    private static func baselines(of glyphs: [Glyph]) -> [[Glyph]] {
        struct Item { var glyph: Glyph; var index: Int }
        let signs = "+\u{2212}\u{2013}-=\u{2260}\u{2248}<>\u{2264}\u{2265}\u{00D7}\u{00B7}"
        func isSign(_ glyph: Glyph) -> Bool {
            glyph.character.count == 1 && glyph.character.first.map { signs.contains($0) } == true
        }
        var bands: [[Item]] = []
        var bandY: [Double] = []
        var loose: [Item] = []
        for (index, glyph) in glyphs.enumerated() {
            if isSign(glyph) {
                loose.append(Item(glyph: glyph, index: index))
                continue
            }
            if let found = bandY.firstIndex(where: { abs($0 - glyph.y) < 4 }) {
                bands[found].append(Item(glyph: glyph, index: index))
            } else {
                bands.append([Item(glyph: glyph, index: index)])
                bandY.append(glyph.y)
            }
        }
        if bands.isEmpty { return glyphs.isEmpty ? [] : [glyphs] }
        for item in loose {
            guard let nearest = bandY.enumerated().min(by: { abs($0.element - item.glyph.y) < abs($1.element - item.glyph.y) }) else { continue }
            if abs(bandY[nearest.offset] - item.glyph.y) < 14 {
                let place = bands[nearest.offset].firstIndex { $0.index > item.index } ?? bands[nearest.offset].endIndex
                bands[nearest.offset].insert(item, at: place)
            } else {
                bands.append([item])
                bandY.append(item.glyph.y)
            }
        }
        return bands.map { $0.map(\.glyph) }
    }

    /// Share of pairs whose x goes backwards. A reversed equation is near 1.
    /// One glyph with a bad bound is near 0 and must not reorder the line.
    private static func inversionShare(_ glyphs: [Glyph]) -> Double {
        let items = glyphs.filter { $0.character != " " }
        guard items.count >= 2 else { return 0 }
        var inversions = 0
        var pairs = 0
        for index in items.indices {
            for later in items.indices where later > index {
                pairs += 1
                if items[later].x + 0.4 < items[index].x { inversions += 1 }
            }
        }
        return Double(inversions) / Double(max(pairs, 1))
    }

    private static func splitsAWord(_ previous: String, _ next: String) -> Bool {
        guard let left = previous.first, let right = next.first else { return false }
        return left.isLetter && right.isLetter
    }

    /// An equation or a bracket run: no word of three letters, and a digit or a sign.
    /// "Qual das equações" is prose and is not sorted. "x+3y=0" is.
    private static func isMathLine(_ glyphs: [Glyph]) -> Bool {
        let text = glyphs.map(\.character).joined()
        if text.range(of: #"\p{L}{3,}"#, options: .regularExpression) != nil { return false }
        return text.contains { character in
            character.isNumber || "+\u{2212}\u{2013}-=<>[]()".contains(character)
        }
    }

    /// A backwards interval inside a sentence (" ]0 ,1-[ ") is sorted on its own.
    /// The words around it stay in the order the string stored them.
    private static func restoringBrackets(_ glyphs: [Glyph]) -> String {
        var glyphs = glyphs
        var index = 0
        while index < glyphs.count {
            guard isBracketCharacter(glyphs[index].character) else { index += 1; continue }
            var end = index
            while end < glyphs.count, isBracketCharacter(glyphs[end].character) { end += 1 }
            let span = Array(glyphs[index..<end])
            if span.contains(where: { $0.character == "[" || $0.character == "]" }), isOutOfOrder(span) {
                let sorted = span.sorted { $0.x < $1.x }
                for (offset, glyph) in sorted.enumerated() { glyphs[index + offset] = glyph }
            }
            index = end
        }
        return glyphs.map(\.character).joined()
    }

    private static func isBracketCharacter(_ character: String) -> Bool {
        guard let scalar = character.first, character.count == 1 else { return false }
        return "[]()0123456789,.; \u{2212}-+∞".contains(scalar)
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
