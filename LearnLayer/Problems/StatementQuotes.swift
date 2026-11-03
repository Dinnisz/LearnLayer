//
//  StatementQuotes.swift
//  LearnLayer
//

import Foundation

/// The data a step uses, underlined in the question's statement while that
/// step is open, hovered or being said. Only a quote found word for word in
/// the statement is ever underlined; anything else is dropped without a word.
nonisolated enum StatementQuotes {
    /// A quote found in the statement, where it is and its colour.
    struct Underline: Equatable, Sendable {
        /// The quote with its spaces evened out, which is what is looked up on the page.
        var quote: String
        /// UTF-16 range in the statement.
        var range: NSRange
        /// The quote's place in the order the steps first use the data, the
        /// same in every step (every one is drawn in the accent, see `QuoteColor`).
        var color: Int
    }

    /// Every place `quote` stands in `statement`, word for word. Runs of
    /// spaces and line breaks count as one space, since the PDF's text breaks
    /// lines where the model's quote doesn't. A quote never starts or ends in
    /// the middle of a word or number ("12" is not in "120").
    static func ranges(of quote: String, in statement: String) -> [NSRange] {
        guard !statement.isEmpty, let pattern = Self.pattern(of: quote),
              let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = statement as NSString
        return regex.matches(in: statement, range: NSRange(location: 0, length: ns.length)).map(\.range).filter { range in
            isBoundary(before: range.location, in: ns) && isBoundary(after: NSMaxRange(range), in: ns)
        }
    }

    /// PDFKit's `page.string` and the character indices `selection(for: NSRange)` reads can disagree
    /// by a character or two (a space or line break the string has and the page's characters don't),
    /// which puts a mark on the space before the quote and off its last letter. The range near `range`
    /// whose text, read back through `read`, is exactly the quote, nothing more at either end; `range`
    /// itself when none within `reach` characters is.
    static func aligned(_ range: NSRange, quote: String, reach: Int = 3, read: (NSRange) -> String?) -> NSRange {
        var shifts = [0]
        for step in 1...max(1, reach) { shifts += [-step, step] }
        for shift in shifts {
            for stretch in [0, -1, 1, -2, 2] {
                let moved = NSRange(location: range.location + shift, length: range.length + stretch)
                guard moved.location >= 0, moved.length > 0, let text = read(moved) else { continue }
                let ns = text as NSString
                guard let first = text.unicodeScalars.first, let last = text.unicodeScalars.last,
                      !CharacterSet.whitespacesAndNewlines.contains(first), !CharacterSet.whitespacesAndNewlines.contains(last),
                      ranges(of: quote, in: text).contains(where: { $0.location == 0 && $0.length == ns.length }) else { continue }
                return moved
            }
        }
        return range
    }

    /// The quote as a pattern, nil when it has nothing but spaces. A run of spaces matches any run of
    /// them. A sign ("−", "+", "=") matches a run of that sign, with or without spaces round it, and a
    /// minus any of the dashes a PDF gives out for one: a page set in a math font can give out each sign
    /// twice ("x³ −− 3x² ++ 5"), and the model copies whichever text it was given.
    private static func pattern(of quote: String) -> String? {
        var pattern = ""
        var previous: Character?
        var spaced = false
        for character in quote.trimmingCharacters(in: .whitespacesAndNewlines) {
            if character.isWhitespace {
                spaced = true
                continue
            }
            let sign = Self.sign(character)
            if let previous {
                let before = Self.sign(previous)
                // "−−" or "− −": one sign, already matched as a run.
                if let sign, sign == before {
                    spaced = false
                    continue
                }
                if sign != nil || before != nil { pattern += #"\s*"# } else if spaced { pattern += #"\s+"# }
            }
            pattern += sign.map { "\($0)+" } ?? symbolTolerant(character)
            previous = character
            spaced = false
        }
        return pattern.isEmpty ? nil : pattern
    }

    /// `text` with each run of one sign written once ("x³ −− 3x² ++ 5" → "x³ − 3x² + 5"): how the page
    /// reads, where a math font's text gives out each sign twice.
    static func readable(_ text: String) -> String {
        var result = ""
        var lastSign: String?
        var spaced = false
        for character in text {
            if character.isWhitespace {
                spaced = true
                continue
            }
            let sign = Self.sign(character)
            if let sign, sign == lastSign { continue }
            if spaced, !result.isEmpty { result.append(" ") }
            result.append(character)
            lastSign = sign
            spaced = false
        }
        return result
    }

    /// The class of characters a sign may be printed as, nil for anything that is not a sign.
    private static func sign(_ character: Character) -> String? {
        switch character {
        case "-", "−", "–", "‐", "‑": "[-−–‐‑]"
        case "+": #"\+"#
        case "=": "="
        default: nil
        }
    }

    /// A character as a pattern. Circuit sheets set their ohm and micro signs in the Symbol font, so the PDF's
    /// text reads "1 kW" for "1 kΩ" and "100 F" for "100 µF": the signs match what the font gives out. A
    /// superscript or subscript digit matches the plain one a page's text gives out for it ("x3" for "x³"),
    /// also after a caret or an underscore ("x^3", "v_0").
    private static func symbolTolerant(_ character: Character) -> String {
        switch character {
        case "Ω", "Ω": return "[ΩΩW]"
        case "µ", "μ": return "[µμ]?"
        default:
            if let digit = Self.superscripts.firstIndex(of: character) {
                return #"\^?["# + "\(character)\(Self.superscripts.distance(from: Self.superscripts.startIndex, to: digit))]"
            }
            if let digit = Self.subscripts.firstIndex(of: character) {
                return "_?[\(character)\(Self.subscripts.distance(from: Self.subscripts.startIndex, to: digit))]"
            }
            // And the other way: a plain digit in the quote ("x3") matches the superscript the page has.
            if character.isASCII, let value = character.wholeNumberValue {
                return "[\(character)\(Array(Self.superscripts)[value])]"
            }
            if let italic = mathItalic(character) { return "[\(character)\\x{\(String(italic.value, radix: 16))}]" }
            return NSRegularExpression.escapedPattern(for: String(character))
        }
    }

    private static let superscripts = "⁰¹²³⁴⁵⁶⁷⁸⁹"
    private static let subscripts = "₀₁₂₃₄₅₆₇₈₉"

    /// The mathematical italic letter a PDF may print for a plain one (a formula typeset in Cambria Math or
    /// STIX writes "𝑅𝑇ℎ" where the typeset question's text, and so the model's quote, has "RTh").
    private static func mathItalic(_ character: Character) -> Unicode.Scalar? {
        guard character.isASCII, let scalar = character.unicodeScalars.first else { return nil }
        switch scalar.value {
        case 0x41...0x5A: return Unicode.Scalar(0x1D434 + scalar.value - 0x41)
        case 0x61...0x7A: return scalar.value == 0x68 ? Unicode.Scalar(0x210E) : Unicode.Scalar(0x1D44E + scalar.value - 0x61)
        default: return nil
        }
    }

    /// Nothing that continues a word or a number sits just outside the match.
    private static func isBoundary(before location: Int, in text: NSString) -> Bool {
        guard location > 0 else { return true }
        let inside = text.rangeOfComposedCharacterSequence(at: location)
        let outside = text.rangeOfComposedCharacterSequence(at: location - 1)
        return !(continuesWord(text.substring(with: outside)) && continuesWord(text.substring(with: inside)))
    }

    private static func isBoundary(after location: Int, in text: NSString) -> Bool {
        guard location > 0, location < text.length else { return true }
        let inside = text.rangeOfComposedCharacterSequence(at: location - 1)
        let outside = text.rangeOfComposedCharacterSequence(at: location)
        return !(continuesWord(text.substring(with: outside)) && continuesWord(text.substring(with: inside)))
    }

    private static func continuesWord(_ character: String) -> Bool {
        character.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
    }

    /// One key per piece of data, so "v0 = 12 m/s" and "v0  =  12 m/s" share a colour.
    static func key(_ quote: String) -> String {
        quote.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// A colour for each piece of data found in the statement, in the order
    /// the steps first use it. The same solution always gets the same colours,
    /// whichever step is open.
    static func palette(steps: [[String]], statement: String) -> [String: Int] {
        var colors: [String: Int] = [:]
        var next = 0
        for quotes in steps {
            for quote in quotes {
                let key = key(quote)
                guard !key.isEmpty, colors[key] == nil, !ranges(of: key, in: statement).isEmpty else { continue }
                colors[key] = next
                next += 1
            }
        }
        return colors
    }

    /// The step open on the stage, from 0: the one clicked in the whole
    /// solution, the one reached after a hint; nil when none is.
    static func openStep(isSolution: Bool, isHint: Bool, selected: Int?, current: Int, count: Int) -> Int? {
        if isSolution { return selected.flatMap { (0..<count).contains($0) ? $0 : nil } }
        if isHint, current >= 1, current <= count { return current - 1 }
        return nil
    }

    /// The step whose data is underlined: the one under the pointer, else the open one.
    static func shownStep(active: Int?, hovered: Int?) -> Int? {
        hovered ?? active
    }

    /// What is underlined in `statement`: the data of step `step` and any
    /// quote of the solution that is being said right now, each at its first
    /// place in the statement, in its colour. A quote the statement doesn't
    /// hold, or that has no colour, is skipped. `colors` defaults to the
    /// palette of this statement; the stage passes the whole group's, so a
    /// part and its group statement agree.
    static func underlines(
        steps: [[String]], step: Int?, spoken: String? = nil, statement: String, colors: [String: Int]? = nil
    ) -> [Underline] {
        let colors = colors ?? palette(steps: steps, statement: statement)
        var quotes: [String] = []
        if let step, steps.indices.contains(step) { quotes += steps[step] }
        if let spoken, !spoken.isEmpty {
            quotes += steps.joined().filter { !ranges(of: $0, in: spoken).isEmpty }
        }
        var seen: Set<String> = []
        var result: [Underline] = []
        for quote in quotes {
            let key = key(quote)
            guard seen.insert(key).inserted, let color = colors[key],
                  let range = ranges(of: key, in: statement).first else { continue }
            result.append(Underline(quote: key, range: range, color: color))
        }
        return result
    }

    /// One piece of evidence per target: once `magnified` is shown in a lens, its quote and any
    /// underline that runs into the same words are dropped, so the text is never magnified and
    /// underlined at once.
    static func excluding(_ magnified: Underline?, from underlines: [Underline]) -> [Underline] {
        guard let magnified else { return underlines }
        return underlines.filter { $0.quote != magnified.quote && NSIntersectionRange($0.range, magnified.range).length == 0 }
    }

    /// True when `quote` is, or shares its words with, one of the quotes ringed or enlarged now
    /// (`evidence`, as keys): it is shown once, so it is not underlined anywhere else.
    static func isEvidence(_ quote: String, _ evidence: Set<String>) -> Bool {
        let key = key(quote)
        guard !key.isEmpty else { return false }
        return evidence.contains { !$0.isEmpty && ($0 == key || $0.contains(key) || key.contains($0)) }
    }

    /// Of a step's quotes, those that share words of `statement` with a quote shown on the question
    /// (`shown`), each given in the question's own words (a lesson may quote it loosely, "x³ −− 3x²"),
    /// once, in the question's order. A shown quote not found in the statement matches by its text.
    static func matching(_ quotes: [(quote: String, color: Int)], shown: [String], statement: String) -> [(quote: String, color: Int)] {
        let ns = statement as NSString
        var seen: Set<String> = []
        return shown.compactMap { quote in
            let match: (quote: String, color: Int)?
            let words: String
            if let range = ranges(of: quote, in: statement).first {
                words = readable(key(ns.substring(with: range)))
                match = quotes.first { step in
                    ranges(of: step.quote, in: statement).contains { NSIntersectionRange($0, range).length > 0 }
                }
            } else {
                match = quotes.first { isEvidence($0.quote, [key(quote)]) }
                words = readable(key(quote))
            }
            guard let match, !words.isEmpty, seen.insert(words).inserted else { return nil }
            return (words, match.color)
        }
    }

    /// The sentence of `text` that the character at `offset` (UTF-16) is in,
    /// or nil past the end.
    static func sentence(at offset: Int, in text: String) -> String? {
        let ns = text as NSString
        guard offset >= 0, offset < ns.length else { return nil }
        var found: String?
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .bySentences) { sentence, range, enclosing, stop in
            if NSLocationInRange(offset, enclosing) {
                found = sentence
                stop.pointee = true
            }
        }
        return found
    }
}

extension ProblemSolution.Part {
    /// Each step's quotes, in the order the steps are shown (cards, else plain steps, which have none).
    var stepQuotes: [[String]] {
        if let cards, !cards.isEmpty { return cards.map { $0.quotes ?? [] } }
        return steps.map { _ in [] }
    }

    /// What is underlined in the statement for each step: its data, then the key words it
    /// turns on (`highlight`), once each.
    var stepMarks: [[String]] {
        guard let cards, !cards.isEmpty else { return stepQuotes }
        return cards.map { card in
            var seen: Set<String> = []
            return ((card.quotes ?? []) + (card.highlight ?? [])).filter { seen.insert(StatementQuotes.key($0)).inserted }
        }
    }

    /// The spot in the crop each step is about, when the model placed one.
    var stepFocus: [ProblemSolution.Focus?] {
        guard let cards, !cards.isEmpty else { return steps.map { _ in nil } }
        return cards.map(\.focus)
    }
}

extension QuestionSession {
    /// The statement the model was given, which its quotes are checked against. When the app
    /// shows the question as the model transcribed it, that is the text the student reads,
    /// and the one the quotes are checked against.
    var statementText: String {
        if let shownStatement { return shownStatement }
        return question.groupText.isEmpty ? question.text : question.groupText
    }

    /// A colour for each piece of data the part's steps quote from the statement.
    var quoteColors: [String: Int] {
        guard let part else { return [:] }
        return StatementQuotes.palette(steps: part.stepMarks, statement: statementText)
    }

    /// A step's quotes that are in the statement, with their colours, in the step's order.
    func verifiedQuotes(step: Int) -> [(quote: String, color: Int)] {
        guard let part, part.stepQuotes.indices.contains(step) else { return [] }
        let colors = quoteColors
        var seen: Set<String> = []
        return part.stepQuotes[step].compactMap { quote in
            let key = StatementQuotes.key(quote)
            guard let color = colors[key], seen.insert(key).inserted else { return nil }
            return (key, color)
        }
    }

    /// A step's data as its card lists them. While a lesson plays, only the quotes it marks on the
    /// question on this beat, in the question's words, so the card repeats exactly what is coloured there.
    func shownQuotes(step: Int) -> [(quote: String, color: Int)] {
        let verified = verifiedQuotes(step: step)
        guard let lessonRun else { return verified }
        return StatementQuotes.matching(verified, shown: lessonRun.questionQuotes, statement: statementText)
    }

    /// Marks `step` as under the pointer, or clears it when the pointer leaves that step.
    func hover(step: Int, _ inside: Bool) {
        if inside {
            hoveredStep = step
        } else if hoveredStep == step {
            hoveredStep = nil
        }
    }
}
