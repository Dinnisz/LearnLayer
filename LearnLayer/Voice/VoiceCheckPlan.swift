//
//  VoiceCheckPlan.swift
//  LearnLayer
//

import Foundation

/// What `-voiceCheck` sends, and which marks have already lit up. No speech
/// and no network: the launch mode only prints and draws what this decides.
enum VoiceCheckPlan {
    /// A formula the sample turn can point at when no question is open.
    static let sampleQuestion = "x = x0 + v0*t"
    static let samplePage = "The position of the car is x = x0 + v0*t."
    static let sampleSubject = "Physics"

    struct Context: Equatable {
        var transcript: String
        var questionText: String
        var pageText: String
        var subject: String?
        var knownNeedsStrong: Bool?
    }

    /// Which speaker `-voiceEngine` asks for. Missing or unknown stays automatic:
    /// OpenRouter when that key exists, otherwise the Mac.
    enum Engine: Equatable {
        case mac
        case openRouter
        case automatic
    }

    static func voiceEngine(arguments: [String]) -> Engine {
        guard let index = arguments.firstIndex(of: "-voiceEngine"), index + 1 < arguments.count else { return .automatic }
        switch arguments[index + 1].lowercased() {
        case "mac", "macos", "system":
            return .mac
        case "openrouter", "elevenlabs":
            return .openRouter
        default:
            return .automatic
        }
    }

    /// The argument after `-voiceCheck`. A following flag is not a transcript.
    static func transcript(arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "-voiceCheck"), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.hasPrefix("-") else { return nil }
        return value
    }

    /// `-voiceCheckDir`, or `VoiceCheck` inside the temporary directory.
    static func outputDirectory(arguments: [String], temporaryDirectory: String) -> String {
        if let index = arguments.firstIndex(of: "-voiceCheckDir"), index + 1 < arguments.count {
            let path = arguments[index + 1]
            if !path.isEmpty, !path.hasPrefix("-") { return path }
        }
        let root = temporaryDirectory.hasSuffix("/") ? String(temporaryDirectory.dropLast()) : temporaryDirectory
        return root + "/VoiceCheck"
    }

    /// The open question, or the sample when the page and the question are both empty.
    static func context(
        transcript: String,
        question: String,
        page: String,
        subject: String?,
        knownNeedsStrong: Bool?,
        useSampleIfEmpty: Bool
    ) -> Context {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let page = page.trimmingCharacters(in: .whitespacesAndNewlines)
        if useSampleIfEmpty, question.isEmpty, page.isEmpty {
            return Context(
                transcript: transcript,
                questionText: sampleQuestion,
                pageText: samplePage,
                subject: sampleSubject,
                knownNeedsStrong: true
            )
        }
        return Context(
            transcript: transcript,
            questionText: question,
            pageText: page,
            subject: subject,
            knownNeedsStrong: knownNeedsStrong
        )
    }

    /// Marks whose phrase has just been reached. Ones already reported stay out.
    static func newlyStarted(
        cues: [SpeechCue],
        spokenLength: Int,
        fraction: Double,
        duration: Double,
        throughUTF16: Int?,
        already: Set<Int>
    ) -> [Int] {
        SpeechSync.started(
            cues: cues, fraction: fraction, duration: duration, spokenLength: spokenLength, throughUTF16: throughUTF16
        )
        .filter { !already.contains($0) }
    }

    /// Mentions just reached, by where they start in the spoken text. A mark said
    /// twice is reported twice.
    static func newlyStartedCues(
        cues: [SpeechCue],
        spokenLength: Int,
        fraction: Double,
        duration: Double,
        throughUTF16: Int?,
        already: Set<Int>
    ) -> [SpeechCue] {
        SpeechSync.startedCues(
            cues: cues, fraction: fraction, duration: duration, spokenLength: spokenLength, throughUTF16: throughUTF16
        )
        .filter { !already.contains($0.startUTF16) }
        .sorted { $0.startUTF16 < $1.startUTF16 }
    }

    /// How the paid voice was timed: pauses found, and how many breaks were pinned to them.
    static func pausesLine(pauses: Int, anchors: Int, breaks: Int) -> String {
        "pauses \(pauses) anchored \(anchors) of \(breaks)"
    }

    /// The least gap, in points, between a ring's stroke and the other glyphs in a saved frame,
    /// then the ring's aspect, its margin inside, and how far the neighbours moved aside.
    /// `lift` is how far the symbol moved off a bar over or under it, down positive.
    /// `ringed` false is a glyph only tinted, because no ring fits clear of the other ink.
    /// A stroke over other ink has no gap: it "crosses". `nearest` is the part of the
    /// other ink closest to the ring, logged when the glyph is only tinted.
    static func ringLine(
        frame: String, symbol: String, gap: Double,
        aspect: Double? = nil, encloses: Bool? = nil, spread: PenRing.Spread? = nil, lift: Double = 0, ringed: Bool? = nil,
        nearest: String? = nil
    ) -> String {
        let crosses = gap <= -PenRing.lineWidth / 2 + 1e-6
        let shown = crosses ? "crosses" : gap.isFinite ? String(format: "%.2f", gap) : "none"
        var line = "ring \(frame) \(symbol) gap \(shown)"
        if ringed == false, let nearest { line += " at \(nearest)" }
        if let aspect { line += String(format: " aspect %.2f", aspect) }
        if let encloses { line += encloses ? " encloses" : " cuts" }
        if let spread { line += String(format: " spread %.2f/%.2f", spread.left, spread.right) }
        if lift != 0 { line += String(format: " lift %.2f", lift) }
        if ringed == false { line += " tint only" }
        return line
    }

    /// A ringed glyph that could not be measured on the typeset formula, so nothing is drawn on it.
    static func unmeasuredRingLine(frame: String, symbol: String, reason: String?) -> String {
        "ring \(frame) \(symbol) unmeasured, no ring: \(reason ?? "unknown")"
    }

    /// The engine that spoke. Paid speech includes the HTTP status and the character cost.
    /// The Mac fallback has neither.
    static func engineLine(engine: String, model: String?, voice: String, httpStatus: Int?, cost: Double?) -> String {
        var parts = ["speech", "engine", engine]
        if let model, !model.isEmpty {
            parts.append("model")
            parts.append(model)
        }
        parts.append("voice")
        parts.append(voice)
        if let httpStatus {
            parts.append("http")
            parts.append(String(httpStatus))
        }
        if let cost {
            parts.append("cost")
            parts.append(String(format: "%.6f", cost))
        }
        return parts.joined(separator: " ")
    }

    /// The model text before `[[n]]` is removed, and how many of those tokens it contained.
    static func rawSpokenLine(markers: Int, text: String) -> String {
        "markers \(markers)\nspoken raw: \(text)"
    }

    static func trailingSilenceLine(seconds: Double) -> String {
        String(format: "trailing silence %.3f", seconds)
    }

    /// File length the range log was fitted to, silence included.
    static func audioLine(seconds: Double) -> String {
        String(format: "audio %.3f", seconds)
    }

    /// Last range time, the end of the audible samples, and the file length.
    static func rangeEndLine(seconds: Double, audio: Double, trailingSilence: Double) -> String {
        let silence = trailingSilence.isFinite && trailingSilence > 0 ? trailingSilence : 0
        let audible = max(0, audio - silence)
        return String(format: "range end %.3f audible %.3f audio %.3f", seconds, audible, audio)
    }

    static func speechStartLine() -> String { "speech start" }

    static func speechEndLine(seconds: Double) -> String {
        String(format: "speech end %.3f", seconds)
    }

    static func rangeLine(location: Int, length: Int, seconds: Double) -> String {
        String(format: "range %d %d %.3f", location, length, seconds)
    }

    static func highlightLine(index: Int, term: String, seconds: Double) -> String {
        String(format: "highlight %d %@ %.3f", index, term, seconds)
    }

    /// What the log names. A missing term is not the placeholder word "mark".
    static func highlightLabel(term: String?, anchor: String?, index: Int) -> String {
        if let term, !term.isEmpty { return term }
        if let anchor, !anchor.isEmpty { return anchor }
        return "segment \(index)"
    }

    /// LaTeX to draw under a stroke. A formula command wins. A one-line equation
    /// in the question is used when the reply never wrote one.
    static func backdropLatex(question: String, formulas: [String]) -> String? {
        if let written = formulas.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return rendered(written)
        }
        return equation(in: question)
    }

    /// The formula on the voice-check card. A parsed formula wins, then an equation
    /// written as a mark, then one in the question or the spoken answer.
    /// `context` is the formula from the page or the question that holds the symbol
    /// the answer explains, used when the reply writes none.
    static func presentedFormula(
        drawing: [VoiceDrawingCommand], question: String, spoken: String, context: String? = nil
    ) -> String? {
        if let written = writtenFormula(drawing) { return written }
        if let found = equation(in: question) { return found }
        if let context = context?.trimmingCharacters(in: .whitespacesAndNewlines), !context.isEmpty { return context }
        return equation(in: spoken)
    }

    /// The formula the reply itself writes, as a formula mark or an equation term.
    static func writtenFormula(_ drawing: [VoiceDrawingCommand]) -> String? {
        var formulas: [String] = []
        for command in drawing {
            if case .formula(let latex) = command.kind {
                formulas.append(latex)
            } else if let term = command.term, let equation = equationLine(term) {
                formulas.append(equation)
            }
        }
        return backdropLatex(question: "", formulas: formulas)
    }

    /// The first equation in the question, then on the page, that holds one of
    /// `symbols`. Nil when none does.
    static func contextFormula(symbols: [String], question: String, page: String) -> String? {
        let symbols = symbols.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !symbols.isEmpty else { return nil }
        for text in [question, page] {
            for latex in writtenEquations(in: text) where symbols.contains(where: { FormulaTerms.atomIndex(for: $0, in: latex) != nil }) {
                return latex
            }
        }
        return nil
    }

    /// Equations in page or question text, as LaTeX, in order. PDF text keeps
    /// subscripts, superscripts and fractions as Unicode: "x(t) = x₀ + v₀t + ½at²"
    /// is `x(t) = x_{0} + v_{0} t + \frac{1}{2} a t^{2}`. A sentence that only
    /// contains "=" is not one.
    static func writtenEquations(in text: String) -> [String] {
        var found: [String] = []
        for line in text.components(separatedBy: .newlines) {
            guard let equals = line.firstIndex(of: "=") else { continue }
            let before = String(line[..<equals])
            guard let name = before.range(
                of: #"(?<![\p{L}\p{N}])[A-Za-zα-ωΑ-Ω][0-9₀-₉]*(\([A-Za-z]\))?\s*$"#, options: .regularExpression
            ) else { continue }
            let left = before[name].trimmingCharacters(in: .whitespaces)
            var right = String(line[line.index(after: equals)...])
            if let end = right.range(of: #"[,;:?!]|\.(\s|$)"#, options: .regularExpression) {
                right = String(right[..<end.lowerBound])
            }
            let tokens = right.split(whereSeparator: \.isWhitespace).map(String.init).prefix { token in
                !(token.count >= 3 && token.allSatisfy(\.isLetter) && !mathWords.contains(token.lowercased()))
            }
            guard !tokens.isEmpty else { continue }
            found.append(mathLatex(left + " = " + tokens.joined(separator: " ")))
        }
        return found
    }

    /// Unicode math as LaTeX, each single-letter factor apart so its glyph can be marked.
    private static func mathLatex(_ text: String) -> String {
        var out = ""
        let characters = Array(text)
        var index = 0
        func spaced() {
            if let last = out.last, last.isLetter || last.isNumber || last == "}" { out += " " }
        }
        while index < characters.count {
            let character = characters[index]
            if character.isLetter, character.isASCII {
                var end = index
                while end < characters.count, characters[end].isLetter, characters[end].isASCII { end += 1 }
                let run = String(characters[index..<end])
                spaced()
                out += mathWords.contains(run.lowercased()) ? "\\" + run + " " : run.map(String.init).joined(separator: " ")
                index = end
                continue
            }
            if subscripts[character] != nil || superscripts[character] != nil {
                let lowered = subscripts[character] != nil
                let map = lowered ? subscripts : superscripts
                var digits = ""
                while index < characters.count, let digit = map[characters[index]] {
                    digits.append(digit)
                    index += 1
                }
                out += (lowered ? "_{" : "^{") + digits + "}"
                continue
            }
            // SwiftMath skips a character it has no glyph for, so Δ and √ are written as commands.
            if let name = FormulaTerms.greekLetters[character] {
                spaced()
                out += "\\" + name + " "
                index += 1
                continue
            }
            if character == "√", let (inner, end) = radicand(characters, after: index) {
                spaced()
                out += "\\sqrt{" + mathLatex(inner) + "} "
                index = end
                continue
            }
            switch character {
            case "½": spaced(); out += "\\frac{1}{2} "
            case "¼": spaced(); out += "\\frac{1}{4} "
            case "¾": spaced(); out += "\\frac{3}{4} "
            case "⅓": spaced(); out += "\\frac{1}{3} "
            case "−", "–": out += "-"
            case "·", "×": out += " \\cdot "
            default: out.append(character)
            }
            index += 1
        }
        return out.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// What `√` at `index` covers: the inside of the brackets after it, or the run of
    /// letters and digits after it. Returns that text and where reading goes on.
    private static func radicand(_ characters: [Character], after index: Int) -> (String, Int)? {
        let start = index + 1
        guard start < characters.count else { return nil }
        if characters[start] == "(" {
            var depth = 0
            for end in start..<characters.count {
                if characters[end] == "(" { depth += 1 }
                if characters[end] == ")" { depth -= 1 }
                if depth == 0 { return (String(characters[(start + 1)..<end]), end + 1) }
            }
            return nil
        }
        var end = start
        while end < characters.count, characters[end].isLetter || characters[end].isNumber || superscripts[characters[end]] != nil {
            end += 1
        }
        return end > start ? (String(characters[start..<end]), end) : nil
    }

    private static let subscripts: [Character: Character] = Dictionary(uniqueKeysWithValues: zip("₀₁₂₃₄₅₆₇₈₉", "0123456789"))
    private static let superscripts: [Character: Character] = Dictionary(uniqueKeysWithValues: zip("⁰¹²³⁴⁵⁶⁷⁸⁹", "0123456789"))

    /// A short equation, including one line inside a longer question.
    /// A Portuguese sentence that merely mentions a formula is not one.
    static func equation(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let pieces = trimmed.split(whereSeparator: { $0.isNewline || ",;".contains($0) }).map(String.init)
        for piece in pieces {
            if let line = equationLine(piece) { return rendered(line) }
        }
        return nil
    }

    /// `F = ma` and `x = x0 + v0*t`. A sentence around the equals sign is not an equation.
    static func equationLine(_ line: String) -> String? {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard line.count >= 3, line.count < 120, line.contains("=") else { return nil }
        guard line.range(of: #"^[A-Za-z\\][A-Za-z0-9_^{}\\]*\s*=\s*[A-Za-z0-9_^{}\\.+\-*/()= ]+$"#, options: .regularExpression) != nil else {
            return nil
        }
        for token in line.split(whereSeparator: \.isWhitespace) {
            let word = token.filter(\.isLetter)
            if word.count >= 5, !token.contains(where: \.isNumber), !token.contains("\\") { return nil }
        }
        return line
    }

    /// An equation inside a sentence ("explica a fórmula F = ma"), without the words
    /// around it. Nil when there is none.
    static func inlineEquation(in text: String) -> String? {
        let pattern = #"[A-Za-z\\][A-Za-z0-9_^{}\\]*\s*=\s*[A-Za-z0-9_^{}\\.+\-*/()= ]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            var tokens = ns.substring(with: match.range).split(whereSeparator: \.isWhitespace).map(String.init)
            while let last = tokens.last, last.count >= 3, last.allSatisfy(\.isLetter), !mathWords.contains(last.lowercased()) {
                tokens.removeLast()
            }
            while !tokens.isEmpty {
                if let line = equationLine(tokens.joined(separator: " ")) { return rendered(line) }
                tokens.removeLast()
            }
        }
        return nil
    }

    private static let mathWords: Set<String> = ["sin", "cos", "tan", "exp", "log", "sqrt", "abs"]

    /// `formula <latex>`, or `formula none` when the canvas draws no formula.
    static func formulaLine(_ latex: String?) -> String {
        "formula " + (latex ?? "none")
    }

    /// `markers cued C of N`: how many `[[n]]` offsets start a cue.
    static func markersCuedLine(cues: [SpeechCue], markerOffsets: [Int]) -> String {
        let starts = Set(cues.map(\.startUTF16))
        let cued = markerOffsets.filter { starts.contains($0) }.count
        return "markers cued \(cued) of \(markerOffsets.count)"
    }

    private static func rendered(_ line: String) -> String {
        line.replacingOccurrences(of: "*", with: " ")
            .replacingOccurrences(of: "x0", with: "x_{0}")
            .replacingOccurrences(of: "v0", with: "v_{0}")
    }
}
