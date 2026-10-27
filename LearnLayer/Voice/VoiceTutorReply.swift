//
//  VoiceTutorReply.swift
//  LearnLayer
//

import Foundation

/// What the tutor says, and the marks drawn while it is said.
struct VoiceTutorReply: Equatable {
    /// What is spoken. Marker tokens have been removed.
    var spoken: String
    var drawing: [VoiceDrawingCommand]
    /// The model's `spoken` string, markers included.
    var modelSpoken: String = ""
    /// How many `[[n]]` tokens were in `modelSpoken` after Markdown cleanup.
    var markerCount: Int = 0
    /// Where each `[[n]]` stood in `spoken`. Every one of them has a cue.
    var markerOffsets: [Int] = []
    /// The formula on the page or in the question that holds the symbol explained,
    /// drawn when the reply writes no formula of its own.
    var contextFormula: String?
    /// The few words the model chose to start this answer with ("Boa pergunta."), or nil
    /// when it gave none. `speakingTheOpening()` puts them in front of `spoken`, so they
    /// are said in the same utterance, by the same voice, as the rest.
    var opening: String? = nil

    /// The formula the marks are drawn on, with `question` as the open question.
    func presentedFormula(question: String) -> String? {
        VoiceCheckPlan.presentedFormula(drawing: drawing, question: question, spoken: spoken, context: contextFormula)
    }

    /// Keeps the formula that holds the explained symbol when the reply writes none:
    /// "o que significa a letra a" draws x(t) = x₀ + v₀t + ½at² from the page.
    func holdingTheSymbol(question: String, page: String) -> VoiceTutorReply {
        guard VoiceCheckPlan.writtenFormula(drawing) == nil else { return self }
        var symbols: [String] = []
        for command in drawing {
            let mentioned = command.mentioned.flatMap { SpeechSync.isArticle($0) && $0.lowercased() != "a" ? nil : $0 }
            var names = [command.term, mentioned]
            if case .arrow(let from, let to) = command.kind { names += [from, to] }
            for name in names.compactMap({ $0 }) where !symbols.contains(name) { symbols.append(name) }
        }
        var copy = self
        copy.contextFormula = VoiceCheckPlan.contextFormula(symbols: symbols, question: question, page: page)
        return copy
    }

    /// How many marks are on screen at `fraction` of the utterance (0...1).
    /// The first mark is there as speech starts; the rest arrive in order.
    static func revealedCount(commandCount: Int, fraction: Double) -> Int {
        guard commandCount > 0 else { return 0 }
        let clamped = min(max(fraction, 0), 1)
        let step = 1 / Double(commandCount)
        return min(commandCount, Int(clamped / step) + 1)
    }

    /// The JSON object in a model reply. A fence or a sentence around it is ignored.
    /// Commands that are not one of the five marks are dropped, so one bad item
    /// does not throw away the spoken line.
    static func decode(from content: String) throws -> VoiceTutorReply {
        guard let start = content.firstIndex(of: "{") else { throw VoiceTutorDecodeError.unreadable }
        // A reply cut off at the token limit has no closing brace, or an unfinished array: close it.
        var candidates: [String] = []
        if let end = content.lastIndex(of: "}"), start <= end { candidates.append(String(content[start...end])) }
        if let closed = PartialJSON.repaired(String(content[start...])) { candidates.append(closed) }
        guard let object = candidates.lazy
            .compactMap({ $0.data(using: .utf8) })
            .compactMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
            .first
        else { throw VoiceTutorDecodeError.unreadable }
        guard let spoken = object["spoken"] as? String else { throw VoiceTutorDecodeError.unreadable }
        let markerCount = SpeechMarkers.extract(spoken).count
        let marked = SpeechMarkers.extract(SpokenText.sanitize(spoken))
        guard !marked.spoken.isEmpty else { throw VoiceTutorDecodeError.emptySpoken }
        let raw = object["drawing"] as? [Any] ?? []
        var drawing: [VoiceDrawingCommand] = []
        var position: [Int: Int] = [:]
        for (index, item) in raw.enumerated() {
            guard let command = VoiceDrawingCommand(json: item) else { continue }
            position[index] = drawing.count
            drawing.append(command.repaired(in: marked.spoken))
        }
        let markers = Self.markers(marked.mentions, position: position, drawing: &drawing, spoken: marked.spoken)
        for (index, offsets) in markers {
            guard let at = offsets.first else { continue }
            drawing[index].mentionUTF16 = at
            drawing[index].mentioned = SpeechSync.word(at: at, in: marked.spoken)
        }
        var symbols: [Int: [String]] = [:]
        for (index, command) in drawing.enumerated() where command.mentionUTF16 != nil {
            let mentioned = command.mentioned.flatMap { word in
                SpeechSync.isArticle(word) && word.lowercased() != "a" ? nil : word
            }
            for word in [mentioned, command.term].compactMap({ $0 }) where symbols[index]?.contains(word) != true {
                symbols[index, default: []].append(word)
            }
        }
        let repeats = SpeechMarkers.repeats(symbols: symbols, mentions: markers, in: marked.spoken)
        for index in drawing.indices {
            guard let at = drawing[index].mentionUTF16 else { continue }
            let said = (markers[index] ?? [at]) + (repeats[index] ?? [])
            drawing[index].mentionsUTF16 = Array(Set(said)).sorted()
        }
        return VoiceTutorReply(
            spoken: marked.spoken, drawing: drawing, modelSpoken: spoken, markerCount: markerCount,
            markerOffsets: Array(Set(marked.mentions.values.joined())).sorted(),
            opening: Self.opening(object["opening"], before: marked.spoken)
        )
    }

    /// Longer than this is not an opening but part of the answer, and is left out.
    static let openingLimit = 160

    /// The model's `opening`, cleaned like `spoken`. Nil when it is missing, null, empty,
    /// too long, or already the first words of `spoken`, so nothing is said twice.
    static func opening(_ value: Any?, before spoken: String) -> String? {
        guard let raw = value as? String else { return nil }
        let text = SpeechMarkers.extract(SpokenText.sanitize(raw)).spoken
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.contains(where: \.isLetter), text.count <= openingLimit else { return nil }
        let fold = { (value: String) in
            value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
                .filter { $0.isLetter || $0.isNumber || $0 == " " }
        }
        let start = fold(text).trimmingCharacters(in: .whitespaces)
        if !start.isEmpty, fold(spoken).hasPrefix(start) { return nil }
        return text
    }

    /// The opening said first, as part of `spoken`: one text, so the same voice and the
    /// same speech path say it. Every offset and sentence index moves past it, so the
    /// marks still light on their words. Unchanged when there is no opening.
    func speakingTheOpening() -> VoiceTutorReply {
        guard let opening, !opening.isEmpty else { return self }
        let ends = opening.last.map { ".!?…:;,".contains($0) } ?? false
        let lead = (ends ? opening : opening + ".") + " "
        let shift = (lead as NSString).length
        var copy = self
        copy.opening = nil
        copy.spoken = lead + spoken
        copy.modelSpoken = modelSpoken.isEmpty ? "" : lead + modelSpoken
        copy.markerOffsets = markerOffsets.map { $0 + shift }
        let sentences = max(0, SpeechSync.segmentRanges(in: copy.spoken).count - SpeechSync.segmentRanges(in: spoken).count)
        copy.drawing = drawing.map { command in
            var command = command
            command.mentionUTF16 = command.mentionUTF16.map { $0 + shift }
            command.mentionsUTF16 = command.mentionsUTF16.map { $0 + shift }
            command.segment = command.segment.map { $0 + sentences }
            return command
        }
        return copy
    }

    /// When the student asked about a formula, the first time the answer says
    /// "fórmula" ("formula", "equação", "equation") underlines that formula, even if
    /// the model put no marker there. A formula mark without a marker is moved to
    /// that word; otherwise one is added. Unchanged when a marker already underlines it.
    func namingTheFormula(asked: String) -> VoiceTutorReply {
        let latex = presentedFormula(question: asked) ?? VoiceCheckPlan.inlineEquation(in: asked)
        guard let latex, Self.formulaWord(in: asked) != nil || VoiceCheckPlan.inlineEquation(in: asked) != nil,
              let at = Self.formulaWord(in: spoken) else { return self }
        let underlined = drawing.contains { command in
            guard command.mentionUTF16 != nil, let target = VoiceCanvasPlan.target(of: command, presented: latex) else { return false }
            return SpeechMarkLayout.strokes(for: command, latex: target, text: spoken).contains {
                $0.onFormula && $0.kind == .underline && $0.atoms.isEmpty
            }
        }
        guard !underlined else { return self }
        var copy = self
        var index = drawing.indices.first { index in
            guard case .formula = drawing[index].kind else { return false }
            return drawing[index].mentionUTF16 == nil
        }
        if index == nil {
            copy.drawing.append(.formula(latex: latex))
            index = copy.drawing.count - 1
        }
        guard let index else { return self }
        copy.drawing[index].mentionUTF16 = at
        copy.drawing[index].mentioned = SpeechSync.word(at: at, in: spoken)
        copy.drawing[index].mentionsUTF16 = [at]
        return copy
    }

    /// A mark without a `[[n]]` is never lit (see `schedule`), so it would silently never appear.
    /// Dropped here, except a formula, which the app draws and underlines on its own.
    func droppingUnlitMarks() -> VoiceTutorReply {
        var copy = self
        copy.drawing = drawing.filter { command in
            if case .formula = command.kind { return true }
            return command.mentionUTF16 != nil
        }
        return copy
    }

    /// Where a word for "formula" first starts, in any of the tutor's languages.
    static func formulaWord(in text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: #"\p{L}+"#) else { return nil }
        let ns = text as NSString
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let word = ns.substring(with: match.range).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            if formulaWords.contains(word) { return match.range.location }
        }
        return nil
    }

    private static let formulaWords: Set<String> = [
        "formula", "formulas", "formulae", "equacao", "equacoes", "equation", "equations", "ecuacion", "ecuaciones",
    ]

    /// Each `[[n]]` offset, keyed by the drawing item it lights. `n` is the item's index
    /// in the model's list, so an item that could not be read does not shift the
    /// rest. A marker with no item joins the item for the symbol it stands on, or,
    /// when there is none, becomes a highlight of that word, so every marker lights.
    private static func markers(
        _ mentions: [Int: [Int]], position: [Int: Int], drawing: inout [VoiceDrawingCommand], spoken: String
    ) -> [Int: [Int]] {
        var markers: [Int: [Int]] = [:]
        var orphans: [Int] = []
        for (item, offsets) in mentions {
            if let index = position[item] {
                markers[index, default: []] += offsets
            } else {
                orphans += offsets
            }
        }
        for at in orphans.sorted() {
            guard let word = markedSymbol(at: at, in: spoken) else { continue }
            let owner = drawing.indices.first { index in
                guard let term = drawing[index].term else { return false }
                return term == word || (term.count > 1 && term.compare(word, options: .caseInsensitive) == .orderedSame)
            }
            if let owner {
                markers[owner, default: []].append(at)
            } else {
                markers[drawing.count] = [at]
                drawing.append(.highlight(term: word))
            }
        }
        return markers.mapValues { Array(Set($0)).sorted() }
    }

    /// The word a marker stands on, or the word after it when that is an article
    /// other than "a" ("o a" is the symbol a).
    private static func markedSymbol(at offset: Int, in spoken: String) -> String? {
        guard let word = SpeechSync.word(at: offset, in: spoken) else { return nil }
        guard SpeechSync.isArticle(word), word.lowercased() != "a" else { return word }
        let range = SpeechSync.mentionRange(at: offset, in: spoken)
        let rest = (spoken as NSString).substring(with: range)
            .dropFirst(word.count)
            .trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? word : rest
    }
}

extension VoiceTutorReply {
    /// A reply too short to be an answer, such as "x" left when the model wrote its
    /// line in LaTeX. It is never spoken.
    var isDegenerate: Bool {
        Self.isDegenerate(spoken)
    }

    static func isDegenerate(_ spoken: String) -> Bool {
        let words = spoken.split { !$0.isLetter && !$0.isNumber }.filter { $0.contains(where: \.isLetter) }
        let letters = spoken.filter(\.isLetter).count
        return words.count < 3 || letters < 10
    }

    /// Asks up to `attempts` times until the reply decodes to a real answer.
    /// `request` gets the attempt number, from 0, and returns the model's content.
    /// Appends a continuation segment from a later model call.
    func merged(with next: VoiceTutorReply) -> VoiceTutorReply {
        var copy = self
        if !next.spoken.isEmpty {
            let gap = copy.spoken.isEmpty || copy.spoken.hasSuffix(" ") ? "" : " "
            copy.spoken += gap + next.spoken
            let modelGap = copy.modelSpoken.isEmpty || copy.modelSpoken.hasSuffix(" ") ? "" : " "
            copy.modelSpoken += modelGap + next.modelSpoken
        }
        copy.drawing.append(contentsOf: next.drawing)
        return copy
    }

    static func fetch(attempts: Int = 2, _ request: (Int) async throws -> String) async throws -> VoiceTutorReply {
        var lastError: Error = VoiceTutorDecodeError.unreadable
        for attempt in 0..<max(attempts, 1) {
            let content = try await request(attempt)
            do {
                let reply = try decode(from: content)
                guard !reply.isDegenerate else { throw VoiceTutorDecodeError.degenerate(reply.spoken) }
                return reply
            } catch let error as VoiceTutorDecodeError {
                lastError = error
            }
        }
        throw lastError
    }
}

enum VoiceTutorDecodeError: Error, Equatable {
    case unreadable
    case emptySpoken
    case degenerate(String)
}

/// A mark the app already knows how to draw, tied to the phrase that mentions it.
struct VoiceDrawingCommand: Equatable {
    var kind: Kind
    /// Sentence index in `spoken`, from 0. Nil when `anchor` names the phrase instead.
    var segment: Int?
    /// A word or phrase copied from `spoken`. The mark lights up when it is said.
    var anchor: String?
    /// An x value on a plot, when the mark is a point on the curve.
    var point: Double?
    /// A very short annotation written next to that point, on a plot.
    var label: String?
    /// UTF-16 offset of the word `[[n]]` stood in front of, in the text that is spoken.
    var mentionUTF16: Int?
    /// That word, so a marker on "aceleração" or on "a" can choose the glyph.
    var mentioned: String?
    /// Every place the item is said: each `[[n]]`, and a marked glyph said again later.
    var mentionsUTF16: [Int] = []

    enum Kind: Equatable {
        case highlight(term: String)
        case circle(term: String)
        case arrow(from: String, to: String)
        case formula(latex: String)
        /// `expression` is ASCII the plotter can read, with one `variable`.
        case plot(expression: String, variable: String, xMin: Double, xMax: Double)
    }

    init(kind: Kind, segment: Int? = nil, anchor: String? = nil, point: Double? = nil, mentionUTF16: Int? = nil) {
        self.kind = kind
        self.segment = segment
        self.anchor = anchor
        self.point = point
        self.mentionUTF16 = mentionUTF16
        self.mentioned = nil
    }

    /// Keeps an anchor only when that word or phrase is actually in `spoken`.
    /// A placeholder such as "mark" is dropped. When the term itself is spoken, that word replaces the anchor.
    func repaired(in spoken: String) -> VoiceDrawingCommand {
        guard let anchor else { return self }
        if SpeechSync.wordRange(of: anchor, in: spoken) != nil { return self }
        var copy = self
        if let term, SpeechSync.wordRange(of: term, in: spoken) != nil {
            copy.anchor = term
        } else {
            copy.anchor = nil
        }
        return copy
    }

    /// What `SpeechSync.schedule` times this mark from.
    var cueMark: (segment: Int?, anchor: String?, term: String?, mentions: [Int]) {
        let said = mentionsUTF16.isEmpty ? (mentionUTF16.map { [$0] } ?? []) : mentionsUTF16
        return (segment: segment, anchor: anchor, term: term, mentions: said)
    }

    /// The symbol or the PDF word this mark points at, when it has one.
    var term: String? {
        switch kind {
        case .highlight(let term), .circle(let term): return term
        default: return nil
        }
    }

    static func highlight(term: String, segment: Int? = nil, anchor: String? = nil) -> Self {
        Self(kind: .highlight(term: term), segment: segment, anchor: anchor, point: nil)
    }

    static func circle(term: String, segment: Int? = nil, anchor: String? = nil) -> Self {
        Self(kind: .circle(term: term), segment: segment, anchor: anchor, point: nil)
    }

    static func arrow(from: String, to: String, segment: Int? = nil, anchor: String? = nil) -> Self {
        Self(kind: .arrow(from: from, to: to), segment: segment, anchor: anchor, point: nil)
    }

    static func formula(latex: String, segment: Int? = nil, anchor: String? = nil) -> Self {
        Self(kind: .formula(latex: latex), segment: segment, anchor: anchor, point: nil)
    }

    static func plot(
        expression: String, variable: String, xMin: Double, xMax: Double, segment: Int? = nil, anchor: String? = nil, point: Double? = nil
    ) -> Self {
        Self(kind: .plot(expression: expression, variable: variable, xMin: xMin, xMax: xMax), segment: segment, anchor: anchor, point: point)
    }

    /// `op`, `type`, or `kind`. Unknown names and empty targets are nil.
    init?(json: Any) {
        guard let object = json as? [String: Any] else { return nil }
        let name = Self.operation(Self.string(object["op"]) ?? Self.string(object["type"]) ?? Self.string(object["kind"]) ?? "")
        let segment = Self.int(object["segment"])
        let anchor = Self.string(object["anchor"])
        let point = Self.number(object["point"])
        switch name {
        case "highlight", "underline", "destaque", "sublinhar":
            guard let term = Self.string(object["term"]) else { return nil }
            self = .highlight(term: term, segment: segment, anchor: anchor)
        case "circle", "circulo":
            guard let term = Self.string(object["term"]) else { return nil }
            self = .circle(term: term, segment: segment, anchor: anchor)
        case "arrow", "seta":
            guard let from = Self.string(object["from"]) ?? Self.string(object["de"]),
                  let to = Self.string(object["to"]) ?? Self.string(object["para"]) else { return nil }
            self = .arrow(from: from, to: to, segment: segment, anchor: anchor)
        case "formula", "equacao", "equation", "write":
            guard let latex = Self.formulaText(object) else { return nil }
            self = .formula(latex: latex, segment: segment, anchor: anchor)
        case "plot", "graph", "function":
            guard let expression = Self.string(object["expression"]) else { return nil }
            let variable = Self.string(object["variable"]) ?? "x"
            let xMin = Self.number(object["xMin"]) ?? -5
            let xMax = Self.number(object["xMax"]) ?? 5
            guard xMin.isFinite, xMax.isFinite, xMax > xMin else { return nil }
            self = .plot(expression: expression, variable: variable, xMin: xMin, xMax: xMax, segment: segment, anchor: anchor, point: point)
            // Only a mark on the curve can carry a note.
            if point != nil, let label = Self.string(object["label"]) { self.label = String(label.prefix(40)) }
        default:
            return nil
        }
    }

    /// `fórmula` and `equação` are the same ops as `formula`. The field name may be either.
    private static func operation(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .replacingOccurrences(of: " ", with: "")
    }

    /// LaTeX from `latex`, or from a Portuguese field, or from a term that is itself the equation.
    private static func formulaText(_ object: [String: Any]) -> String? {
        for (key, value) in object {
            let folded = key.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            guard ["latex", "formula", "equacao", "equation"].contains(folded), let text = string(value) else { continue }
            return text
        }
        return string(object["term"]).flatMap(VoiceCheckPlan.equationLine)
    }

    private static func string(_ value: Any?) -> String? {
        guard let raw = value as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func int(_ value: Any?) -> Int? {
        if let value = value as? Int { return value >= 0 ? value : nil }
        if let value = value as? Double, value.isFinite, value >= 0 { return Int(value) }
        if let value = value as? NSNumber, value.doubleValue.isFinite, value.doubleValue >= 0 { return value.intValue }
        return nil
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue }
        if let text = value as? String { return Double(text.replacingOccurrences(of: ",", with: ".")) }
        return nil
    }
}

extension SpeechSync {
    /// The cues of a reply's marks: only where the speech marks one with `[[n]]`. A
    /// mark without a marker is never lit by its segment, anchor or term, so an
    /// opening sentence lights nothing. Cue indices stay positions in `drawing`.
    static func schedule(spoken: String, drawing: [VoiceDrawingCommand], alignment: SpeechAlignment?) -> [SpeechCue] {
        let marked = drawing.indices.filter { !drawing[$0].cueMark.mentions.isEmpty }
        let cues = schedule(spoken: spoken, marks: marked.map { drawing[$0].cueMark }, alignment: alignment)
        return cues.map { cue in
            var cue = cue
            cue.index = marked[cue.index]
            return cue
        }
    }
}
