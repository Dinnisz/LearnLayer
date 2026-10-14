//
//  PDFReadingOrder.swift
//  LearnLayer
//

import Foundation

/// Puts a line of PDF glyphs back into left-to-right order. Exam maths is
/// often stored backwards inside one line ("[-1, 0]" comes out "]0 ,1-["),
/// while the rest of the line is already in reading order.
enum PDFReadingOrder {
    nonisolated struct Glyph {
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
    /// middle of the equation, immediately before a variable ("3x 0y").
    /// A 0 that already sits in front of a digit ("03") stays: that is a
    /// number whose glyphs are in order, and moving it invents "330".
    /// It moves to the right, and "=" is written in front of it when the
    /// line already has another sign.
    private static func parkingStrayZero(_ glyphs: [Glyph]) -> [Glyph] {
        let text = glyphs.map(\.character).joined()
        if text.contains(where: { "=\u{2260}".contains($0) }) { return glyphs }
        let order = glyphs.indices.filter { glyphs[$0].character != " " }.sorted { glyphs[$0].x < glyphs[$1].x }
        guard let stray = order.indices.first(where: { listIndex in
            let glyph = glyphs[order[listIndex]]
            guard glyph.character == "0", listIndex + 1 < order.count else { return false }
            if listIndex > 0, glyphs[order[listIndex - 1]].character.allSatisfy(\.isNumber) { return false }
            return glyphs[order[listIndex + 1]].character.contains(where: \.isLetter)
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

    /// One multiple-choice line read from the page's own text, operators included.
    struct OptionEquation: Equatable {
        var letter: Character
        var text: String
    }

    /// Option lines in `glyphs`, in reading order. A line counts when it has a
    /// label `(A)`–`(E)`, a digit and a real operator. The label and the
    /// equation share a baseline, so a sort by x puts `3x − y − 9 = 0` back
    /// together even when the PDF stored the digits and the signs apart.
    static func optionEquations(from glyphs: [Glyph]) -> [OptionEquation] {
        guard let labels = try? NSRegularExpression(pattern: #"\(([A-E])\)"#) else { return [] }
        var found: [OptionEquation] = []
        for line in reorder(glyphs).split(separator: "\n", omittingEmptySubsequences: false) {
            let text = String(line)
            let ns = text as NSString
            guard let match = labels.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
                  match.numberOfRanges > 1 else { continue }
            let letter = Character(ns.substring(with: match.range(at: 1)))
            let body = ns.substring(from: match.range.location + match.range.length).filter { !$0.isWhitespace }
            guard body.contains(where: \.isNumber),
                  body.contains(where: { "+\u{2212}-=".contains($0) }) else { continue }
            found.append(OptionEquation(letter: letter, text: "(\(letter)) " + body))
        }
        return found
    }

    /// Replaces each option in `text` with the equation read from `glyphs`.
    /// PDFKit's own string drops the symbol-font signs and shuffles the
    /// digits ("(B) x 03 y+33"); the glyphs still have the operators and the
    /// positions, so the line is rewritten from those.
    static func restoringOptions(in text: String, glyphs: [Glyph]) -> String {
        let equations = Dictionary(optionEquations(from: glyphs).map { ($0.letter, $0.text) }, uniquingKeysWith: { _, latest in latest })
        guard !equations.isEmpty, let labels = try? NSRegularExpression(pattern: #"\(([A-E])\)"#) else { return text }
        let ns = text as NSString
        let matches = labels.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var result = ""
        var cursor = 0
        for (index, match) in matches.enumerated() {
            let letter = Character(ns.substring(with: match.range(at: 1)))
            guard let replacement = equations[letter] else { continue }
            let start = match.range.location
            let nextLabel = index + 1 < matches.count ? matches[index + 1].range.location : ns.length
            let lineBreak = ns.range(of: "\n", options: [], range: NSRange(location: start, length: ns.length - start))
            let end = min(nextLabel, lineBreak.location == NSNotFound ? ns.length : lineBreak.location)
            guard start >= cursor else { continue }
            result += ns.substring(with: NSRange(location: cursor, length: start - cursor))
            result += replacement
            cursor = end
        }
        result += ns.substring(from: cursor)
        return result
    }

    /// A character from a PDF glyph name. Exam fonts name the operators
    /// `g14`, `g16` and `g32` (plus, minus, equals) and the digits `zero`…
    /// `nine`. The same code point is a different operator in the next font,
    /// so the name is what decides.
    nonisolated static func character(forGlyph name: String) -> String? {
        if name == "g14" || name == "plus" { return "+" }
        if name == "g16" || name == "minus" { return "\u{2212}" }
        if name == "g32" || name == "equal" { return "=" }
        let digits = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
        if let index = digits.firstIndex(of: name) { return String(index) }
        if name.count == 1, name.first?.isLetter == true { return name }
        switch name {
        case "parenleft": return "("
        case "parenright": return ")"
        case "space": return " "
        default: return nil
        }
    }

    /// One subset font: widths in glyph-space thousandths, and the character
    /// each code draws.
    nonisolated struct ExamFont {
        var widths: [Int: Double]
        var characters: [Int: String]

        init(widths: [Int: Double], characters: [Int: String]) {
            self.widths = widths
            self.characters = characters
        }

        /// `differences` is the encoding's run of glyph names from `first`,
        /// and `widths` lines up with those codes.
        init(first: Int, names: [String], widths: [Double]) {
            var characters: [Int: String] = [:]
            var widthByCode: [Int: Double] = [:]
            for (offset, name) in names.enumerated() {
                let code = first + offset
                if let character = PDFReadingOrder.character(forGlyph: name) { characters[code] = character }
                if offset < widths.count { widthByCode[code] = widths[offset] }
            }
            self.init(widths: widthByCode, characters: characters)
        }
    }

    /// The text state of one content stream. `Td` moves from the line origin,
    /// not from the glyph just drawn, which is how an equation's digits end
    /// up to the left of the letters that were shown first.
    nonisolated struct TextMachine {
        private struct Style {
            var font = ExamFont(widths: [:], characters: [:])
            var fontSize = 1.0
            var characterSpacing = 0.0
            var wordSpacing = 0.0
            var horizontalScale = 1.0
        }

        private var style = Style()
        private var stack: [Style] = []
        private var a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = 0.0, f = 0.0
        private var la = 1.0, lb = 0.0, lc = 0.0, ld = 1.0, le = 0.0, lf = 0.0
        private(set) var glyphs: [Glyph] = []

        mutating func save() { stack.append(style) }
        mutating func restore() {
            guard let last = stack.popLast() else { return }
            style = last
        }

        mutating func beginText() {
            a = 1; b = 0; c = 0; d = 1; e = 0; f = 0
            la = 1; lb = 0; lc = 0; ld = 1; le = 0; lf = 0
        }

        mutating func setFont(_ font: ExamFont, size: Double) {
            style.font = font
            style.fontSize = size
        }

        mutating func setCharacterSpacing(_ spacing: Double) { style.characterSpacing = spacing }
        mutating func setWordSpacing(_ spacing: Double) { style.wordSpacing = spacing }

        mutating func setMatrix(_ na: Double, _ nb: Double, _ nc: Double, _ nd: Double, _ ne: Double, _ nf: Double) {
            a = na; b = nb; c = nc; d = nd; e = ne; f = nf
            la = na; lb = nb; lc = nc; ld = nd; le = ne; lf = nf
        }

        /// `tx ty Td`, from the start of the line.
        mutating func moveLine(tx: Double, ty: Double) {
            le = le + tx * la + ty * lc
            lf = lf + tx * lb + ty * ld
            a = la; b = lb; c = lc; d = ld; e = le; f = lf
        }

        mutating func show(_ codes: [Int]) {
            for code in codes {
                let width = (style.font.widths[code] ?? 0) / 1000
                if let character = style.font.characters[code], !character.isEmpty {
                    glyphs.append(Glyph(x: e, y: f, character: character))
                }
                var advance = (width * style.fontSize + style.characterSpacing) * style.horizontalScale
                if code == 32 { advance += style.wordSpacing * style.horizontalScale }
                e += advance * a
                f += advance * b
            }
        }

        /// A `TJ` adjustment, in thousandths of a text unit. It is subtracted
        /// from the cursor and does not move the line origin.
        mutating func adjust(_ thousandths: Double) {
            let tx = -thousandths / 1000 * style.fontSize * style.horizontalScale
            e += tx * a
            f += tx * b
        }
    }
}
