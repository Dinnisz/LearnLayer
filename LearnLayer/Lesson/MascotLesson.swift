//
//  MascotLesson.swift
//  LearnLayer
//

import CoreGraphics
import Foundation

/// What the mascot says and shows when the student taps «Explica-me» or asks a doubt in the
/// panel: a short script of beats. The model picks from a closed set of verbs and targets the app
/// can find on the question; the app plays the script and draws everything (CLAUDE.md: the
/// model never writes animation code).
nonisolated struct MascotLesson: Codable, Equatable, Sendable {
    var beats: [Beat]
    var summary: Summary?
    /// What the model chose to teach and the mistake it builds on: not spoken, kept for the log.
    var angle: String?
    var mistake: String?

    static let maximumBeats = 7
    static let maximumShowsPerBeat = 3

    /// One spoken unit (one or two short sentences) and what is shown while it is said.
    struct Beat: Codable, Equatable, Sendable {
        /// "explain", "wrong" (a common wrong reasoning, crossed out), "check" or "play" (numbers).
        var kind: String
        var say: String
        var show: [Show]
        var calc: Calc?
        var check: Check?

        init(kind: String = "explain", say: String, show: [Show] = [], calc: Calc? = nil, check: Check? = nil) {
            self.kind = kind
            self.say = say
            self.show = show
            self.calc = calc
            self.check = check
        }

        private enum CodingKeys: String, CodingKey { case kind, say, show, calc, check }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            kind = (try? container.decodeIfPresent(String.self, forKey: .kind)) ?? "explain"
            say = (try? container.decodeIfPresent(String.self, forKey: .say)) ?? ""
            show = (try? container.decodeIfPresent([Show].self, forKey: .show)) ?? []
            calc = try? container.decodeIfPresent(Calc.self, forKey: .calc)
            check = try? container.decodeIfPresent(Check.self, forKey: .check)
        }
    }

    /// One thing drawn on the question while its beat is said.
    struct Show: Codable, Equatable, Sendable {
        /// zoom, highlight, underline, circle, crossOut, point, arrow.
        var op: String
        /// Where: an option letter, words copied from the question, or a box on the picture.
        var option: String?
        var quote: String?
        /// A word printed inside the figure ("3 mA", "R2"), from the figure's own list of labels.
        var label: String?
        var box: Box?
        /// A label of a few words next to the mark (arrow, circle, point).
        var note: String?
        /// A line of the written solution on screen, by the number printed beside it (from 1).
        var step: Int?
        /// "statement": the box is on the group's statement picture (the circuit or graph above the part), not on the question.
        /// "graph": `point` is on the app's own plotted graph beside the question.
        var on: String?
        /// With `on: "graph"`: a point of the plotted graph in its own x and y, ringed where the graph draws it.
        var point: GraphPoint?
        /// With `op: "pitfall"`: the wrong move students typically make at `step`, and why it is wrong.
        var mistake: String?
        var why: String?
        /// With `on: "figure3d"`: how many of the 3D figure's parts are shown (its assembly), and the
        /// turn in degrees about the vertical; `label` names the part the beat is about.
        var assemble: Int?
        var yaw: Double?

        init(op: String, option: String? = nil, quote: String? = nil, label: String? = nil, box: Box? = nil, note: String? = nil, step: Int? = nil, on: String? = nil, point: GraphPoint? = nil, mistake: String? = nil, why: String? = nil) {
            self.mistake = mistake
            self.why = why
            self.on = on
            self.point = point
            self.op = op
            self.option = option
            self.quote = quote
            self.label = label
            self.box = box
            self.note = note
            self.step = step
        }

        static let operations: Set<String> = ["zoom", "highlight", "underline", "circle", "crossOut", "point", "arrow", "pitfall"]
    }

    /// A box as shares (0...1) of the picture the model was shown, from its top-left corner.
    struct Box: Codable, Equatable, Sendable {
        var x: Double
        var y: Double
        var w: Double
        var h: Double
    }

    /// A point of the plotted graph, in the graph's own x and y (not shares of a picture).
    struct GraphPoint: Codable, Equatable, Sendable {
        var x: Double
        var y: Double
    }

    /// A line of arithmetic shown on a small card, and the datum that flies into it.
    struct Calc: Codable, Equatable, Sendable {
        /// "6 ÷ 2 = 3 A": numbers the app can check.
        var line: String
        /// Words copied from the question whose chip flies into the card; nil for none.
        var fly: String?
    }

    /// A question with two answers the student taps halfway through.
    struct Check: Codable, Equatable, Sendable {
        var ask: String
        var options: [String]
        /// 0 or 1.
        var correct: Int
        /// Said after the right tap and after the wrong one.
        var right: String
        var wrong: String
    }

    /// The last sentence, with the words the idea turns on (underlined where they are written).
    struct Summary: Codable, Equatable, Sendable {
        var say: String
        var key: String?
    }

    // MARK: Decoding

    static func decode(from content: String) throws -> MascotLesson {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        let start = text.firstIndex(of: "{"), end = text.lastIndex(of: "}")
        guard let start, let end, start < end else { throw LessonFailure.unreadable }
        let data = Data(text[start...end].utf8)
        var lesson = try JSONDecoder().decode(MascotLesson.self, from: data)
        lesson.beats = lesson.beats.filter { !$0.say.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !lesson.beats.isEmpty else { throw LessonFailure.empty }
        return lesson
    }

    enum LessonFailure: Error { case unreadable, empty }

    private enum CodingKeys: String, CodingKey { case beats, summary, angle, mistake }

    init(beats: [Beat], summary: Summary? = nil) {
        self.beats = beats
        self.summary = summary
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        beats = (try? container.decodeIfPresent([Beat].self, forKey: .beats)) ?? []
        summary = try? container.decodeIfPresent(Summary.self, forKey: .summary)
        angle = try? container.decodeIfPresent(String.self, forKey: .angle)
        mistake = try? container.decodeIfPresent(String.self, forKey: .mistake)
    }

    // MARK: Guards

    /// The script the app is willing to play. It never trusts the model: unknown verbs go, so
    /// do arithmetic lines that are wrong, a check that is not a clean two-way question and beats that
    /// only say again what the written solution says.
    func sanitized(solutionTexts: [String] = [], withholding correctOption: String? = nil, hasOptions: Bool = true) -> MascotLesson {
        var kept: [Beat] = []
        var checks = 0
        var pitfalls = 0
        for beat in beats.prefix(Self.maximumBeats + 3).flatMap(Self.splittingLong) {
            if let beat = Self.cleaned(beat, withholding: correctOption, hasOptions: hasOptions, checks: &checks, pitfalls: &pitfalls) { kept.append(beat) }
        }
        // A beat that repeats the solution is dropped, but never so many that the lesson is hollow.
        if !solutionTexts.isEmpty {
            let fresh = kept.filter { !Self.repeats($0, solutionTexts: solutionTexts) }
            if fresh.count >= min(3, kept.count) { kept = fresh }
        }
        kept = Array(kept.prefix(Self.maximumBeats))
        // A check is only worth it after a few beats.
        if kept.count < Self.minimumBeatsForCheck {
            for index in kept.indices where kept[index].check != nil { kept[index] = Self.withoutCheck(kept[index]) }
        }
        return finished(kept)
    }

    /// This lesson's closing and notes around `beats`, the closing sentence cleaned.
    func finished(_ beats: [Beat]) -> MascotLesson {
        var lesson = MascotLesson(beats: beats, summary: summary)
        lesson.angle = angle
        lesson.mistake = mistake
        if var closing = lesson.summary {
            closing.say = closing.say.trimmingCharacters(in: .whitespacesAndNewlines)
            if closing.say.isEmpty { lesson.summary = nil } else {
                if let key = closing.key, !closing.say.localizedCaseInsensitiveContains(key) { closing.key = nil }
                lesson.summary = closing
            }
        }
        return lesson
    }

    /// The guards that need only the beat itself; nil when nothing in it can be played.
    /// `checks` counts the checks kept so far: only the first usable one stays; `pitfalls` the same for «Watch out» tags.
    static func cleaned(_ beat: Beat, withholding correctOption: String?, hasOptions: Bool, checks: inout Int, pitfalls: inout Int) -> Beat? {
        var beat = beat
        beat.say = spokenWithoutLatex(beat.say).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !beat.say.isEmpty else { return nil }
        // A question without options has none to talk about: a beat that does is the model making them up.
        if !hasOptions, speaksOfOptions(beat.say) { return nil }
        // A quote longer than six words is cut to its first six (still verbatim): a long one made a lens
        // wider than the stage, with its ends cut off.
        for index in beat.show.indices {
            guard let quote = beat.show[index].quote else { continue }
            let words = quote.split(separator: " ", omittingEmptySubsequences: true)
            if words.count > maximumQuoteWords { beat.show[index].quote = words.prefix(maximumQuoteWords).joined(separator: " ") }
        }
        // The right option is the student's to find: nothing in the lesson enlarges or marks it.
        beat.show = Array(beat.show.filter {
            Show.operations.contains($0.op) && $0.hasTarget && ($0.quote?.contains("\\") != true)
                && (correctOption == nil || $0.option?.uppercased() != correctOption)
        }.prefix(maximumShowsPerBeat))
        // A «Watch out» tag needs its step, the mistake and the reason, and a lesson has one at most.
        beat.show = beat.show.compactMap { show in
            guard show.op == "pitfall" else { return show }
            guard let pitfall = show.pitfall, pitfalls == 0 else { return nil }
            pitfalls += 1
            var kept = show
            (kept.mistake, kept.why) = (pitfall.mistake, pitfall.why)
            return kept
        }
        if let calc = beat.calc, !CalcCheck.isSound(calc.line) || hasInventedWords(calc.line) { beat.calc = nil }
        if let check = beat.check {
            let usable = check.options.count == 2 && (0...1).contains(check.correct)
                && !check.ask.isEmpty && !check.right.isEmpty && !check.wrong.isEmpty
            if usable && checks == 0 { checks += 1 } else { beat.check = nil }
        }
        if beat.check == nil, beat.kind == "check" { beat.kind = "explain" }
        return beat
    }

    /// The beat only says again what the written solution says. One that points at a line of the
    /// solution is meant to be about it, in its own words.
    static func repeats(_ beat: Beat, solutionTexts: [String]) -> Bool {
        !solutionTexts.isEmpty && !beat.show.contains { $0.step != nil }
            && RepeatGuard.overlap(of: beat.say, with: solutionTexts) >= RepeatGuard.limit
    }

    static func withoutCheck(_ beat: Beat) -> Beat {
        var beat = beat
        beat.check = nil
        if beat.kind == "check" { beat.kind = "explain" }
        return beat
    }

    /// A lesson shorter than this has no check.
    static let minimumBeatsForCheck = 5

    /// `sanitized`, for a lesson still arriving: each beat is let through as soon as the guards can
    /// tell it would be in the whole lesson, so the first one is played while the rest is written.
    /// A beat whose fate depends on the beats after it (one that repeats the solution, a check in a
    /// lesson that may stay short) waits, and the beats after it wait behind it.
    struct Stream {
        let solutionTexts: [String]
        let correctOption: String?
        let hasOptions: Bool
        private var taken = 0
        private var checks = 0
        private var pitfalls = 0
        private var fresh = 0
        private var emitted = 0
        private var waiting: [Beat] = []

        init(solutionTexts: [String] = [], withholding correctOption: String? = nil, hasOptions: Bool = true) {
            self.solutionTexts = solutionTexts
            self.correctOption = correctOption
            self.hasOptions = hasOptions
        }

        /// One more beat from the reply, as the model wrote it; returns the beats now ready to play.
        mutating func add(_ raw: Beat) -> [Beat] {
            guard taken < MascotLesson.maximumBeats + 3 else { return [] }
            taken += 1
            for piece in MascotLesson.splittingLong(raw) {
                guard let beat = MascotLesson.cleaned(piece, withholding: correctOption, hasOptions: hasOptions, checks: &checks, pitfalls: &pitfalls) else { continue }
                if !MascotLesson.repeats(beat, solutionTexts: solutionTexts) { fresh += 1 }
                waiting.append(beat)
            }
            return drain(ended: false)
        }

        /// The reply is over: every beat still waiting is decided.
        mutating func finish() -> [Beat] { drain(ended: true) }

        private mutating func drain(ended: Bool) -> [Beat] {
            var ready: [Beat] = []
            while var beat = waiting.first {
                guard emitted < MascotLesson.maximumBeats else { waiting.removeAll(); break }
                if MascotLesson.repeats(beat, solutionTexts: solutionTexts) {
                    // Three fresh beats make a lesson: from then on a repeat is dropped. Fewer, and only the end can tell.
                    if fresh >= 3 { waiting.removeFirst(); continue }
                    guard ended else { break }
                }
                if beat.check != nil {
                    let kept = waiting.filter { !MascotLesson.repeats($0, solutionTexts: solutionTexts) || (ended && fresh < 3) }.count
                    if min(MascotLesson.maximumBeats, emitted + kept) < MascotLesson.minimumBeatsForCheck {
                        guard ended else { break }
                        beat = MascotLesson.withoutCheck(beat)
                    }
                }
                waiting.removeFirst()
                ready.append(beat)
                emitted += 1
            }
            return ready
        }
    }

    /// A beat of more than `longBeatWords` words is said in two: its marks, then the rest, so the
    /// picture changes as often as the voice moves on. The calculation and the check stay with the last part.
    static let longBeatWords = 30

    /// The voice must never read a backslash: "A\\bar{B}" is said "A B negado", any other command is dropped.
    static func spokenWithoutLatex(_ text: String) -> String {
        guard text.contains("\\") else { return text }
        var spoken = text.replacingOccurrences(of: #"\\(?:bar|overline|neg)\{([^}]*)\}"#, with: " $1 negado ", options: .regularExpression)
        spoken = spoken.replacingOccurrences(of: #"\\[A-Za-z]+"#, with: " ", options: .regularExpression)
        spoken = spoken.replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
        return spoken.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+([,.;:?!])"#, with: "$1", options: .regularExpression)
    }

    static func speaksOfOptions(_ text: String) -> Bool {
        text.range(of: #"\bop[çc][ãõa][oe]s?\b|\boptions?\b"#, options: [.regularExpression, .caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// A calculation line is numbers and short units ("kΩ", "m/s"); a word like "átomos por grama" is the model inventing a unit.
    static func hasInventedWords(_ line: String) -> Bool {
        line.split(whereSeparator: { !$0.isLetter }).contains { $0.count > 4 }
    }

    /// Fewer beats than this is a hollow reply; the provider asks again once.
    static let minimumBeats = 3
    static let maximumQuoteWords = 6

    static func splittingLong(_ beat: Beat) -> [Beat] {
        let words = beat.say.split(whereSeparator: \.isWhitespace).count
        guard words > longBeatWords else { return [beat] }
        var sentences: [String] = []
        beat.say.enumerateSubstrings(in: beat.say.startIndex..., options: .bySentences) { text, _, _, _ in
            if let text { sentences.append(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        guard sentences.count >= 2 else { return [beat] }
        var count = 0, cut = sentences.count - 1
        for (index, sentence) in sentences.enumerated() {
            count += sentence.split(whereSeparator: \.isWhitespace).count
            if count * 2 >= words { cut = min(index + 1, sentences.count - 1); break }
        }
        let first = sentences[..<cut].joined(separator: " "), rest = sentences[cut...].joined(separator: " ")
        guard !first.isEmpty, !rest.isEmpty else { return [beat] }
        return [
            Beat(kind: beat.kind == "check" ? "explain" : beat.kind, say: first, show: beat.show),
            Beat(kind: beat.kind, say: rest, show: [], calc: beat.calc, check: beat.check),
        ]
    }

    /// Everything said aloud, in order: the beats, then the closing sentence.
    var spokenUnits: [String] {
        beats.map(\.say) + (summary.map { [$0.say] } ?? [])
    }
}

extension MascotLesson.Show {
    var hasTarget: Bool {
        if isOnFigure3D { return true }
        if let option, !option.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        if let quote, !quote.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        if let label, !label.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        return box != nil || (step ?? 0) > 0 || isOnGraph
    }

    /// Shown on the app's 3D figure beside the solution (a circuit or a solid), not on the question.
    var isOnFigure3D: Bool { on == "figure3d" }

    /// Points at a line of the written solution, not at a place on the question.
    var isOnStatement: Bool { on == "statement" && box != nil }

    /// Points at a point of the app's plotted graph, by the graph's own x and y.
    var isOnGraph: Bool {
        guard on == "graph", let point else { return false }
        return point.x.isFinite && point.y.isFinite
    }

    /// A «Watch out» tag: the step (from 0) it hangs on, the mistake and why, cleaned; nil when one is missing.
    var pitfall: LessonPitfall? {
        guard op == "pitfall", let step, step > 0 else { return nil }
        let mistake = MascotLesson.spokenWithoutLatex(mistake ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let why = MascotLesson.spokenWithoutLatex(why ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !mistake.isEmpty, !why.isEmpty else { return nil }
        return LessonPitfall(step: step - 1, mistake: mistake, why: why)
    }

    var isStepOnly: Bool {
        (step ?? 0) > 0 && option == nil && (quote ?? "").isEmpty && (label ?? "").isEmpty && box == nil && !isOnGraph
    }
}

/// A common mistake, tagged «Watch out» on the step of the written solution where students make it.
nonisolated struct LessonPitfall: Equatable, Sendable {
    /// The line of the written solution, from 0.
    var step: Int
    var mistake: String
    var why: String
}

/// How much of a spoken line is only the written solution said again.
nonisolated enum RepeatGuard {
    /// Share of a line's content words found in one solution text, from which it counts as a repeat.
    static let limit = 0.7

    private static let filler: Set<String> = [
        "the", "a", "an", "of", "to", "is", "and", "in", "it", "we", "that", "this", "so", "o", "a", "os", "as", "de", "da", "do",
        "e", "que", "um", "uma", "em", "no", "na", "se", "por", "para", "com", "é", "são", "ao", "dos", "das", "nos", "nas",
    ]

    static func words(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count > 1 && !filler.contains($0) }
    }

    /// The largest share (0...1) of `line`'s content words that one of `texts` also holds.
    static func overlap(of line: String, with texts: [String]) -> Double {
        let mine = Set(words(line))
        guard mine.count >= 4 else { return 0 }
        var best = 0.0
        for text in texts {
            let theirs = Set(words(text))
            guard !theirs.isEmpty else { continue }
            best = max(best, Double(mine.intersection(theirs).count) / Double(mine.count))
        }
        return best
    }
}

/// "6 ÷ 2 = 3 A": a line of plain arithmetic is evaluated; if it does not add up it is not shown.
/// A line with letters on the left of "=" ("v = 6 ÷ 2") is read on its right-hand side only.
nonisolated enum CalcCheck {
    static func isSound(_ line: String) -> Bool {
        let parts = line.components(separatedBy: "=")
        guard parts.count >= 2 else { return true }
        // Every "= value" after an expression made of numbers must equal that expression.
        var values: [Double] = []
        for part in parts {
            guard let value = evaluate(part) else { continue }
            values.append(value)
        }
        guard values.count >= 2 else { return true }
        let first = values[0]
        return values.dropFirst().allSatisfy { abs($0 - first) <= max(1e-6, abs(first) * 0.005) }
    }

    /// The number a piece of text is worth, when all it holds is numbers, brackets and + − × ÷ ·,
    /// with an optional trailing unit; nil when it is not plain arithmetic.
    static func evaluate(_ text: String) -> Double? {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "·", with: "*")
            .replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: ",", with: ".")
        // A trailing unit: letters, Ω, °, % after the last digit or bracket.
        if let regex = try? NSRegularExpression(pattern: #"^(.*[\d\)])\s*[A-Za-zΩµμ°%/²³\s]*$"#),
           let match = regex.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
           let range = Range(match.range(at: 1), in: cleaned) {
            cleaned = String(cleaned[range])
        }
        guard !cleaned.isEmpty, cleaned.allSatisfy({ "0123456789.+-*/() ".contains($0) }),
              cleaned.contains(where: \.isNumber) else { return nil }
        var parser = Parser(Array(cleaned.filter { $0 != " " }))
        guard let value = parser.expression(), parser.atEnd, value.isFinite else { return nil }
        return value
    }

    private struct Parser {
        let characters: [Character]
        var index = 0
        init(_ characters: [Character]) { self.characters = characters }
        var atEnd: Bool { index >= characters.count }

        mutating func expression() -> Double? {
            guard var value = term() else { return nil }
            while index < characters.count, characters[index] == "+" || characters[index] == "-" {
                let op = characters[index]
                index += 1
                guard let next = term() else { return nil }
                value = op == "+" ? value + next : value - next
            }
            return value
        }

        mutating func term() -> Double? {
            guard var value = factor() else { return nil }
            while index < characters.count, characters[index] == "*" || characters[index] == "/" {
                let op = characters[index]
                index += 1
                guard let next = factor() else { return nil }
                if op == "/" { guard next != 0 else { return nil }; value /= next } else { value *= next }
            }
            return value
        }

        mutating func factor() -> Double? {
            guard index < characters.count else { return nil }
            if characters[index] == "-" { index += 1; return factor().map { -$0 } }
            if characters[index] == "(" {
                index += 1
                guard let value = expression(), index < characters.count, characters[index] == ")" else { return nil }
                index += 1
                return value
            }
            let start = index
            while index < characters.count, characters[index].isNumber || characters[index] == "." { index += 1 }
            return Double(String(characters[start..<index]))
        }
    }
}
