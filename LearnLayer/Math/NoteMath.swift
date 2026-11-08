//
//  NoteMath.swift
//  LearnLayer
//

import Foundation

/// A step note is a sentence with maths inside it ("e³⁻ˣ > 1", "f' < 0 em
/// ]−∞, 0["). The maths is split out so it can be typeset; the words stay text.
///
/// The note is read as tokens and each formula as an expression: operands
/// (numbers, letters, f(x), intervals, sen θ) joined by operators and
/// relations. A stretch is maths only when it shows it: an operator, a
/// relation, a script, a call, an interval or a lone letter. "3" or "(B)"
/// alone stay words, and a word never ends up inside a formula.
enum NoteMath {
    struct Piece: Equatable {
        var isMath: Bool
        var text: String
        /// Already LaTeX (it was marked with "$"), so it is typeset as written.
        var isLatex = false
    }

    static func pieces(_ note: String) -> [Piece] {
        guard let segments = delimited(note) else { return scannedPieces(setDifferences(note)) }
        // The marked stretches are the formulas; the words between them are read as usual.
        var pieces: [Piece] = []
        for segment in segments {
            if segment.isMath {
                let latex = LatexText.mendedInline(segment.text)
                if latex.trimmingCharacters(in: .whitespaces).isEmpty {
                    append(latex, isMath: false, to: &pieces)
                } else if LatexText.commandsForSymbols(latex).unicodeScalars.allSatisfy(\.isASCII) {
                    append(latex, isMath: true, isLatex: true, to: &pieces)
                } else {
                    append(LatexText.unicode(latex), isMath: false, to: &pieces)
                }
            } else {
                for piece in scannedPieces(setDifferences(segment.text)) {
                    append(piece.text, isMath: piece.isMath, to: &pieces)
                }
            }
        }
        return absorbPunctuation(pieces)
    }

    /// The note as plain text, its "$…$" maths as Unicode: "$x_1 \in V_\delta(c)$" → "x₁ ∈ V_δ(c)".
    static func plainText(_ note: String) -> String {
        guard let segments = delimited(note) else { return setDifferences(note) }
        return segments.map { $0.isMath ? LatexText.unicode(LatexText.mendedInline($0.text)) : setDifferences($0.text) }.joined()
    }

    /// A set minus a set written in plain words, where the model's backslash is the difference and not
    /// LaTeX's escaped brace: "R\{0}" and "R \setminus {0}" → "R∖{0}", never "R{0}".
    static func setDifferences(_ text: String) -> String {
        text.replacingOccurrences(of: #"\\setminus\s*"#, with: "∖", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=[A-Za-zℝℕℤℚℂ)\]])\s*\\\s*(?=\\?\{)"#, with: "∖", options: .regularExpression)
            .replacingOccurrences(of: #"∖\\\{([^{}]*?)\\?\}"#, with: "∖{$1}", options: .regularExpression)
    }

    /// The note cut at its "$…$", "$$…$$" and "\(…\)" marks, or nil when it has none.
    /// An escaped "\$" is a dollar sign.
    static func delimited(_ note: String) -> [(isMath: Bool, text: String)]? {
        let pattern = #"(?<!\\)\$\$?([^$]+?)\$\$?|\\\((.+?)\\\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let string = note as NSString
        let matches = regex.matches(in: note, range: NSRange(location: 0, length: string.length))
        guard !matches.isEmpty else { return nil }
        var segments: [(isMath: Bool, text: String)] = []
        var last = 0
        for match in matches {
            if match.range.location > last {
                segments.append((false, string.substring(with: NSRange(location: last, length: match.range.location - last))))
            }
            let inner = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
            segments.append((true, string.substring(with: inner)))
            last = NSMaxRange(match.range)
        }
        if last < string.length { segments.append((false, string.substring(from: last))) }
        return segments
    }

    private static func scannedPieces(_ note: String) -> [Piece] {
        let tokens = Token.scan(note)
        guard !tokens.isEmpty else { return [] }
        let parser = Parser(tokens: tokens)
        var pieces: [Piece] = []
        var index = 0
        func add(_ range: Range<Int>, isMath: Bool) {
            let text = tokens[range].map(\.text).joined()
            append(text, isMath: isMath && typesets(text), to: &pieces)
        }
        while index < tokens.count {
            guard let run = parser.expression(from: index) else {
                add(index..<(index + 1), isMath: false)
                index += 1
                continue
            }
            add(index..<run.end, isMath: run.isMath(tokens, from: index))
            index = run.end
        }
        return absorbPunctuation(pieces)
    }

    /// The math piece as LaTeX: superscripts become `^{}`, ∞ becomes
    /// `\infty`, 20,09 becomes 20{,}09 and sen θ becomes \sen\theta.
    static func latex(_ math: String) -> String {
        let tokens = Token.scan(math)
        let separators = Parser(tokens: tokens).intervalCommas()
        var output = ""
        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            switch token.kind {
            case .number where token.text.contains(","):
                output += separators.contains(index) ? token.text : token.text.replacingOccurrences(of: ",", with: "{,}")
            case .word where Token.functions.contains(token.text):
                output += "\\" + token.text + " "
            case .prefix where token.text == "√":
                // √x, √(x + 1): the radicand is the operand after the sign.
                let end = Parser(tokens: tokens).term(from: index + 1)?.end ?? index + 1
                var inner = Array(tokens[(index + 1)..<end])
                if inner.first?.text == "(", inner.last?.text == ")" { inner = Array(inner.dropFirst().dropLast()) }
                output += "\\sqrt{" + latex(inner.map(\.text).joined()) + "}"
                index = end
                continue
            case .space:
                // Two operands side by side keep a thin space (½ a t², 9,1 m s⁻²);
                // anywhere else TeX spaces the formula itself.
                let before = index > 0 ? tokens[index - 1] : nil
                let after = index + 1 < tokens.count ? tokens[index + 1] : nil
                output += before.map(\.endsOperand) == true && after.map(\.startsOperand) == true ? "\\," : " "
            default:
                output += token.text
            }
            index += 1
        }
        return LatexText.commandsForSymbols(output)
    }

    /// The renderer drops what it can't draw; such a formula stays words.
    private static func typesets(_ text: String) -> Bool {
        latex(text).unicodeScalars.allSatisfy(\.isASCII)
    }

    /// The formula says the same thing as the note once short glue words
    /// ("é", "em") are ignored, so the two are not drawn on top of each other.
    static func sameSentence(_ formula: String, _ note: String) -> Bool {
        let left = reduced(formula)
        let right = reduced(note)
        guard left.count >= 8 else { return false }
        return right.range(of: left, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// Whitespace and words of one or two letters dropped, so "g é contínua em"
    /// and "g contínua em" compare as the same phrase.
    private static func reduced(_ text: String) -> String {
        let stripped = text.replacingOccurrences(of: #"\b\p{L}{1,2}\b"#, with: "", options: .regularExpression)
        return stripped.filter { !$0.isWhitespace }
    }

    /// A comma or a period is not its own line. ", pois…" stays with the
    /// formula it follows, and a sentence's final "." does not wrap alone.
    /// A colon stays a word: in a formula it is spaced as a ratio.
    private static func absorbPunctuation(_ pieces: [Piece]) -> [Piece] {
        let marks = ".,;"
        var result: [Piece] = []
        for piece in pieces {
            guard !piece.isMath, let last = result.indices.last, result[last].isMath,
                  piece.text.first.map({ marks.contains($0) }) == true else {
                result.append(piece)
                continue
            }
            let lead = piece.text.prefix { marks.contains($0) }
            result[last].text += lead
            let rest = piece.text.dropFirst(lead.count)
            if !rest.isEmpty {
                result.append(Piece(isMath: false, text: String(rest)))
            }
        }
        return result
    }

    private static func append(_ text: String, isMath: Bool, isLatex: Bool = false, to pieces: inout [Piece]) {
        guard !text.isEmpty else { return }
        if isMath {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            // The spaces around a formula belong to the words beside it.
            if text.first?.isWhitespace == true { append(" ", isMath: false, to: &pieces) }
            pieces.append(Piece(isMath: true, text: trimmed, isLatex: isLatex))
            if text.last?.isWhitespace == true { append(" ", isMath: false, to: &pieces) }
        } else if let last = pieces.last, !last.isMath {
            pieces[pieces.count - 1].text += text
        } else {
            pieces.append(Piece(isMath: false, text: text))
        }
    }
}

// MARK: Tokens

extension NoteMath {
    struct Token {
        enum Kind {
            case space, word, letter, number, greek, constant, latex, script, prime
            case open, close, bracket, op, relation, prefix, punct, other
        }

        var kind: Kind
        var text: String

        static let functions: Set<String> = [
            "sen", "sin", "cos", "tg", "tan", "cotg", "cot", "ln", "log", "exp", "lim", "max", "min",
            "arcsen", "arcsin", "arccos", "arctg", "arctan", "sgn",
        ]
        /// Letters that are also Portuguese words ("e", "o", "a"): alone they stay prose.
        static let wordLetters: Set<String> = ["a", "e", "o", "A", "E", "O", "I"]
        /// "e" and "o" are "and" and "the": never a factor across a space.
        static let conjunctions: Set<String> = ["e", "o", "E", "O"]

        private static let operators: Set<Character> = ["+", "−", "-", "–", "·", "×", "÷", "/", "*", "±", "∓", "∘", "∪", "∩"]
        private static let relations: Set<Character> = [
            "=", "<", ">", "≤", "≥", "≠", "≈", "≃", "≡", "∼", "→", "←", "↔", "⇒", "⇐", "⇔", "⟺", "⟹",
            "∈", "∉", "⊂", "⊃", "⊆", "⊇", "∨", "∧",
        ]
        private static let prefixes: Set<Character> = ["√", "∃", "∀", "¬"]
        private static let constants: Set<Character> = [
            "∞", "ℝ", "ℕ", "ℤ", "ℚ", "ℂ", "∅", "½", "⅓", "⅔", "¼", "¾", "⅕", "⅙", "⅛",
        ]

        var isFunction: Bool { kind == .word && Self.functions.contains(text) }
        var isSign: Bool { kind == .op && ["+", "−", "-", "–", "±"].contains(text) }

        /// Ends an operand: the left side of two operands side by side.
        var endsOperand: Bool {
            [.number, .letter, .greek, .constant, .latex, .script, .prime].contains(kind) || text == ")"
        }

        var startsOperand: Bool {
            [.number, .letter, .greek, .constant, .latex, .prefix].contains(kind) || isFunction || text == "("
        }

        static func scan(_ text: String) -> [Token] {
            let chars = Array(text)
            var tokens: [Token] = []
            var index = 0
            func take(_ kind: Kind, while condition: (Character) -> Bool) {
                var end = index + 1
                while end < chars.count, condition(chars[end]) { end += 1 }
                tokens.append(Token(kind: kind, text: String(chars[index..<end])))
                index = end
            }
            while index < chars.count {
                let character = chars[index]
                if character.isWhitespace {
                    take(.space) { $0.isWhitespace }
                } else if character == "\\" {
                    tokens.append(Token(kind: .latex, text: command(chars, &index)))
                } else if (character == "^" || character == "_"), index + 1 < chars.count {
                    var end = index + 1
                    end = chars[end] == "{" ? braceEnd(chars, from: end) : end + 1
                    tokens.append(Token(kind: .script, text: String(chars[index..<end])))
                    index = end
                } else if LatexText.raised[character] != nil {
                    take(.script) { LatexText.raised[$0] != nil }
                } else if LatexText.lowered[character] != nil {
                    take(.script) { LatexText.lowered[$0] != nil }
                } else if "'′″".contains(character) {
                    take(.prime) { "'′″".contains($0) }
                } else if character.isASCII, character.isNumber {
                    // 20,09 and 1.5 are one number; "3, 3" is two.
                    var end = index + 1
                    while end < chars.count {
                        if chars[end].isASCII, chars[end].isNumber { end += 1; continue }
                        if ",.".contains(chars[end]), end + 1 < chars.count, chars[end + 1].isASCII, chars[end + 1].isNumber {
                            end += 2
                            continue
                        }
                        break
                    }
                    tokens.append(Token(kind: .number, text: String(chars[index..<end])))
                    index = end
                } else if isGreek(character) {
                    take(.greek) { _ in false }
                } else if constants.contains(character) {
                    take(.constant) { _ in false }
                } else if character.isLetter {
                    tokens.append(word(chars, &index))
                } else if "({".contains(character) {
                    take(.open) { _ in false }
                } else if ")}".contains(character) {
                    take(.close) { _ in false }
                } else if "[]".contains(character) {
                    // Either one opens or closes an interval: "]−1, 0[", "[0, 3[".
                    take(.bracket) { _ in false }
                } else if operators.contains(character) {
                    take(.op) { _ in false }
                } else if relations.contains(character) {
                    take(.relation) { _ in false }
                } else if prefixes.contains(character) {
                    take(.prefix) { _ in false }
                } else if ",;:.!?".contains(character) {
                    take(.punct) { _ in false }
                } else {
                    take(.other) { _ in false }
                }
            }
            return tokens
        }

        private static func isGreek(_ character: Character) -> Bool {
            character.unicodeScalars.first.map { (0x0391...0x03C9).contains($0.value) || $0.value == 0x03D5 || $0.value == 0x03F5 } ?? false
        }

        /// Letters, joined across "-" and "'" inside a word ("Define-se",
        /// "d'água"). One plain letter is a letter; more is a word.
        private static func word(_ chars: [Character], _ index: inout Int) -> Token {
            func isWordLetter(_ character: Character) -> Bool {
                character.isLetter && LatexText.raised[character] == nil && LatexText.lowered[character] == nil
                    && !isGreek(character) && !constants.contains(character)
            }
            let start = index
            var end = index
            while end < chars.count {
                if isWordLetter(chars[end]) { end += 1; continue }
                let joins = end + 1 < chars.count && isWordLetter(chars[end + 1])
                if joins, chars[end] == "'" || chars[end] == "’" { end += 1; continue }
                if joins, chars[end] == "-", end - start >= 2 { end += 1; continue }
                break
            }
            index = end
            let text = String(chars[start..<end])
            let plain = text.count == 1 && text.unicodeScalars.allSatisfy { $0.isASCII }
            return Token(kind: plain ? .letter : .word, text: text)
        }

        /// A command and its brace groups: \frac{h}{1,50}, \sqrt{x}, \,
        private static func command(_ chars: [Character], _ index: inout Int) -> String {
            var end = index + 1
            if end < chars.count, chars[end].isLetter {
                while end < chars.count, chars[end].isLetter { end += 1 }
            } else if end < chars.count {
                end += 1
            }
            while end < chars.count, chars[end] == "{" { end = braceEnd(chars, from: end) }
            let text = String(chars[index..<end])
            index = end
            return text
        }

        private static func braceEnd(_ chars: [Character], from start: Int) -> Int {
            var level = 0
            var end = start
            while end < chars.count {
                if chars[end] == "{" { level += 1 }
                if chars[end] == "}" {
                    level -= 1
                    if level == 0 { return end + 1 }
                }
                end += 1
            }
            return end
        }
    }
}

// MARK: Expressions

extension NoteMath {
    /// One stretch read as an expression, and what in it shows it is maths.
    struct Run {
        var end: Int
        var evidence: Bool
        /// Can be multiplied by what follows a space ("½ a", "P sen θ").
        var multiplies: Bool
        /// Clearly a formula on its own: scripted, a function, a Greek letter.
        var strong: Bool
        var hasRelation: Bool
        var isGroup: Bool

        /// Maths when something in it says so, or a lone letter that is no word ("g", "x").
        func isMath(_ tokens: [Token], from start: Int) -> Bool {
            if evidence { return true }
            let token = tokens[start]
            return end == start + 1 && token.kind == .letter && !Token.wordLetters.contains(token.text)
                && !(start + 1 < tokens.count && tokens[start + 1].text == "." && start + 2 < tokens.count
                     && tokens[start + 2].kind == .letter)
        }
    }

    struct Parser {
        let tokens: [Token]

        private func kind(_ index: Int) -> Token.Kind? { index < tokens.count ? tokens[index].kind : nil }
        private func text(_ index: Int) -> String? { index < tokens.count ? tokens[index].text : nil }
        private func skipSpace(_ index: Int) -> Int { kind(index) == .space ? index + 1 : index }

        /// operand ((operator | relation) operand)*. Commas end it: "x < 3, 3 − x > 0" is two.
        func expression(from start: Int) -> Run? {
            guard var run = term(from: start) else { return nil }
            while true {
                let next = skipSpace(run.end)
                guard let joining = kind(next), joining == .op || joining == .relation else { break }
                guard let right = term(from: skipSpace(next + 1)) else { break }
                run = Run(
                    end: right.end, evidence: true, multiplies: right.multiplies, strong: true,
                    hasRelation: run.hasRelation || right.hasRelation || joining == .relation, isGroup: false
                )
            }
            return run
        }

        /// An operand with its prefix signs, scripts, primes and calls, and the
        /// operands written beside it: 3x, ½ a t², P sen θ, e^{3−x}(x + 1).
        func term(from start: Int) -> Run? {
            var index = start
            var evidence = false
            // A sign glued to its operand (−x); ∃, ∀ and ¬ may be followed by a space.
            while let token = tokens[safe: index], token.isSign || token.kind == .prefix {
                let next = token.kind == .prefix && token.text != "√" ? skipSpace(index + 1) : index + 1
                guard let after = kind(next), after != .space else { return nil }
                evidence = true
                index = next
            }
            let atomStart = index
            guard var run = atom(from: index) else { return nil }
            run.evidence = run.evidence || evidence
            run = postfix(run)
            // Side by side across a space: only into a clear formula, never
            // "3 a função", "x = 3 e f" or "]−1, 0[ e f'". A bare "e" or "o"
            // is a word, so it multiplies nothing.
            let bareConjunction = run.end == atomStart + 1 && Token.conjunctions.contains(tokens[atomStart].text)
            while run.multiplies, !bareConjunction, kind(run.end) == .space {
                let next = run.end + 1
                if let right = factor(from: next), right.strong {
                    run = joined(run, right)
                    continue
                }
                guard let letter = tokens[safe: next], letter.kind == .letter, !Token.conjunctions.contains(letter.text) else { break }
                // "½ a t²": a letter between two factors.
                if kind(next + 1) == .space, let right = factor(from: next + 2), right.strong {
                    run = joined(run, right)
                    continue
                }
                // "9,8 m/s²": a unit after a number.
                if run.end == atomStart + 1, tokens[atomStart].kind == .number,
                   text(next + 1) == "/" || text(next + 1) == "·", let unit = term(from: next + 2) {
                    run = joined(run, unit)
                    run.multiplies = false
                    continue
                }
                // "1,0 s": a unit letter after a number belongs to it, and is no more maths than the number.
                let after = kind(next + 1)
                if run.end == atomStart + 1, tokens[atomStart].kind == .number, !Token.wordLetters.contains(letter.text),
                   after == nil || after == .space || after == .punct || after == .close {
                    run.end = next + 1
                    run.multiplies = false
                }
                break
            }
            return run
        }

        private func joined(_ left: Run, _ right: Run) -> Run {
            Run(end: right.end, evidence: true, multiplies: right.multiplies, strong: true,
                hasRelation: left.hasRelation || right.hasRelation, isGroup: false)
        }

        /// One operand with its glued scripts and calls, nothing across a space.
        private func factor(from start: Int) -> Run? {
            guard kind(start) != .space, let run = atom(from: start) else { return nil }
            if Token.conjunctions.contains(tokens[start].text) { return nil }
            return postfix(run)
        }

        private func postfix(_ base: Run) -> Run {
            var run = base
            while let token = tokens[safe: run.end] {
                switch token.kind {
                case .script, .prime:
                    run.end += 1
                    run.evidence = true
                    run.strong = true
                    continue
                case .open where token.text == "(":
                    // f(x), g(−1), e^{3−x}(x + 1), (x − 3)(x + 3)
                    guard let call = group(from: run.end) else { return run }
                    run.end = call.end
                    run.evidence = true
                    run.strong = true
                    continue
                case .punct where token.text == "!" && run.multiplies:
                    run.end += 1
                    run.evidence = true
                    continue
                case .letter, .greek, .latex, .word, .constant:
                    // 3x, 2π, 4,53x: a number with the factor glued to it.
                    guard tokens[run.end - 1].kind == .number, token.kind != .word || token.isFunction,
                          let glued = atom(from: run.end) else { return run }
                    run.end = glued.end
                    run.evidence = true
                    run.strong = true
                    continue
                default:
                    return run
                }
            }
            return run
        }

        private func atom(from index: Int) -> Run? {
            guard let token = tokens[safe: index] else { return nil }
            let plain = Run(end: index + 1, evidence: false, multiplies: true, strong: false, hasRelation: false, isGroup: false)
            switch token.kind {
            case .number, .letter:
                return plain
            case .greek, .constant, .latex:
                return Run(end: index + 1, evidence: true, multiplies: true, strong: true, hasRelation: false, isGroup: false)
            case .word where token.isFunction:
                // sen θ, sen²x, cos(2x), ln x: the function and what it applies to.
                var next = index + 1
                while kind(next) == .script { next += 1 }
                let argument = kind(next) == .space ? factor(from: next + 1) : factor(from: next)
                guard let argument else { return nil }
                return Run(end: argument.end, evidence: true, multiplies: true, strong: true, hasRelation: false, isGroup: false)
            case .open, .bracket:
                return group(from: index)
            default:
                return nil
            }
        }

        /// (x + 1), (1, 3, 0), ]−1, 0[, [0, 3]. Brackets either way make an
        /// interval of two ends; parentheses hold one expression or a tuple.
        /// Words inside ("(soma de funções)") make it no group at all.
        func group(from start: Int) -> Run? {
            guard let open = tokens[safe: start], open.kind == .open || open.kind == .bracket else { return nil }
            let bracket = open.kind == .bracket
            var elements = 0
            var separated = false
            var evidence = false
            var hasRelation = false
            var elementStart = skipSpace(start + 1)
            while true {
                guard let element = expression(from: elementStart) else { return nil }
                elements += 1
                evidence = evidence || element.evidence
                hasRelation = hasRelation || element.hasRelation
                let next = skipSpace(element.end)
                guard let token = tokens[safe: next] else { return nil }
                if token.text == "," || token.text == ";" {
                    separated = true
                    elementStart = skipSpace(next + 1)
                    continue
                }
                let closes = bracket ? token.kind == .bracket : token.text == (open.text == "(" ? ")" : "}")
                guard closes else { return nil }
                // "[−1,0]" holds one number, and its comma is the interval's.
                let ends = elements + (!separated && intervalComma(from: start + 1, to: next) != nil ? 1 : 0)
                if bracket, ends != 2 { return nil }
                let single = !bracket && elements == 1
                let shows = bracket || elements > 1 || evidence
                return Run(end: next + 1, evidence: shows, multiplies: single,
                           strong: single && shows && !hasRelation, hasRelation: hasRelation, isGroup: true)
            }
        }

        /// The one number between `start` and `end` whose comma joins two ends.
        private func intervalComma(from start: Int, to end: Int) -> Int? {
            let numbers = (start..<end).filter { tokens[$0].kind == .number && tokens[$0].text.contains(",") }
            return numbers.count == 1 ? numbers[0] : nil
        }

        /// The numbers whose comma separates an interval's ends ("[−1,0]").
        func intervalCommas() -> Set<Int> {
            var found: Set<Int> = []
            var index = 0
            while index < tokens.count {
                if kind(index) == .bracket, let run = group(from: index),
                   !tokens[(index + 1)..<(run.end - 1)].contains(where: { $0.text == "," || $0.text == ";" }),
                   let comma = intervalComma(from: index + 1, to: run.end - 1) {
                    found.insert(comma)
                    index = run.end
                    continue
                }
                index += 1
            }
            return found
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
