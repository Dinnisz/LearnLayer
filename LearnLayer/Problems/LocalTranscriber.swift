//
//  LocalTranscriber.swift
//  LearnLayer
//

import Foundation
import CoreGraphics
import Vision

/// A question crop read on the Mac alone: no network, no model call. Vision reads the words;
/// the layout is rebuilt from where they are (rows, a multiple choice's grid, figures cut
/// from the ink that is not text); the units and subscripts Vision garbles are repaired by
/// rule; and the formulas Vision cannot read are taken from a formula recogniser when one is
/// given their regions. The result is the same `question` blocks the solving model writes.
nonisolated enum LocalTranscriber {
    /// A word and where it is, as shares of the picture (top-left origin).
    struct Word: Equatable, Sendable {
        var text: String
        var rect: CGRect
        var confidence: Float
    }

    struct Line: Equatable, Sendable {
        var text: String
        var rect: CGRect
        var words: [Word]
    }

    /// A formula found in the picture, with the LaTeX read from it.
    struct Formula: Equatable, Sendable {
        var rect: CGRect
        var latex: String
        /// On a line of its own (a display formula) rather than inside a sentence.
        var isDisplay: Bool
        /// The punctuation Vision read at the end of the region, which it reads better than the recogniser.
        var printedMark: Character? = nil
    }

    // MARK: Reading

    /// What Vision reads. The language correction is off: it "fixes" formulas into words.
    static func read(_ image: CGImage) -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["pt-PT", "en-US"]
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            var words: [Word] = []
            let string = candidate.string
            var index = string.startIndex
            while index < string.endIndex {
                while index < string.endIndex, string[index].isWhitespace { index = string.index(after: index) }
                guard index < string.endIndex else { break }
                var end = index
                while end < string.endIndex, !string[end].isWhitespace { end = string.index(after: end) }
                if let box = try? candidate.boundingBox(for: index..<end) {
                    words.append(Word(text: String(string[index..<end]), rect: topLeft(box.boundingBox), confidence: candidate.confidence))
                }
                index = end
            }
            let line = topLeft(observation.boundingBox)
            if words.isEmpty { words = [Word(text: string, rect: line, confidence: candidate.confidence)] }
            return Line(text: string, rect: line, words: words)
        }
    }

    private static func topLeft(_ box: CGRect) -> CGRect {
        CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
    }

    // MARK: Transcribing

    /// - formulas: regions already read by a formula recogniser; their words are replaced by them.
    /// - rules: repair Vision's reading of units and subscripts, and set equations as maths.
    static func transcribe(_ image: CGImage, lines given: [Line]? = nil, formulas: [Formula] = [], rules: Bool = true) -> QuestionTranscription {
        let lines = given ?? read(image)
        let size = CGSize(width: image.width, height: image.height)
        func pixels(_ r: CGRect) -> CGRect { CGRect(x: r.minX * size.width, y: r.minY * size.height, width: r.width * size.width, height: r.height * size.height) }
        func shares(_ r: CGRect) -> CGRect { CGRect(x: r.minX / size.width, y: r.minY / size.height, width: r.width / size.width, height: r.height / size.height) }

        // Figures: ink that is not text and not a formula; the words around it that label it are its own.
        var figures = Self.figures(in: image, lines: lines, formulas: formulas)
        // A formula recogniser also boxes the labels of a circuit and a drawing as a whole: those are
        // the figure's, as are the ones beside it, level with it (a table of values).
        var formulas = formulas
        formulas.removeAll { formula in
            let center = CGPoint(x: formula.rect.midX, y: formula.rect.midY)
            for (index, figure) in figures.enumerated() {
                let inside = figure.contains(center)
                let beside = formula.rect.minX >= figure.minX - 0.01 && center.y >= figure.minY - 0.06 && center.y <= figure.maxY + 0.06 && formula.rect.width < 0.4
                // A label just outside the ink (the figure's own text boxes are cut from it) is its too.
                let label = formula.rect.width < 0.06 && figure.insetBy(dx: -0.04, dy: -0.03).contains(center)
                if inside || beside || label { figures[index] = figure.union(formula.rect); return true }
            }
            return Self.isPlainWord(formula, in: lines)
        }
        figures.sort { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
        var captions: [Int: String] = [:]
        var labelRects: [Int: CGRect] = [:]
        var letters: [Int: (text: String, rect: CGRect)] = [:]
        // Per line, the words that stay: a figure's name and an option letter at its corner are
        // taken out, as are the words inside a figure or beside it, level with it, that its ink
        // does not touch (a table of values, the marks of a circuit). A line that starts left of
        // the figure is text, even when Vision joined it to words that are not.
        var kept: [[Word]] = []
        var grown = figures
        for line in lines {
            let text = Repair.lookalikes(line.text).trimmingCharacters(in: .whitespaces)
            var taken = false
            for (index, figure) in figures.enumerated() {
                let below = line.rect.minY >= figure.maxY - 0.02 && line.rect.minY <= figure.maxY + 0.12
                if captions[index] == nil, below, abs(line.rect.midX - figure.midX) <= figure.width * 0.6,
                   text.range(of: #"^(Figura|Fig\.|Figure)\s*\d+"#, options: .regularExpression) != nil {
                    captions[index] = text; taken = true; break
                }
                let corner = figure.insetBy(dx: -figure.width * 0.2, dy: -figure.height * 0.2)
                if letters[index] == nil, corner.contains(CGPoint(x: line.rect.midX, y: line.rect.midY)), Cell.label(of: text) != nil, text.count <= 4 {
                    letters[index] = (text, line.rect); labelRects[index] = line.rect; taken = true; break
                }
            }
            if taken { kept.append([]); continue }
            // Vision joins words across wide gaps; the pieces are judged one by one.
            let gap = 3 * line.rect.height * size.height
            var segments: [[Word]] = []
            for (position, var word) in line.words.enumerated() {
                word.text = Repair.lookalikes(word.text)
                // A full stop Vision read as a bullet, at the end of a line.
                if position == line.words.count - 1, position > 0, word.text == "•" || word.text == "·" { word.text = "." }
                if let last = segments.last?.last, (word.rect.minX - last.rect.maxX) * size.width <= gap { segments[segments.count - 1].append(word) } else { segments.append([word]) }
            }
            var stay: [Word] = []
            for segment in segments {
                let rect = segment.dropFirst().reduce(segment[0].rect) { $0.union($1.rect) }
                let center = CGPoint(x: rect.midX, y: rect.midY)
                var owner: Int?
                // The letter of an option that is a drawing, however much of "(A)" Vision read: it is
                // the drawing's caption (set below), not part of its picture nor of the text.
                let spelled = segment.map(\.text).joined()
                if spelled.count <= 3, spelled.range(of: #"^[\(\[]?[A-Da-d]?[\)\]\.]$|^[\(\[][A-Da-d]?[\)\]\.]?$"#, options: .regularExpression) != nil,
                   let near = figures.firstIndex(where: { $0.insetBy(dx: -$0.width * 0.2, dy: -$0.height * 0.2).contains(center) }) {
                    labelRects[near] = labelRects[near].map { $0.union(rect) } ?? rect
                    continue
                }
                for (index, figure) in figures.enumerated() {
                    if figure.insetBy(dx: -0.004, dy: -0.004).contains(center) { owner = index; break }
                    if rect.minX >= figure.minX - 0.01, center.y >= figure.minY - 0.06, center.y <= figure.maxY + 0.06, rect.width < 0.4 { owner = index; break }
                    let tiny = segment.map(\.text).joined().count <= 3
                    if tiny, figure.insetBy(dx: -0.04, dy: -0.03).contains(center) { owner = index; break }
                }
                if let owner { grown[owner] = grown[owner].union(rect) } else { stay += segment }
            }
            kept.append(stay)
        }
        figures = grown.map { $0.intersection(CGRect(x: 0, y: 0, width: 1, height: 1)) }
        let remaining = zip(lines, kept).map { Line(text: $1.map(\.text).joined(separator: " "), rect: $0.rect, words: $1) }.filter { !$0.words.isEmpty }

        // Items: runs of words outside formulas, and the formulas, in the picture's own order.
        var items: [Item] = []
        for line in remaining {
            var run: [Word] = []
            func flush() {
                guard !run.isEmpty else { return }
                let rect = run.dropFirst().reduce(run[0].rect) { $0.union($1.rect) }
                items.append(Item(rect: rect, text: run.map(\.text).joined(separator: " "), formula: nil))
                run = []
            }
            for word in line.words {
                let center = CGPoint(x: word.rect.midX, y: word.rect.midY)
                if formulas.contains(where: { $0.rect.insetBy(dx: -0.004, dy: -0.01).contains(center) }) { flush() } else { run.append(word) }
            }
            flush()
        }
        for formula in formulas { items.append(Item(rect: formula.rect, text: formula.latex, formula: Self.reconciled(formula, with: lines))) }

        let context = Context(text: remaining.map(\.text).joined(separator: " "))
        let rows = Self.rows(items, size: size)

        // Figures that are the options of a multiple choice: several of a size, in a grid.
        let optionFigures = Self.optionFigures(figures, letters: letters, captions: &captions)

        var blocks: [QuestionTranscription.Block] = []
        var rowID = 0
        var placed = Set<Int>()
        var paragraph: Paragraph?
        func box(_ r: CGRect) -> [Double] { [Double(r.minX), Double(r.minY), Double(r.width), Double(r.height)] }
        func closeParagraph() {
            guard let p = paragraph else { return }
            paragraph = nil
            blocks.append(p.block(context: context, rules: rules))
        }
        func place(_ index: Int, row: Int? = nil) {
            closeParagraph()
            placed.insert(index)
            _ = row
            blocks.append(QuestionTranscription.Block(type: "figure", text: nil, box: box(figures[index]), caption: captions[index]))
        }
        func placeOptionFigures(upTo y: CGFloat) {
            let due = optionFigures.filter { !placed.contains($0) && figures[$0].minY < y }
            var groups: [[Int]] = []
            for index in due.sorted(by: { figures[$0].minY < figures[$1].minY }) {
                if let first = groups.last?.first, abs(figures[first].minY - figures[index].minY) < 0.5 * figures[first].height { groups[groups.count - 1].append(index) } else { groups.append([index]) }
            }
            for group in groups {
                for index in group.sorted(by: { figures[$0].minX < figures[$1].minX }) { place(index, row: rowID) }
                rowID += 1
            }
        }

        for (rowIndex, row) in rows.enumerated() {
            placeOptionFigures(upTo: row.rect.minY)
            let options = row.cells.filter(\.isOption)
            if !options.isEmpty, options.count == row.cells.count {
                closeParagraph()
                for cell in row.cells {
                    blocks.append(QuestionTranscription.Block(type: "text", text: cell.text(context: context, rules: rules), box: box(cell.rect)))
                }
                rowID += 1
            } else if row.cells.count == 1, row.cells[0].parts.count == 1, let formula = row.cells[0].parts[0].formula, formula.isDisplay {
                closeParagraph()
                blocks.append(QuestionTranscription.Block(type: "formula", text: formula.latex, box: box(row.cells[0].rect)))
            } else {
                let merged = Cell(parts: row.cells.flatMap(\.parts))
                if let open = paragraph, open.continues(with: merged) { paragraph?.append(merged) } else { closeParagraph(); paragraph = Paragraph(cell: merged) }
            }
            // A figure goes after the last line that is beside it (or the last above it).
            let nextTop = rows.indices.contains(rowIndex + 1) ? rows[rowIndex + 1].rect.midY : 2
            for index in figures.indices where !placed.contains(index) && !optionFigures.contains(index) {
                let figure = figures[index]
                let beside = rows.dropFirst(rowIndex + 1).contains { $0.rect.midY > figure.minY && $0.rect.midY < figure.maxY }
                if figure.minY < row.rect.midY && !beside || figure.maxY < nextTop { place(index) }
            }
        }
        closeParagraph()
        placeOptionFigures(upTo: 2)
        for index in figures.indices where !placed.contains(index) { place(index) }
        return QuestionTranscription(blocks: blocks)
    }

    /// Three or more drawings of about one size in a grid are the options of a multiple choice.
    /// Their letters are those read beside them; the ones Vision missed continue the sequence.
    private static func optionFigures(_ figures: [CGRect], letters: [Int: (text: String, rect: CGRect)], captions: inout [Int: String]) -> [Int] {
        guard figures.count >= 3, figures.count <= 6 else { return [] }
        _ = letters
        let areas = figures.map { $0.width * $0.height }
        guard let small = areas.min(), let large = areas.max(), large <= 2.2 * small else { return [] }
        let order = figures.indices.sorted { a, b in
            abs(figures[a].minY - figures[b].minY) < 0.5 * figures[a].height ? figures[a].minX < figures[b].minX : figures[a].minY < figures[b].minY
        }
        for (position, index) in order.enumerated() {
            let letter = String(UnicodeScalar(UInt8(65 + position)))
            captions[index] = "(" + letter + ")"
        }
        return order
    }

    /// Where the drawings are: ink that is not text, big enough to be a figure, and not a formula.
    /// Found before the formulas are read, so that the labels of a circuit are not read as formulas.
    static func figures(in image: CGImage, lines: [Line], formulas: [Formula] = []) -> [CGRect] {
        let size = CGSize(width: image.width, height: image.height)
        guard let ink = InkMap(image, size: size) else { return [] }
        let textBoxes = lines.map {
            CGRect(x: $0.rect.minX * size.width, y: $0.rect.minY * size.height, width: $0.rect.width * size.width, height: $0.rect.height * size.height).insetBy(dx: -2, dy: -2)
        }
        return ink.figures(in: CGRect(origin: .zero, size: size), excluding: textBoxes)
            .map { CGRect(x: $0.minX / size.width, y: $0.minY / size.height, width: $0.width / size.width, height: $0.height / size.height) }
            .filter { $0.width * $0.height >= 0.03 && $0.height >= 0.18 }
            .filter { figure in !formulas.contains { Self.covers($0.rect, figure) } }
            .sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
    }

    /// Most of `inner` is under `outer`.
    private static func covers(_ outer: CGRect, _ inner: CGRect) -> Bool {
        let shared = outer.intersection(inner)
        return !shared.isNull && shared.width * shared.height >= 0.5 * inner.width * inner.height
    }

    /// A formula recogniser confuses "<" with "≤"; Vision reads those signs right. Where Vision and the
    /// recogniser found the same number of such signs in the region, Vision's are taken, in order.
    static func reconciled(_ formula: Formula, with lines: [Line]) -> Formula {
        let region = formula.rect.insetBy(dx: -0.004, dy: -0.01)
        let seen = lines.flatMap(\.words).filter { region.contains(CGPoint(x: $0.rect.midX, y: $0.rect.midY)) }.map(\.text).joined(separator: " ")
        var out = formula
        let printed = seen.filter { "<>≤≥".contains($0) }
        let pattern = try? NSRegularExpression(pattern: #"\\le(?:q)?(?![A-Za-z])|\\ge(?:q)?(?![A-Za-z])|<|>"#)
        let ns = formula.latex as NSString
        let found = pattern?.matches(in: formula.latex, range: NSRange(location: 0, length: ns.length)) ?? []
        if !printed.isEmpty, printed.count == found.count {
            var latex = ""
            var last = 0
            for (match, sign) in zip(found, printed) {
                latex += ns.substring(with: NSRange(location: last, length: match.range.location - last))
                latex += ["<": "<", ">": ">", "≤": "\\leq ", "≥": "\\geq "][sign] ?? ns.substring(with: match.range)
                last = match.range.location + match.range.length
            }
            latex += ns.substring(from: last)
            out.latex = latex
        }
        if let end = seen.last(where: { !$0.isWhitespace }), ",.;:".contains(end) { out.printedMark = end }
        return out
    }

    /// A region the recogniser boxed that holds nothing but what Vision already read as plain
    /// words ("1 – O", a lone "k" or "A"): the words stay, as Vision read them. A formula with
    /// a power, a subscript, a fraction or any command is kept.
    private static func isPlainWord(_ formula: Formula, in lines: [Line]) -> Bool {
        var latex = formula.latex.replacingOccurrences(of: #"\\(mathrm|text|mathbf|boldsymbol|mathit)"#, with: "", options: .regularExpression)
        latex = latex.replacingOccurrences(of: #"^[\^_]\{([^{}]*)\}$"#, with: "$1", options: .regularExpression)
        latex = latex.replacingOccurrences(of: #"[{}\s.,;:]"#, with: "", options: .regularExpression)
        guard !latex.isEmpty, latex.range(of: #"[\\^_]"#, options: .regularExpression) == nil else { return false }
        let region = formula.rect.insetBy(dx: -0.004, dy: -0.01)
        let seen = lines.flatMap(\.words).filter { region.contains(CGPoint(x: $0.rect.midX, y: $0.rect.midY)) }
            .map { Repair.lookalikes($0.text).replacingOccurrences(of: #"[\s.,;:–—-]"#, with: "", options: .regularExpression) }.joined()
        guard !seen.isEmpty else { return false }
        let a = latex.replacingOccurrences(of: #"[–—-]"#, with: "", options: .regularExpression).lowercased(), b = seen.lowercased()
        return a == b || (a.count >= 1 && b.contains(a) && b.count <= a.count + 2)
    }

    private static func contains(_ outer: CGRect, _ inner: CGRect) -> Bool {
        let shared = outer.intersection(inner)
        return !shared.isNull && shared.width * shared.height >= 0.7 * inner.width * inner.height
    }

    // MARK: Rows and cells

    struct Item {
        var rect: CGRect
        var text: String
        var formula: Formula?
    }

    struct Cell {
        var parts: [Item]
        var rect: CGRect { parts.dropFirst().reduce(parts[0].rect) { $0.union($1.rect) } }
        var plain: String { parts.map(\.text).joined(separator: " ") }
        var isOption: Bool { Self.label(of: plain) != nil }
        var startsNewParagraph: Bool {
            let t = plain.trimmingCharacters(in: .whitespaces)
            return t.range(of: #"^([•●·\-–*]\s|\(?[A-Da-d][\)\.]\s|[IVX]+\.\s|\d+(\.\d+)*\.?\s)"#, options: .regularExpression) != nil
        }

        /// The letter of the option label this cell starts with.
        var letter: Character? {
            Self.label(of: plain)?.first(where: \.isLetter).map { Character($0.uppercased()) }
        }

        /// Writes the letter over a label-shaped start Vision misread: "(0)" → "(C)".
        mutating func relabel(as letter: UInt8) {
            guard let first = parts.first, first.formula == nil,
                  let range = first.text.range(of: #"^[\(\[][A-Za-z0-9]{0,2}[\)\]]"#, options: .regularExpression) else { return }
            let open = first.text[range].first == "[" ? "[" : "(", close = open == "[" ? "]" : ")"
            parts[0].text.replaceSubrange(range, with: open + String(UnicodeScalar(letter)) + close)
        }

        static func label(of text: String) -> String? {
            let t = text.trimmingCharacters(in: .whitespaces)
            guard let r = t.range(of: #"^[\(\[]?[A-Da-d][\)\.\]](?=\s|$)"#, options: .regularExpression) else { return nil }
            return String(t[r])
        }

        /// The cell as a block's text: maths between `$`, the rest as it was read.
        func text(context: Context, rules: Bool) -> String {
            var out = ""
            var dropPunctuation: Character?
            for part in parts {
                var piece = part.text
                if let mark = dropPunctuation, piece.first == mark { piece.removeFirst() }
                dropPunctuation = nil
                if !out.isEmpty, !(piece.first.map { ",.;:".contains($0) } ?? false) { out += " " }
                if let formula = part.formula {
                    // The punctuation a formula was boxed with belongs to the sentence, and is not said twice.
                    var latex = formula.latex.trimmingCharacters(in: .whitespaces)
                    var mark = ""
                    if !formula.isDisplay, let last = latex.last, ",.;:".contains(last) {
                        latex.removeLast()
                        mark = String(formula.printedMark ?? last)
                        dropPunctuation = formula.printedMark ?? last
                    }
                    out += "$" + latex.trimmingCharacters(in: .whitespaces) + "$" + mark
                } else { out += piece }
            }
            return rules ? Repair.apply(out, context: context, isOption: isOption) : out
        }
    }

    struct Row {
        var cells: [Cell]
        var rect: CGRect { cells.dropFirst().reduce(cells[0].rect) { $0.union($1.rect) } }
    }

    struct Paragraph {
        var cells: [Cell]
        init(cell: Cell) { cells = [cell] }
        var rect: CGRect { cells.dropFirst().reduce(cells[0].rect) { $0.union($1.rect) } }
        /// A line wraps the one above when it is not a new item, follows closely, and the line above
        /// has not ended a sentence.
        func continues(with cell: Cell) -> Bool {
            guard let last = cells.last, !cell.startsNewParagraph else { return false }
            let closely = cell.rect.minY - last.rect.maxY < last.rect.height * 0.9
            let text = last.plain.trimmingCharacters(in: .whitespaces)
            let ended = text.range(of: #"[.:;?!]\s*\$?$"#, options: .regularExpression) != nil
            return closely && !ended
        }
        mutating func append(_ cell: Cell) { cells.append(cell) }
        func block(context: Context, rules: Bool) -> QuestionTranscription.Block {
            let text = cells.map { $0.text(context: context, rules: rules) }.joined(separator: " ")
            let r = rect
            return QuestionTranscription.Block(type: "text", text: Repair.joinWrapped(text), box: [Double(r.minX), Double(r.minY), Double(r.width), Double(r.height)])
        }
    }

    /// Items on one line of the page: those whose vertical extents overlap. Within a row,
    /// a wide gap starts a new cell (the columns of a multiple choice).
    static func rows(_ items: [Item], size: CGSize) -> [Row] {
        let sorted = items.sorted { $0.rect.midY < $1.rect.midY }
        var groups: [[Item]] = []
        var extents: [(CGFloat, CGFloat)] = []
        for item in sorted {
            if let index = extents.indices.last(where: { overlap(extents[$0], (item.rect.minY, item.rect.maxY)) >= 0.5 }) {
                groups[index].append(item)
                extents[index] = (min(extents[index].0, item.rect.minY), max(extents[index].1, item.rect.maxY))
            } else {
                groups.append([item]); extents.append((item.rect.minY, item.rect.maxY))
            }
        }
        var rows: [Row] = []
        for group in groups.sorted(by: { ($0.map(\.rect.minY).min() ?? 0) < ($1.map(\.rect.minY).min() ?? 0) }) {
            let ordered = group.sorted { $0.rect.minX < $1.rect.minX }
            let heights = ordered.filter { $0.formula == nil }.map { $0.rect.height * size.height }.sorted()
            let lineHeight = heights.isEmpty ? (ordered.map { $0.rect.height * size.height }.min() ?? 20) : heights[heights.count / 2]
            var cells: [Cell] = []
            for item in ordered {
                if var last = cells.last, (item.rect.minX - last.rect.maxX) * size.width <= 2.2 * lineHeight {
                    last.parts.append(item); cells[cells.count - 1] = last
                } else { cells.append(Cell(parts: [item])) }
            }
            // A row of several cells is a row of options only if more than one begins with a letter;
            // otherwise it is one line with wide gaps.
            if cells.count > 1, cells.filter(\.isOption).count < 2 {
                cells = [Cell(parts: cells.flatMap(\.parts))]
            } else if cells.count > 1 {
                // The letters Vision misread in a row of options ("(0)", "()") continue the sequence.
                let first = cells.firstIndex(where: \.isOption) ?? 0
                if let base = cells[first].letter.flatMap({ $0.asciiValue }).map({ Int($0) - 65 - first }) {
                    for index in cells.indices where !cells[index].isOption { cells[index].relabel(as: UInt8(65 + base + index)) }
                }
            }
            rows.append(Row(cells: cells))
        }
        return rows
    }

    private static func overlap(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat)) -> CGFloat {
        let shared = min(a.1, b.1) - max(a.0, b.0)
        guard shared > 0 else { return 0 }
        return shared / max(0.0001, min(a.1 - a.0, b.1 - b.0))
    }

    /// What the whole text says about the subject, for the repairs that depend on it.
    struct Context {
        var electrical: Bool
        init(text: String) {
            electrical = text.range(
                of: #"circuito|resistência|resistor|tensão|corrente|Thévenin|Norton|\bmA\b|\bmH\b|kΩ|\bV\d?\s*=|\bR[a-zA-Z0-9]{0,2}\s*="#,
                options: [.regularExpression, .caseInsensitive]
            ) != nil
        }
    }
}
