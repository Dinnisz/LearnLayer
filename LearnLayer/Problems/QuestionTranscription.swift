//
//  QuestionTranscription.swift
//  LearnLayer
//

import Foundation
import CoreGraphics
import CryptoKit

/// The question as the solving model read it from the picture, in order: prose with
/// inline maths, display formulas, and where the figures are. The app typesets it, so
/// the student never sees the raw crop or the Mac's own (garbled) reading of it.
/// It comes in the same reply as the solution, so it costs no call of its own.
nonisolated struct QuestionTranscription: Codable, Equatable, Sendable {
    nonisolated struct Block: Codable, Equatable, Sendable {
        /// "text", "formula" or "figure".
        var type: String
        /// Prose with `$…$` for typeset maths (text), or LaTeX (formula).
        var text: String?
        /// Where it is in the picture: x, y, width, height as shares (0 to 1) of the picture.
        var box: [Double]?
        /// A figure's label ("A", "Figura 1"), shown under it.
        var caption: String?

        init(type: String, text: String? = nil, box: [Double]? = nil, caption: String? = nil) {
            self.type = type
            self.text = text
            self.box = box
            self.caption = caption
        }

        private enum CodingKeys: String, CodingKey { case type, text, box, caption }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            type = ((try? container.decodeIfPresent(String.self, forKey: .type)) ?? "text").lowercased()
            text = try? container.decodeIfPresent(String.self, forKey: .text)
            box = try? container.decodeIfPresent([Double].self, forKey: .box)
            caption = try? container.decodeIfPresent(String.self, forKey: .caption)
        }

        /// The box as a rectangle in the unit square, kept inside it; nil when it is not one.
        var rect: CGRect? {
            guard let box, box.count == 4, box.allSatisfy(\.isFinite) else { return nil }
            let x = min(max(box[0], 0), 1), y = min(max(box[1], 0), 1)
            let w = min(max(box[2], 0), 1 - x), h = min(max(box[3], 0), 1 - y)
            guard w > 0.01, h > 0.005 else { return nil }
            return CGRect(x: x, y: y, width: w, height: h)
        }

        var isFigure: Bool { type == "figure" }
    }

    var blocks: [Block]

    /// What is worth showing: at least one block with something in it.
    var isUsable: Bool {
        blocks.contains { $0.isFigure || !($0.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// The text the highlights are looked up in: prose with the `$` marks dropped and formulas
    /// as their LaTeX, one block per line. What the student reads is what a quote must match.
    var plainText: String {
        blocks.compactMap { block -> String? in
            guard !block.isFigure, let text = block.text else { return nil }
            return text.replacingOccurrences(of: "$", with: "")
        }.joined(separator: "\n")
    }

    // MARK: Checking it against the Mac's reading

    /// A transcription that drops or changes the numbers the Mac read is not shown: a wrong
    /// digit stated with confidence is worse than a clean crop. Vision gets digits right even
    /// where it garbles formulas, so its numbers are the check. With too few numbers to
    /// judge by, the transcription stands.
    func agrees(withReading reading: String) -> Bool {
        let expected = Self.numbers(in: reading)
        guard expected.count >= 3 else { return true }
        let shown = Set(Self.numbers(in: blocks.compactMap(\.text).joined(separator: " ")))
        let missing = expected.filter { !shown.contains($0) }.count
        return Double(missing) / Double(expected.count) <= 0.4
    }

    /// The part labels ("(ii)", "b)", "3(iii)") that open a block or a line of one, as "ii", "b", "iii".
    var partLabels: Set<String> {
        guard let pattern = try? NSRegularExpression(pattern: #"(?m)^\s*(?:\d+\s*\.?\s*)?\(?([ivx]+|[a-z])\)(?=\s|$)"#) else { return [] }
        var found: Set<String> = []
        for text in blocks.compactMap(\.text) {
            let ns = text as NSString
            for match in pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                found.insert(ns.substring(with: match.range(at: 1)))
            }
        }
        return found
    }

    /// This reading of a part's own picture with `label` («l)», «(b)»), the label the PDF prints, at the start of its
    /// first line: what Vision read there in its place («1)», «I)», «|)» for «l)», «9)» for «q)») is replaced, and
    /// with nothing read there the label is put in front. Unchanged when it already carries that label alone.
    func withPartLabel(_ label: String) -> QuestionTranscription {
        let bare = label.trimmingCharacters(in: CharacterSet(charactersIn: "()[] "))
        guard !bare.isEmpty, partLabels != [bare],
              let index = blocks.firstIndex(where: { !$0.isFigure && !($0.text ?? "").trimmingCharacters(in: .whitespaces).isEmpty }),
              let text = blocks[index].text else { return self }
        let ns = text as NSString
        let lookalike = try? NSRegularExpression(pattern: #"^(\s*)(\$\s*)?[\(\[]?[0-9A-Za-z|]{1,4}[\)\]](?:\s+|(?=\$)|$)"#)
        var out = blocks
        if let match = lookalike?.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
            let dollar = match.range(at: 2).location == NSNotFound ? "" : "$"
            out[index].text = label + " " + dollar + ns.substring(from: NSMaxRange(match.range))
        } else {
            out[index].text = label + " " + text.trimmingCharacters(in: .whitespaces)
        }
        return QuestionTranscription(blocks: out)
    }

    /// The letters a reader takes a part's letter for, in a label («1)», «I)» or «|)» for «l)», «9)» for «q)»).
    static let labelLookalikes: [String: String] = [
        "l": "1I|", "i": "1l|", "q": "9", "g": "9", "o": "0", "s": "5", "z": "2", "b": "6",
    ]

    /// This reading with the clicked part's letter in its label where the reader wrote a lookalike («1) \ln…» for part l):
    /// only when it carries no part label and exactly one line opens with such a label. Unchanged otherwise.
    func withLookalikeLabel(part: String?) -> QuestionTranscription {
        guard let part, partLabels.isEmpty, let letters = Self.labelLookalikes[part],
              let pattern = try? NSRegularExpression(
                  pattern: #"(?m)^(\s*(?:\$\s*)?\(?)(["# + NSRegularExpression.escapedPattern(for: letters) + #"])(\))(?=\s|\$|$)"#
              ) else { return self }
        let hits = blocks.indices.flatMap { index -> [Int] in
            let text = blocks[index].text ?? ""
            return Array(repeating: index, count: pattern.numberOfMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length)))
        }
        guard hits.count == 1, let index = hits.first, let text = blocks[index].text else { return self }
        var out = blocks
        out[index].text = pattern.stringByReplacingMatches(
            in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: "$1" + part + "$3"
        )
        return QuestionTranscription(blocks: out)
    }

    /// A reading of the clicked part `part` ("ii"): it carries that part's label and no other, so a reading of a
    /// sibling part is never shown in its place. With no part to check (nil), any reading is.
    func isOf(part: String?) -> Bool {
        guard let part else { return true }
        return partLabels == [part]
    }

    /// Which check a reading fails, said for a log ("isOf(part: i), labels []"); nil when it may be shown.
    /// `reading` is the Mac's text whose numbers it must keep (nil: no such check).
    func rejection(part: String?, reading: String?) -> String? {
        if !isUsable { return "isUsable" }
        if !isOf(part: part) { return "isOf(part: \(part ?? "-")), labels [\(partLabels.sorted().joined(separator: ", "))]" }
        if let reading, !agrees(withReading: reading) {
            let shown = Set(Self.numbers(in: blocks.compactMap(\.text).joined(separator: " ")))
            let missing = Self.numbers(in: reading).filter { !shown.contains($0) }
            return "agrees(withReading:), missing \(missing.joined(separator: " ")) of \(Self.numbers(in: reading).joined(separator: " "))"
        }
        return nil
    }

    /// The part a question's label names ("3(ii)" in group "3" is "ii"); nil for a whole question or a label
    /// whose part is not a letter or a roman numeral.
    static func part(ofLabel label: String, group: String) -> String? {
        guard label != group, label.hasPrefix(group) else { return nil }
        let token = label.dropFirst(group.count).trimmingCharacters(in: CharacterSet(charactersIn: "(). ")).lowercased()
        return token.range(of: #"^([ivx]+|[a-z])$"#, options: .regularExpression) != nil ? token : nil
    }

    /// This reading's words and formulas with `figures` (boxes in the PDF's own area, from which the app
    /// redraws them) in place of its own figure blocks: the i-th figure takes the i-th place, any left over
    /// goes before the first option (or last), and a figure the PDF has no drawing for is dropped.
    func replacingFigures(with figures: [Block]) -> QuestionTranscription {
        var out: [Block] = []
        var next = 0
        for block in blocks {
            guard block.isFigure else { out.append(block); continue }
            if next < figures.count { out.append(figures[next]); next += 1 }
        }
        if next < figures.count {
            let at = out.firstIndex { PDFQuestionRead.isOption($0.text ?? "") } ?? out.count
            out.insert(contentsOf: figures[next...], at: at)
        }
        return QuestionTranscription(blocks: out)
    }

    /// Readings of pictures stacked one under the other as one question, in order: each block's box (a share of
    /// its own picture) brought to a share of the whole, from `share`, where that picture sits in it. A block
    /// with no box (the PDF's own words) is given its picture's place.
    static func stacked(_ pieces: [(transcription: QuestionTranscription, share: CGRect)]) -> QuestionTranscription {
        var blocks: [Block] = []
        for (transcription, share) in pieces {
            for var block in transcription.blocks {
                let own = block.rect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
                block.box = [
                    share.minX + own.minX * share.width, share.minY + own.minY * share.height,
                    own.width * share.width, own.height * share.height,
                ].map(Double.init)
                blocks.append(block)
            }
        }
        return QuestionTranscription(blocks: blocks)
    }

    static func numbers(in text: String) -> [String] {
        guard let pattern = try? NSRegularExpression(pattern: #"\d+(?:[.,]\d+)?"#) else { return [] }
        let ns = text as NSString
        return pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            ns.substring(with: $0.range).replacingOccurrences(of: ",", with: ".")
        }
    }

    /// Text the app read through Accessibility that is clearly not prose: formulas that came out
    /// as strings of stray symbols and one-letter lines. Such text is not shown as it is.
    static func looksGarbled(_ text: String) -> Bool {
        let scalars = text.unicodeScalars.filter { !$0.properties.isWhitespace }
        guard scalars.count >= 12 else { return false }
        let plain = CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: ".,;:!?()'\"-–—%/°+=<>[]{}ºª€$"))
        let odd = scalars.filter { !plain.contains($0) }.count
        let shortLines = text.split(separator: "\n").filter { $0.trimmingCharacters(in: .whitespaces).count <= 2 }.count
        return Double(odd) / Double(scalars.count) > 0.06 || shortLines >= 4
    }

    /// The question's own text as blocks, when nothing was read from a picture: paragraphs
    /// split at blank lines or at a numbered option.
    static func fromPlainText(_ text: String) -> QuestionTranscription {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }
        let blocks = lines.filter { !$0.isEmpty }.map { Block(type: "text", text: $0.replacingOccurrences(of: "$", with: "")) }
        return QuestionTranscription(blocks: cleanedPictureReading(blocks))
    }

    /// A reading of a picture as the student wrote it: no bullet the reader took from the question's
    /// number or a stray mark ("•Um bloco…"), and one sentence the picture wrapped ("…que faz um" /
    /// "ângulo de 30°…") is one block again.
    static func cleanedPictureReading(_ blocks: [Block]) -> [Block] {
        var result: [Block] = []
        for var block in blocks {
            if block.type == "text", let text = block.text {
                block.text = text.replacingOccurrences(of: #"^[\s•·◦▪●∙‣]+"#, with: "", options: .regularExpression)
            }
            if block.type == "text", let text = block.text, !text.isEmpty,
               let last = result.last, last.type == "text", let previous = last.text, continuesSentence(previous, with: text) {
                result[result.count - 1].text = previous.trimmingCharacters(in: .whitespaces) + " " + text
                continue
            }
            result.append(block)
        }
        return result
    }

    /// `next` carries on the sentence `previous` left open: no full stop, colon or question mark
    /// before it, and it starts with a small letter.
    static func continuesSentence(_ previous: String, with next: String) -> Bool {
        let end = previous.trimmingCharacters(in: .whitespaces)
        guard let lastCharacter = end.last, !".:?!;$".contains(lastCharacter) else { return false }
        let start = next.trimmingCharacters(in: .whitespaces)
        guard let first = start.first, first.isLowercase else { return false }
        // A part's own label ("a) Calcule", "b. Determine") starts a new block.
        return start.range(of: #"^[a-z][).]\s"#, options: .regularExpression) == nil
    }

    // MARK: Which requests ask for it

    private nonisolated(unsafe) static var requested: Set<String> = []
    private static let lock = NSLock()

    /// The picture of a question shown by the app itself asks the model to transcribe it; a
    /// question read from a PDF page, shown as the page, does not (no tokens spent on it).
    static func request(for images: [Data]) {
        guard !images.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        requested.insert(Self.digest(images))
    }

    static func isRequested(for images: [Data]) -> Bool {
        guard !images.isEmpty else { return false }
        lock.lock(); defer { lock.unlock() }
        return requested.contains(Self.digest(images))
    }

    private static func digest(_ images: [Data]) -> String {
        images.map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }.joined(separator: "|")
    }

    // MARK: What the model is told

    /// Said in both prompts that read a question from a picture: the printed layout of a formula is its meaning.
    static let structureRule = """
    Keep the layout of every formula as printed, as LaTeX: a sum or product WITH its limits \
    ($\\sum_{k=1}^{n} k^2 = \\frac{n(n+1)}{2}$), fractions ($\\frac{a}{b}$), roots, powers and indices on brackets \
    or functions, limits, integrals with their bounds, a piecewise definition with its brace \
    ($\\begin{cases} … & x>0 \\\\ … & x\\le 0 \\end{cases}$), inverse trigonometric functions \
    ($\\operatorname{arcsen}\\frac{x}{\\sqrt{1+x^2}}$). Write every fraction with explicit braces, \
    so its grouping is never in doubt: $\\frac{\\operatorname{arcsen} x}{1+x^2}$ (the function over the \
    denominator) is not $\\operatorname{arcsen}\\frac{x}{1+x^2}$ (the function of the fraction). Never flatten a formula into loose tokens \
    ("n k=1 k 2 = n(n + 1) 4", "1 (cosh x) x"): if text read by the Mac disagrees with the picture, the picture is right.
    """

    static let instruction = """


    The picture is the question as the student sees it, and the student sees it ONLY through your \
    "question" field, so transcribe it faithfully, in the language it is printed in, and write \
    "question" FIRST, before "subject": an array of blocks in reading order, each \
    {"type", "text", "box", "caption"}:
    - "text": a paragraph, an option ("A) …") or a heading, as printed, with its label. Plain numbers, \
    units and simple symbols (12 m/s, 30°, v₀, x²) are plain Unicode; use $…$ only for what needs \
    typesetting (fractions, roots, integrals, limits, sums, matrices, long expressions), as LaTeX \
    SwiftMath can draw. Never invent or fix anything, and copy every number exactly. \
    A highlight or quote later can only be words outside $…$. \(structureRule)
    - "formula": a display formula on its own line, as LaTeX (no $).
    - "figure": a drawing, circuit, graph, table image or diagram, with NO text (set "text" null); \
    "caption" its printed label or null. An option drawn as a picture is a "figure" with "caption" \
    its letter.
    "box" is where the block is in the picture: [x, y, width, height] as shares from 0 to 1 of the \
    picture's width and height from its top-left, tight around it (always set, for figures too). \
    Words printed inside a figure (labels, values) belong to the figure, not to a text block. \
    "question" is never null here. Then solve as usual: the "quotes" and "highlight" of a step are \
    copied from your own transcription's text, character for character.
    """

    static let blockSchema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["type", "text", "box", "caption"],
        "properties": [
            "type": ["type": "string", "enum": ["text", "formula", "figure"]],
            "text": ["type": ["string", "null"]],
            "box": ["type": ["array", "null"], "items": ["type": "number"]],
            "caption": ["type": ["string", "null"]],
        ],
    ]
}
