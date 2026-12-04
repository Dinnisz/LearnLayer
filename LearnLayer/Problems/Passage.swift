//
//  Passage.swift
//  LearnLayer
//

import PDFKit

/// One printed line of a source text, with the exam's line number when the
/// text is numbered in its margin.
struct PassageLine: Equatable {
    var number: Int?
    var text: String
}

/// A quote the solver gave, found in the source: where it is in the passage shown.
struct LocatedEvidence: Equatable {
    let index: Int
    let evidence: ProblemSolution.Evidence
    /// Which piece of the passage, and the characters in its text.
    let chunk: Int
    let range: Range<Int>
}

/// A piece of the source shown: its lines flowed into one paragraph, with
/// the exam's line numbers where its printed lines start.
struct PassageChunk: Equatable {
    let text: String
    /// Character offsets where a numbered line (every fifth) starts, and its number.
    let markers: [Marker]
    /// Footnote references that were glued to a word, and where they belong.
    let footnotes: [Marker]

    struct Marker: Equatable {
        let offset: Int
        let number: Int
    }

    /// The lines as the exam prints them, one verse or line per line: a word split at a line end joined again.
    init(lines: [PassageLine]) {
        var text = "", markers: [Marker] = [], footnotes: [Marker] = []
        for line in lines {
            let (piece, notes) = Passage.splittingFootnotes(line.text.trimmingCharacters(in: .whitespaces))
            guard !piece.isEmpty else { continue }
            if text.hasSuffix("-"), piece.first?.isLowercase == true {
                text.removeLast()
            } else if !text.isEmpty {
                text += "\n"
            }
            if let number = line.number, number % 5 == 0 { markers.append(Marker(offset: text.count, number: number)) }
            let base = text.count
            text += piece
            footnotes += notes.map { Marker(offset: base + $0.offset, number: $0.number) }
        }
        self.text = text
        self.markers = markers
        self.footnotes = footnotes
    }
}

/// What a text answer shows: the passage around its quotes, the quotes found
/// in it, and the paragraphs of the answer.
struct EvidenceAnswer: Equatable {
    let chunks: [PassageChunk]
    let located: [LocatedEvidence]
    let paragraphs: [ProblemSolution.AnswerParagraph]
}

enum Passage {
    // MARK: Reading a page

    /// The page's lines, numbered where the exam numbers them: margin numbers
    /// ("5", "10") sit level with a line of text; the lines between are
    /// counted from them.
    static func lines(of page: PDFPage) -> [PassageLine] {
        guard let raw = page.string else { return [] }
        let string = raw as NSString
        var lines: [(text: String, midY: CGFloat?, isNumber: Bool)] = []
        var location = 0
        while location < string.length {
            let range = string.lineRange(for: NSRange(location: location, length: 0))
            let text = string.substring(with: range).trimmingCharacters(in: .newlines)
            var trimmed = text.trimmingCharacters(in: .whitespaces)
            // A margin number the PDF glued to its line («5 somewhere back in that…»): the number, then the line.
            if let glued = Self.gluedMarginNumbers(trimmed) {
                let midY = page.selection(for: NSRange(location: range.location, length: max(1, (text as NSString).length)))?.bounds(for: page).midY
                // One number is this line's; several («10 15 20») are other lines' and only come off.
                if glued.numbers.count == 1 { lines.append(("\(glued.numbers[0])", midY, true)) }
                lines.append((glued.text, midY, false))
                location = NSMaxRange(range)
                continue
            }
            trimmed = text.trimmingCharacters(in: .whitespaces)
            let midY = page.selection(for: NSRange(location: range.location, length: max(1, (text as NSString).length)))?.bounds(for: page).midY
            lines.append((text, midY, trimmed.range(of: #"^\d{1,3}$"#, options: .regularExpression) != nil))
            location = NSMaxRange(range)
        }
        let numbers = lines.filter(\.isNumber).compactMap { line -> (Int, CGFloat)? in
            guard let midY = line.midY, let number = Int(line.text.trimmingCharacters(in: .whitespaces)) else { return nil }
            return (number, midY)
        }
        let text = lines.enumerated().filter { !$0.element.isNumber }
        // A text line level with a margin number takes it.
        var numbered: [Int: Int] = [:]
        for (position, line) in text.enumerated() {
            guard let midY = line.element.midY else { continue }
            if let match = numbers.first(where: { abs($0.1 - midY) < 5 }) { numbered[position] = match.0 }
        }
        // The lines around them counted from them, within the numbered block.
        var result = text.map { PassageLine(number: nil, text: $0.element.text) }
        let anchors = numbered.keys.sorted()
        guard let first = anchors.first, let last = anchors.last, numbers.count >= 2 else { return result }
        for position in max(0, first - 4)...min(result.count - 1, last + 4) {
            let anchor = anchors.min { abs($0 - position) < abs($1 - position) } ?? first
            let number = (numbered[anchor] ?? 0) + (position - anchor)
            if number > 0 { result[position].number = number }
        }
        return result
    }

    /// «5 somewhere back in that…» → 5 and the line: a multiple of five, no dot or bracket after it (not «2. Explain»),
    /// and words after it.
    static func gluedMarginNumbers(_ line: String) -> (numbers: [Int], text: String)? {
        guard let match = line.range(of: #"^(\d{1,3} +)+(?=\p{L})"#, options: .regularExpression) else { return nil }
        let numbers = line[match].split(separator: " ").compactMap { Int($0) }
        guard !numbers.isEmpty, numbers.allSatisfy({ $0 > 0 && $0 % 5 == 0 }) else { return nil }
        return (numbers, String(line[match.upperBound...]))
    }

    /// The lines of the pages a question was sent with, in order.
    static func lines(of pages: [PDFPage]) -> [PassageLine] {
        pages.flatMap { lines(of: $0) }
    }

    /// A line without the footnote digits printed against a word ("obreiras5"),
    /// with where each belonged (offsets in the returned text).
    static func splittingFootnotes(_ line: String) -> (text: String, notes: [PassageChunk.Marker]) {
        let characters = Array(line)
        var text = "", notes: [PassageChunk.Marker] = []
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character.isNumber, let previous = text.last, previous.isLetter {
                var end = index
                while end < characters.count, characters[end].isNumber { end += 1 }
                let atEnd = end == characters.count || !characters[end].isLetter && !characters[end].isNumber
                if end - index <= 2, atEnd, let number = Int(String(characters[index..<end])) {
                    notes.append(PassageChunk.Marker(offset: text.count, number: number))
                    index = end
                    continue
                }
            }
            text.append(character)
            index += 1
        }
        return (text, notes)
    }

    // MARK: Finding quotes

    /// Text with its letters' original positions: lowercase, line-end hyphens
    /// joined, quotation marks and brackets gone, dashes and spaces evened out.
    private static func normalized(_ text: String) -> (chars: [Character], positions: [Int]) {
        let characters = Array(text)
        var chars: [Character] = [], positions: [Int] = []
        var index = 0
        while index < characters.count {
            let character = characters[index]
            // "desbo-\ncadamente" → "desbocadamente"
            if character == "-" || character == "‐", index + 1 < characters.count, characters[index + 1].isNewline {
                index += 2
                continue
            }
            if "«»“”„\"'’‘[]…".contains(character) { index += 1; continue }
            var mapped = Character(character.lowercased())
            if character.isWhitespace || character.isNewline { mapped = " " }
            if "—–‐".contains(character) { mapped = "-" }
            if mapped == " ", chars.last == " " || chars.isEmpty { index += 1; continue }
            chars.append(mapped)
            positions.append(index)
            index += 1
        }
        return (chars, positions)
    }

    /// Where `quote` is in `text` (character offsets), tolerant of line
    /// breaks, hyphenation, quotation marks and spacing; nil when it isn't there.
    static func locate(_ quote: String, in text: String) -> Range<Int>? {
        let haystack = normalized(text)
        var needle = normalized(quote).chars
        while needle.last == " " { needle.removeLast() }
        while needle.first == " " { needle.removeFirst() }
        guard needle.count >= 8, haystack.chars.count >= needle.count else { return nil }
        let first = needle[0]
        outer: for start in 0...(haystack.chars.count - needle.count) where haystack.chars[start] == first {
            for offset in 1..<needle.count where haystack.chars[start + offset] != needle[offset] { continue outer }
            return haystack.positions[start]..<(haystack.positions[start + needle.count - 1] + 1)
        }
        return nil
    }

    /// The answer's quotes found in the source and the lines around them (a
    /// line of context either side, never the whole page); nil when no quote
    /// is found, so the plain answer is shown instead.
    static func answer(for part: ProblemSolution.Part, in source: [PassageLine]) -> EvidenceAnswer? {
        guard let evidence = part.evidence, !evidence.isEmpty, !source.isEmpty else { return nil }
        let joined = source.map(\.text).joined(separator: "\n")
        // Each line's first character in the joined text.
        var starts: [Int] = []
        var offset = 0
        for line in source {
            starts.append(offset)
            offset += line.text.count + 1
        }
        func line(at character: Int) -> Int { (starts.lastIndex { $0 <= character }) ?? 0 }
        var found: [(Int, Range<Int>)] = []
        for (index, item) in evidence.enumerated() {
            if let range = locate(item.quote, in: joined) { found.append((index, range)) }
        }
        guard !found.isEmpty else { return nil }
        // Each quote's lines and one either side; nearby pieces merge, and a
        // gap between distant ones (two documents) is marked "…".
        var spans = found.map { (max(0, line(at: $0.1.lowerBound) - 1), min(source.count - 1, line(at: $0.1.upperBound - 1) + 1)) }
            .sorted { $0.0 < $1.0 }
        var merged: [(Int, Int)] = []
        for span in spans {
            if let last = merged.last, span.0 <= last.1 + 3 {
                merged[merged.count - 1].1 = max(last.1, span.1)
            } else {
                merged.append(span)
            }
        }
        spans = merged
        // Lines the exam numbers belong to the text; unnumbered ones next to
        // them (a heading, the context above) don't.
        let chunks = spans.map { span -> PassageChunk in
            var lines = Array(source[span.0...span.1])
            if lines.contains(where: { $0.number != nil }) { lines = lines.filter { $0.number != nil } }
            return PassageChunk(lines: lines)
        }
        let located = found.compactMap { index, _ -> LocatedEvidence? in
            for (number, chunk) in chunks.enumerated() {
                if let range = locate(evidence[index].quote, in: chunk.text) {
                    return LocatedEvidence(index: index, evidence: evidence[index], chunk: number, range: range)
                }
            }
            return nil
        }.sorted { ($0.chunk, $0.range.lowerBound) < ($1.chunk, $1.range.lowerBound) }
        guard !located.isEmpty else { return nil }
        let paragraphs = part.paragraphs?.filter { !$0.text.isEmpty }
            ?? [ProblemSolution.AnswerParagraph(text: part.answer.text, uses: located.map(\.index))]
        return EvidenceAnswer(chunks: chunks, located: located, paragraphs: paragraphs)
    }
}
