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
        let words = quote.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty, !statement.isEmpty else { return [] }
        let pattern = words.map { symbolTolerant(String($0)) }.joined(separator: #"\s+"#)
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = statement as NSString
        return regex.matches(in: statement, range: NSRange(location: 0, length: ns.length)).map(\.range).filter { range in
            isBoundary(before: range.location, in: ns) && isBoundary(after: NSMaxRange(range), in: ns)
        }
    }

    /// A word as a pattern. Circuit sheets set their ohm and micro signs in the Symbol font, so the PDF's
    /// text reads "1 kW" for "1 kΩ" and "100 F" for "100 µF": the signs match what the font gives out.
    private static func symbolTolerant(_ word: String) -> String {
        word.map { character -> String in
            switch character {
            case "Ω", "Ω": "[ΩΩW]"
            case "µ", "μ": "[µμ]?"
            default:
                if let italic = mathItalic(character) { "[\(character)\\x{\(String(italic.value, radix: 16))}]" }
                else { NSRegularExpression.escapedPattern(for: String(character)) }
            }
        }.joined()
    }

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

    /// Marks `step` as under the pointer, or clears it when the pointer leaves that step.
    func hover(step: Int, _ inside: Bool) {
        if inside {
            hoveredStep = step
        } else if hoveredStep == step {
            hoveredStep = nil
        }
    }
}
