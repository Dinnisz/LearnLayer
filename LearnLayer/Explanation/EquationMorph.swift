//
//  EquationMorph.swift
//  LearnLayer
//

import SwiftUI

/// One line of a written solution becoming the next: the pieces that stay the same stay put (or
/// slide to their new place), the ones that go are struck out or lifted away, and only then does
/// what replaces them come in (`Timing`). An aligned block is read row by row: each row of the new
/// line is paired with the old row it grows out of (`pairRows`), the rows' pieces are matched by
/// their longest common subsequence (`diff`), and the leftovers are read for what the step did
/// (`refine`: a factor taken out, a letter given its value, terms worked out into one). When too
/// little matches, or the pieces laid side by side would not look like the typeset line, the old
/// line fades out and then the new one in.
nonisolated enum EquationMorph {
    /// A piece of a line, drawn on its own: a number, a letter with its scripts, an operator, a fraction.
    struct Token: Equatable {
        /// What is typeset.
        var latex: String
        /// What is compared: the same piece written two ways ("0{,}05" and "0,05", "x^{2}" and "x²") is one key.
        var key: String
        /// Space written before it ("\quad", "\,"), in ems: the layout adds it as it is.
        var spaceBefore: Double = 0
    }

    enum Change: Equatable {
        /// Matched in order: slides from its place in the old line to its place in the new.
        case keep(from: Int, to: Int)
        /// The same piece, found out of order: travels over the others to its new place.
        case move(from: Int, to: Int)
        /// Gone with nothing in its place: struck out, then fades.
        case cancel(from: Int)
        /// Replaced: the old pieces lift away, then the new one comes in where it belongs.
        case merge(from: [Int], into: Int)
        /// New, with nothing before it there: fades in.
        case appear(to: Int)
        /// Another copy of a piece that stays, now taken out in front of a bracket (a common
        /// factor): it travels into that piece and is gone on arrival.
        case gather(from: Int, into: Int)
        /// Terms worked out into one (a sum done): they close in on its place and fade, then it comes in.
        case combine(from: [Int], into: Int)
        /// A letter given its value: the letter lifts away, then the value drops into its place, or
        /// flies there from the old line's "letter = value" when it was written there (`origin`).
        case substitute(from: [Int], into: Int, origin: Origin?)
    }

    /// A piece of the old line by its row and place in the row.
    struct Origin: Equatable {
        var row: Int
        var index: Int
    }

    /// A row of the new line and the row of the old one it comes from. A row on one side only
    /// (`from` or `to` nil) leaves or comes in whole, without strikes, unless it grows out of the
    /// new row above it (`previous`): then that row stays and a copy of it becomes this one.
    struct RowMorph: Equatable {
        var from: Int?
        var to: Int?
        var changes: [Change]
        /// The new line's row this one is worked out from (its changes index that row's pieces).
        var previous: Int? = nil
        /// When it plays: 0 with the old line becoming the new, then one row after another.
        var stage = 0
    }

    /// A row of a line: its pieces, and the piece its alignment mark `&` stands before (the
    /// row's width when the mark ends it or a block row has none; nil for a one-row line).
    struct Row: Equatable {
        var latex: String
        var tokens: [Token]
        var column: Int?
    }

    enum Fallback: Equatable {
        /// One of the lines has nothing to draw.
        case empty
        /// A block that is not an aligned block (a table, cases, a matrix): its rows can't be laid out here.
        case multiline
        /// Too many pieces for the eye to follow.
        case tooLong
        /// Too little of the old line is in the new one: a morph would be noise.
        case lowMatch
        /// The pieces side by side would not have the typeset line's width.
        case layout
    }

    enum Plan: Equatable {
        case morph([RowMorph])
        case crossfade(Fallback)
    }

    /// Share of the longer row's tokens that must be found in the other (kept or moved) to morph.
    static let minimumMatch = 0.34
    /// Rows of two blocks are paired only from this share of their pieces in common.
    static let minimumRowMatch = 0.25
    static let maximumTokens = 40
    static let maximumRows = 6

    /// What to do between two lines' LaTeX, one-row lines or aligned blocks.
    static func plan(from source: String, to target: String) -> Plan {
        guard let before = rows(source), let after = rows(target) else { return .crossfade(.multiline) }
        guard !before.isEmpty, !after.isEmpty else { return .crossfade(.empty) }
        guard (before + after).allSatisfy({ $0.tokens.count <= maximumTokens }), max(before.count, after.count) <= maximumRows else {
            return .crossfade(.tooLong)
        }
        let single = before.count == 1 && after.count == 1
        let definitions = { (symbol: String, value: String) in origin(of: value, for: symbol, in: before) }
        var morphs: [RowMorph] = []
        for (i, j) in pairRows(before, after) {
            let changes = refine(diff(before[i].tokens, after[j].tokens), before[i].tokens, after[j].tokens, definitions: definitions)
            guard confidence(changes, before[i].tokens, after[j].tokens) >= minimumMatch else {
                if single { return .crossfade(.lowMatch) }
                continue
            }
            morphs.append(RowMorph(from: i, to: j, changes: changes))
        }
        guard !morphs.isEmpty else { return .crossfade(.lowMatch) }
        let pairedBefore = Set(morphs.compactMap(\.from)), pairedAfter = Set(morphs.compactMap(\.to))
        for i in before.indices where !pairedBefore.contains(i) {
            morphs.append(RowMorph(from: i, to: nil, changes: before[i].tokens.indices.map { .cancel(from: $0) }))
        }
        // A row the old line has no row for is worked out from the row above it, after it, one
        // row at a time; one too unlike that row comes in whole in its turn.
        var stage = 0
        for j in after.indices where !pairedAfter.contains(j) {
            guard j > 0 else {
                morphs.append(RowMorph(from: nil, to: j, changes: after[j].tokens.indices.map { .appear(to: $0) }))
                continue
            }
            stage += 1
            let above = after[j - 1].tokens, row = after[j].tokens
            let changes = refine(diff(above, row), above, row) { _, _ in nil }
            if confidence(changes, above, row) >= minimumMatch {
                morphs.append(RowMorph(from: nil, to: j, changes: changes, previous: j - 1, stage: stage))
            } else {
                morphs.append(RowMorph(from: nil, to: j, changes: row.indices.map { .appear(to: $0) }, stage: stage))
            }
        }
        // The old line kept as it is as the block's first row: nothing to watch until the next row.
        let idle = morphs.allSatisfy { morph in
            morph.stage > 0 || (morph.from != nil && morph.to != nil && morph.changes.allSatisfy {
                if case .keep(let a, let b) = $0 { a == b } else { false }
            } && before[morph.from!].tokens.count == after[morph.to!].tokens.count)
        }
        if idle, stage > 0 {
            morphs = morphs.map { var morph = $0; morph.stage = max(morph.stage - 1, 0); return morph }
        }
        return .morph(morphs)
    }

    static func matchRatio(_ changes: [Change], _ before: Int, _ after: Int) -> Double {
        let longest = max(before, after)
        guard longest > 0 else { return 0 }
        let found = changes.filter { if case .keep = $0 { true } else if case .move = $0 { true } else { false } }.count
        return Double(found) / Double(longest)
    }

    /// How sure the morph is: pieces found again count whole; a letter given its value, one
    /// piece replaced by one of its kind between pieces that stay, or each term of a sum worked
    /// out into one, count half (the shape held).
    static func confidence(_ changes: [Change], _ before: [Token], _ after: [Token]) -> Double {
        let longest = max(before.count, after.count)
        guard longest > 0 else { return 0 }
        var found = 0.0
        for change in changes {
            switch change {
            case .keep, .move, .gather: found += 1
            case .substitute: found += 0.5
            case .combine(let gone, _): found += 0.5 * Double(gone.filter { isOperand(before[$0].key) }.count)
            case .merge(let gone, let into) where gone.count == 1 && isOperand(before[gone[0]].key) == isOperand(after[into].key): found += 0.5
            default: break
            }
        }
        return found / Double(longest)
    }

    // MARK: Rows

    static func isMultiline(_ latex: String) -> Bool {
        latex.contains("\\\\") || latex.contains("\\begin")
    }

    /// Blocks laid out as rows aligned on one column.
    private static let alignedEnvironments: Set<String> = ["aligned", "align", "align*", "split", "alignedat", "eqnarray", "eqnarray*"]

    /// The last row of an aligned block, without its alignment marks; a one-row line as it is.
    static func lastRow(_ latex: String) -> String {
        guard isMultiline(latex) else { return latex }
        return (rowTexts(latex).last ?? "").replacingOccurrences(of: "&", with: "")
    }

    private static func rowTexts(_ latex: String) -> [String] {
        let body = latex.replacingOccurrences(of: #"\\(begin|end)\{[a-z*]+\}(\{\d+\})?"#, with: "", options: .regularExpression)
        return body.components(separatedBy: "\\\\")
            // "\\[4pt]": the extra space after a row break is the block's own.
            .map { $0.replacingOccurrences(of: #"^\s*\[[^\]]*\]"#, with: "", options: .regularExpression) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// A line's rows: an aligned block's rows with their alignment column; a one-row line as one
    /// row. Nil for any other block (a table, cases, a matrix), which can't be laid out as rows.
    static func rows(_ latex: String) -> [Row]? {
        guard isMultiline(latex) else {
            let tokens = tokens(latex)
            return tokens.isEmpty ? [] : [Row(latex: latex, tokens: tokens, column: nil)]
        }
        let environments = latex.matches(of: #/\\begin\{([a-z*]+)\}/#).map { String($0.1) }
        guard environments.allSatisfy(alignedEnvironments.contains), !latex.contains("\\hline") else { return nil }
        return rowTexts(latex).compactMap { text in
            let cells = text.components(separatedBy: "&")
            let left = tokens(cells[0]), right = tokens(cells.dropFirst().joined(separator: " "))
            guard !(left + right).isEmpty else { return nil }
            // A row with no mark is all in the first column: it ends at the column.
            return Row(latex: cells.joined(separator: " "), tokens: left + right, column: left.count)
        }
    }

    /// The old rows paired in order with the new ones that share most with them. Two one-row
    /// lines are always a pair (whether they morph is `plan`'s to say).
    static func pairRows(_ before: [Row], _ after: [Row]) -> [(Int, Int)] {
        if before.count == 1, after.count == 1 { return [(0, 0)] }
        let n = before.count, m = after.count
        var similarity = Array(repeating: Array(repeating: 0.0, count: m), count: n)
        for i in 0..<n {
            for j in 0..<m {
                let longest = max(before[i].tokens.count, after[j].tokens.count)
                similarity[i][j] = longest == 0 ? 0 : Double(commonLength(before[i].tokens, after[j].tokens)) / Double(longest)
            }
        }
        var best = Array(repeating: Array(repeating: 0.0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                let paired = similarity[i][j] >= minimumRowMatch ? similarity[i][j] + best[i + 1][j + 1] : 0
                best[i][j] = max(best[i + 1][j], best[i][j + 1], paired)
            }
        }
        var pairs: [(Int, Int)] = []
        var i = 0, j = 0
        while i < n, j < m {
            if similarity[i][j] >= minimumRowMatch, best[i][j] == similarity[i][j] + best[i + 1][j + 1] {
                pairs.append((i, j)); i += 1; j += 1
            } else if best[i + 1][j] >= best[i][j + 1] { i += 1 } else { j += 1 }
        }
        return pairs
    }

    private static func commonLength(_ a: [Token], _ b: [Token]) -> Int {
        var previous = Array(repeating: 0, count: b.count + 1)
        for x in a {
            var current = [0]
            for (j, y) in b.enumerated() { current.append(x.key == y.key ? previous[j] + 1 : max(previous[j + 1], current[j])) }
            previous = current
        }
        return previous.last ?? 0
    }

    // MARK: Tokens

    /// Spacing commands and the space they add, in ems: the layout adds it itself.
    private static let spacing: [String: Double] = [
        ",": 3.0 / 18, ":": 4.0 / 18, ";": 5.0 / 18, "!": -3.0 / 18, " ": 1.0 / 3, "quad": 1, "qquad": 2,
        "left": 0, "right": 0, "displaystyle": 0, "textstyle": 0,
    ]
    /// Commands drawn with their arguments, as one piece.
    private static let arguments: [String: Int] = [
        "frac": 2, "dfrac": 2, "tfrac": 2, "binom": 2, "sqrt": 1, "text": 1, "mathrm": 1, "mathbf": 1, "mathit": 1,
        "operatorname": 1, "overline": 1, "bar": 1, "vec": 1, "hat": 1, "underline": 1,
    ]
    /// Unicode superscripts, as the scripts they stand for: "x²" is "x^{2}".
    private static let superscripts: [Character: Character] = [
        "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9",
        "⁺": "+", "⁻": "-", "ⁿ": "n", "ⁱ": "i",
    ]

    private static func isDigit(_ character: Character) -> Bool { character.isASCII && character.isNumber }

    static func tokens(_ latex: String) -> [Token] {
        let characters = Array(latex)
        var pieces: [(latex: String, space: Double)] = []
        var space = 0.0
        func add(_ piece: String) { pieces.append((piece, space)); space = 0 }
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character.isWhitespace || character == "&" {
                index += 1
            } else if character == "~" {
                space += 1.0 / 3; index += 1
            } else if isDigit(character) {
                let (number, end) = readNumber(characters, from: index)
                add(number)
                index = end
            } else if character == "\\" {
                let (name, end) = readCommand(characters, from: index)
                index = end
                if let amount = spacing[name] { space += amount; continue }
                var piece = "\\" + name
                if name == "sqrt", index < characters.count, characters[index] == "[" {
                    let close = characters[index...].firstIndex(of: "]") ?? characters.count - 1
                    piece += String(characters[index...close])
                    index = close + 1
                }
                for _ in 0..<(arguments[name] ?? 0) {
                    let (argument, after) = readArgument(characters, from: index)
                    piece += argument
                    index = after
                }
                add(piece)
            } else if character == "^" || character == "_" || character == "'" || superscripts[character] != nil {
                var script = String(character)
                index += 1
                if character == "^" || character == "_" {
                    let (argument, after) = readArgument(characters, from: index)
                    script += argument
                    index = after
                }
                // A script belongs to what it is written on: "x^{2}" moves as one piece.
                if pieces.isEmpty { add(script) } else { pieces[pieces.count - 1].latex += script }
            } else if character == "{" {
                let (group, end) = readGroup(characters, from: index)
                index = end
                let next = characters[index...].first { !$0.isWhitespace }
                // A group with a script on it stays whole; any other is only grouping: its pieces are the line's.
                if next == "^" || next == "_" { add(group) } else {
                    let inner = tokens(String(group.dropFirst().dropLast()))
                    for (offset, token) in inner.enumerated() { pieces.append((token.latex, token.spaceBefore + (offset == 0 ? space : 0))) }
                    if !inner.isEmpty { space = 0 }
                }
            } else {
                add(String(character))
                index += 1
            }
        }
        return pieces.filter { !$0.latex.isEmpty }.map { Token(latex: $0.latex, key: key($0.latex), spaceBefore: $0.space) }
    }

    /// The same sign written different ways.
    private static let synonyms: [String: String] = [
        "\\cdot": "\\times", "·": "\\times", "×": "\\times", "*": "\\times", "\\ast": "\\times",
        "\\le": "\\leq", "\\ge": "\\geq", "\\leqslant": "\\leq", "\\geqslant": "\\geq", "\\ne": "\\neq",
        "\\lor": "\\vee", "\\land": "\\wedge", "\\Leftrightarrow": "\\iff", "\\Rightarrow": "\\implies",
        "\\rightarrow": "\\to", "\\longrightarrow": "\\to", "–": "-",
    ]

    static func key(_ latex: String) -> String {
        var text = "", run = ""
        func flush() { if !run.isEmpty { text += "^{" + run + "}"; run = "" } }
        for character in latex {
            if let plain = superscripts[character] { run.append(plain) } else { flush(); text.append(character) }
        }
        flush()
        text = text.replacingOccurrences(of: "{,}", with: ",").replacingOccurrences(of: "\\,", with: "")
            .replacingOccurrences(of: "\\dfrac", with: "\\frac").replacingOccurrences(of: "\\tfrac", with: "\\frac")
            .replacingOccurrences(of: "\\mathrm{", with: "\\text{").replacingOccurrences(of: "−", with: "-")
            .filter { !$0.isWhitespace }
        // "x^{2}" and "x^2" are one piece.
        text = text.replacingOccurrences(of: #"([\^_])\{([^{}\\])\}"#, with: "$1$2", options: .regularExpression)
        return synonyms[text] ?? text
    }

    // MARK: Kinds of piece

    static let relations: Set<String> = [
        "=", "<", ">", "\\approx", "\\leq", "\\geq", "\\neq", "\\implies", "\\iff", "\\equiv", "\\to", "\\sim",
    ]
    static let binary: Set<String> = ["+", "-", "\\times", "\\pm", "\\mp", "\\div", "\\vee", "\\wedge"]
    private static let brackets: Set<String> = ["(", ")", "[", "]", "\\{", "\\}", "|", ","]

    /// A number, a letter, a fraction: anything but a sign or a bracket.
    static func isOperand(_ key: String) -> Bool {
        !relations.contains(key) && !binary.contains(key) && !brackets.contains(key)
    }

    /// A letter for a quantity, with its primes and subscript: "r", "C_0", "v_{0y}", "\theta".
    static func isSymbol(_ key: String) -> Bool {
        key.wholeMatch(of: #/([A-Za-z]|\\(alpha|beta|gamma|delta|Delta|theta|lambda|mu|pi|rho|sigma|tau|phi|varphi|omega|Omega|epsilon|varepsilon|eta|kappa|nu|xi|chi|psi))'*(_(\{[^{}]*\}|[^{}]))?/#) != nil
    }

    /// A number, or a fraction of numbers.
    static func isValue(_ key: String) -> Bool {
        key.wholeMatch(of: #/-?[0-9][0-9.,]*/#) != nil || key.wholeMatch(of: #/\\frac\{-?[0-9.,]+\}\{[0-9.,]+\}/#) != nil
    }

    /// Whether a piece that goes is struck out: a multiplication sign written or left out is
    /// only notation, so it just fades.
    static func strikes(_ token: Token) -> Bool { token.key != "\\times" }

    /// "symbol = value" in the old line: where the value was given, to fly from.
    static func origin(of value: String, for symbol: String, in rows: [Row]) -> Origin? {
        for (row, line) in rows.enumerated() {
            let keys = line.tokens.map(\.key)
            for index in keys.indices.dropFirst(2) where keys[index] == value && keys[index - 1] == "=" && keys[index - 2] == symbol {
                return Origin(row: row, index: index)
            }
        }
        return nil
    }

    /// "number", "1{,}628\,894" or "3.5": digits, with decimal marks and thin spaces between digits.
    private static func readNumber(_ characters: [Character], from start: Int) -> (String, Int) {
        var index = start, text = ""
        func digit(at position: Int) -> Bool { position < characters.count && isDigit(characters[position]) }
        while index < characters.count {
            if isDigit(characters[index]) {
                text.append(characters[index]); index += 1
            } else if String(characters[index..<min(index + 3, characters.count)]) == "{,}", digit(at: index + 3) {
                text += "{,}"; index += 3
            } else if characters[index] == "." || characters[index] == ",", digit(at: index + 1) {
                text.append(characters[index]); index += 1
            } else if characters[index] == "\\", index + 1 < characters.count, characters[index + 1] == ",", digit(at: index + 2) {
                text += "\\,"; index += 2
            } else {
                break
            }
        }
        return (text, index)
    }

    /// The name after a backslash: its letters, or the one sign that follows it ("\," "\{").
    private static func readCommand(_ characters: [Character], from start: Int) -> (String, Int) {
        var index = start + 1
        guard index < characters.count else { return ("", index) }
        guard characters[index].isLetter else { return (String(characters[index]), index + 1) }
        var name = ""
        while index < characters.count, characters[index].isLetter { name.append(characters[index]); index += 1 }
        return (name, index)
    }

    /// A braced group, braces included, balanced.
    private static func readGroup(_ characters: [Character], from start: Int) -> (String, Int) {
        var depth = 0, index = start
        while index < characters.count {
            if characters[index] == "{" { depth += 1 }
            if characters[index] == "}" { depth -= 1; if depth == 0 { break } }
            index += 1
        }
        let end = min(index, characters.count - 1)
        return (String(characters[start...end]), end + 1)
    }

    /// One argument: a braced group, a command, or one character.
    private static func readArgument(_ characters: [Character], from start: Int) -> (String, Int) {
        var index = start
        while index < characters.count, characters[index].isWhitespace { index += 1 }
        guard index < characters.count else { return ("", index) }
        if characters[index] == "{" { return readGroup(characters, from: index) }
        if characters[index] == "\\" {
            let (name, end) = readCommand(characters, from: index)
            return ("\\" + name, end)
        }
        return (String(characters[index]), index + 1)
    }

    // MARK: Diff

    /// The old line's tokens matched to the new line's: the longest common subsequence stays,
    /// a bracket group found again whole elsewhere moves as one, a piece found again out of order
    /// moves, and what is left between two kept pieces is replaced (both sides have pieces
    /// there), struck out (only the old) or new (only the new).
    static func diff(_ before: [Token], _ after: [Token]) -> [Change] {
        let n = before.count, m = after.count
        var table = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                table[i][j] = before[i].key == after[j].key ? table[i + 1][j + 1] + 1 : max(table[i + 1][j], table[i][j + 1])
            }
        }
        var pairs: [(Int, Int)] = []
        var i = 0, j = 0
        while i < n, j < m {
            if before[i].key == after[j].key { pairs.append((i, j)); i += 1; j += 1 }
            else if table[i + 1][j] >= table[i][j + 1] { i += 1 } else { j += 1 }
        }
        var looseBefore = Set(0..<n).subtracting(pairs.map(\.0)), looseAfter = Set(0..<m).subtracting(pairs.map(\.1))
        var moves: [Change] = []
        // A bracket group written again whole (factors swapped) travels as one, not piece by piece.
        for group in bracketGroups(before) where group.allSatisfy(looseBefore.contains) {
            let keys = group.map { before[$0].key }
            guard let start = (0...max(0, m - group.count)).first(where: { start in
                start + group.count <= m && group.indices.allSatisfy { looseAfter.contains(start + $0) && after[start + $0].key == keys[$0] }
            }) else { continue }
            for (offset, from) in group.enumerated() {
                moves.append(.move(from: from, to: start + offset))
                looseBefore.remove(from)
                looseAfter.remove(start + offset)
            }
        }
        for from in looseBefore.sorted() {
            guard let to = looseAfter.sorted().first(where: { after[$0].key == before[from].key }) else { continue }
            moves.append(.move(from: from, to: to))
            looseBefore.remove(from)
            looseAfter.remove(to)
        }
        var changes: [Change] = []
        var last = (-1, -1)
        for pair in pairs + [(n, m)] {
            let gone = looseBefore.filter { $0 > last.0 && $0 < pair.0 }.sorted()
            let new = looseAfter.filter { $0 > last.1 && $0 < pair.1 }.sorted()
            if let first = new.first, !gone.isEmpty {
                changes.append(.merge(from: gone, into: first))
                changes += new.dropFirst().map { .appear(to: $0) }
            } else {
                changes += gone.map { .cancel(from: $0) }
                changes += new.map { .appear(to: $0) }
            }
            if pair.0 < n { changes.append(.keep(from: pair.0, to: pair.1)) }
            last = pair
        }
        return changes + moves
    }

    /// Each "( … )" of a line (its closing bracket may carry a script), as the indices it spans.
    static func bracketGroups(_ tokens: [Token]) -> [[Int]] {
        var open: [Int] = [], groups: [[Int]] = []
        for (index, token) in tokens.enumerated() {
            if token.key == "(" { open.append(index) }
            else if token.key.hasPrefix(")"), let start = open.popLast() { groups.append(Array(start...index)) }
        }
        return groups.filter { $0.count >= 3 }
    }

    /// The diff read for what the step did. In each stretch the two lines don't share:
    /// another copy of a factor now taken out in front of a bracket gathers into it; a term and
    /// its opposite are struck out; several terms that become one combine; otherwise the old
    /// pieces are paired in order with the new ones, a letter becoming a number being a
    /// substitution (flown from its "letter = value" when `definitions` finds one).
    static func refine(
        _ changes: [Change], _ before: [Token], _ after: [Token], definitions: (_ symbol: String, _ value: String) -> Origin? = { _, _ in nil }
    ) -> [Change] {
        var stays: [String: [(from: Int, to: Int)]] = [:]
        for change in changes {
            if case .keep(let from, let to) = change { stays[after[to].key, default: []].append((from, to)) }
            if case .move(let from, let to) = change { stays[after[to].key, default: []].append((from, to)) }
        }
        func count(_ key: String, _ tokens: [Token]) -> Int { tokens.filter { $0.key == key }.count }
        /// The piece in the new line a copy gathers into: the same factor, now in front of a
        /// bracket, that was in another term of the old line (a sign between them).
        func gathersInto(_ a: Int) -> Int? {
            let key = before[a].key
            guard isOperand(key), count(key, before) > count(key, after) else { return nil }
            return stays[key]?.first { twin in
                let between = before[min(twin.from, a)...max(twin.from, a)].map(\.key)
                return twin.to + 1 < after.count && after[twin.to + 1].key == "(" && (between.contains("+") || between.contains("-"))
            }?.to
        }
        func gap(_ gone: [Int], _ new: [Int]) -> [Change] {
            var out: [Change] = []
            var gone = gone.filter { a in
                guard let into = gathersInto(a) else { return true }
                out.append(.gather(from: a, into: into))
                return false
            }
            // "+ k … − k": struck out together.
            var signed: [(sign: String, at: Int)] = []
            for a in gone where isOperand(before[a].key) {
                // A term of its own: a lone piece between signs.
                let previous = a > 0 ? before[a - 1].key : "=", next = a + 1 < before.count ? before[a + 1].key : "="
                guard binary.contains(next) || relations.contains(next) || next.hasPrefix(")") else { continue }
                if previous == "-", gone.contains(a - 1) { signed.append(("-", a)) }
                else if previous == "+" ? gone.contains(a - 1) : (relations.contains(previous) || previous == "(") { signed.append(("+", a)) }
            }
            var struck: Set<Int> = []
            for plus in signed where plus.sign == "+" && !struck.contains(plus.at) {
                guard let minus = signed.first(where: { $0.sign == "-" && !struck.contains($0.at) && before[$0.at].key == before[plus.at].key }) else { continue }
                for a in [plus.at, minus.at] {
                    struck.insert(a)
                    if a > 0, gone.contains(a - 1), binary.contains(before[a - 1].key) { struck.insert(a - 1) }
                }
            }
            if !struck.isEmpty, !new.isEmpty {
                out += struck.sorted().map { .cancel(from: $0) }
                gone.removeAll(where: struck.contains)
            }
            if gone.isEmpty { return out + new.map { .appear(to: $0) } }
            if new.isEmpty { return out + gone.map { .cancel(from: $0) } }
            if new.count == 1, gone.count >= 3, gone.contains(where: { binary.contains(before[$0].key) }) {
                return out + [.combine(from: gone, into: new[0])]
            }
            // "a t" given its values "2 \cdot 3": each letter its value, the sign now written comes in.
            let values = new.filter { isValue(after[$0].key) }
            if gone.count > 1, values.count == gone.count, gone.allSatisfy({ isSymbol(before[$0].key) }),
               new.allSatisfy({ isValue(after[$0].key) || after[$0].key == "\\times" }) {
                return out + zip(gone, values).map { a, b in
                    .substitute(from: [a], into: b, origin: definitions(before[a].key, after[b].key))
                } + new.filter { !values.contains($0) }.map { .appear(to: $0) }
            }
            let paired = min(gone.count, new.count)
            for k in 0..<paired {
                let from = k == paired - 1 ? Array(gone[k...]) : [gone[k]]
                let symbol = before[from[0]].key, value = after[new[k]].key
                if from.count == 1, isSymbol(symbol), isValue(value) {
                    out.append(.substitute(from: from, into: new[k], origin: definitions(symbol, value)))
                } else {
                    out.append(.merge(from: from, into: new[k]))
                }
            }
            return out + new.dropFirst(paired).map { .appear(to: $0) }
        }
        var refined: [Change] = []
        var index = 0
        while index < changes.count {
            switch changes[index] {
            case .merge(let gone, let first):
                // The merge stands for its stretch's first new piece; the appears right after it are the rest.
                var new = [first]
                index += 1
                while index < changes.count, case .appear(let to) = changes[index], to == new[new.count - 1] + 1 { new.append(to); index += 1 }
                refined += gap(gone, new)
            case .cancel:
                var gone: [Int] = []
                while index < changes.count, case .cancel(let from) = changes[index] { gone.append(from); index += 1 }
                refined += gap(gone, [])
            default:
                refined.append(changes[index])
                index += 1
            }
        }
        return refined
    }

    // MARK: Layout

    /// Pieces typeset one by one, side by side, must come to about the whole line's width:
    /// never wider than it (the line's own spacing is only added), and not much narrower.
    static func layoutAgrees(parts: Double, whole: Double) -> Bool {
        whole > 0 && parts > 0 && parts <= whole * 1.06 && parts >= whole * 0.7
    }

    /// How much of the line's spare width goes on each side of a piece: wide around a relation,
    /// medium around a sign between two terms, a little between any two pieces.
    static func spaceWeight(_ tokens: [Token], at index: Int) -> Double {
        let key = tokens[index].key
        if relations.contains(key) { return 5 }
        if binary.contains(key) {
            // A sign at the start or after an opening bracket or a relation is the number's own.
            guard index > 0 else { return 0.5 }
            let before = tokens[index - 1].key
            return before == "(" || before == "[" || relations.contains(before) || binary.contains(before) ? 0.5 : 4
        }
        return 0.5
    }

    /// The left edge of each piece: the space written before it (`fixed`) as it is, and the
    /// rest of the line's spare width (`whole` minus the pieces) shared by weight.
    static func positions(widths: [Double], weights: [Double], fixed: [Double]? = nil, whole: Double) -> [Double] {
        let fixed = fixed ?? Array(repeating: 0, count: widths.count)
        let spare = max(0, whole - widths.reduce(0, +) - fixed.reduce(0, +))
        // Each weight counts on both sides of its piece, except the line's two ends.
        var sides = weights.map { $0 * 2 }
        if !sides.isEmpty { sides[0] = weights[0]; sides[sides.count - 1] = weights[weights.count - 1] }
        if sides.count == 1 { sides[0] = 0 }
        let total = sides.reduce(0, +)
        let unit = total > 0 ? spare / total : 0
        var x = 0.0
        var lefts: [Double] = []
        for index in widths.indices {
            let before = index == 0 ? 0 : weights[index] * unit
            x += before + fixed[index]
            lefts.append(x)
            x += widths[index] + (index == widths.count - 1 ? 0 : weights[index] * unit)
        }
        return lefts
    }

    /// Where the rows of a block sit: each row's left edge, so the rows' columns line up (a row
    /// with no column starts at 0), and each row's baseline, the rows stacked with an even gap
    /// so the block is `height` tall.
    static func blockLayout(
        widths: [Double], columns: [Double?], ascents: [Double], descents: [Double], height: Double
    ) -> (lefts: [Double], baselines: [Double], width: Double) {
        let column = columns.compactMap { $0 }.max()
        let lefts = columns.map { own in column.flatMap { column in own.map { column - $0 } } ?? 0 }
        let used = zip(ascents, descents).map { $0 + $1 }.reduce(0, +)
        let gap = ascents.count > 1 ? max(0, (height - used) / Double(ascents.count - 1)) : 0
        var y = 0.0, baselines: [Double] = []
        for row in ascents.indices {
            baselines.append(y + ascents[row])
            y += ascents[row] + descents[row] + gap
        }
        let width = zip(lefts, widths).map { $0 + $1 }.max() ?? 0
        return (lefts, baselines, width)
    }

    // MARK: Timing

    /// The morph in three beats that never overlap on screen: what goes leaves (struck, lifted,
    /// faded) in the first part, what stays slides to its new place in the middle, what is new
    /// comes in last. A piece going and the piece replacing it are never both visible.
    enum Timing {
        /// What goes is fully gone by here.
        static let outEnd = 0.45
        /// What stays travels between these.
        static let travelStart = 0.4, travelEnd = 0.65
        /// What is new starts appearing here.
        static let inStart = 0.6

        /// Opacity of a piece that goes.
        static func outgoing(_ t: Double) -> Double { 1 - ease(span(t, 0, outEnd)) }
        /// Opacity of a piece that is new.
        static func incoming(_ t: Double) -> Double { ease(span(t, inStart, 1)) }
        /// How far a piece that stays (or moves) has travelled, 0...1.
        static func travel(_ t: Double) -> Double { ease(span(t, travelStart, travelEnd)) }
        /// The strike through a cancelled piece, drawn before it fades.
        static func strike(_ t: Double) -> Double { span(t, 0, outEnd * 0.5) }
        /// Upward lift of a piece that goes, as a share of the font size.
        static func lift(_ t: Double) -> Double { -0.35 * ease(span(t, 0, outEnd)) }
        /// Drop a new piece rises from, as a share of the font size (0 when in place).
        static func rise(_ t: Double) -> Double { 0.3 * (1 - incoming(t)) }
        /// How far terms worked out into one have closed in on its place, 0...1.
        static func closeIn(_ t: Double) -> Double { ease(span(t, 0, outEnd)) }
        /// Opacity of a factor's copy gathering into it: there until it arrives on its twin.
        static func gathering(_ t: Double) -> Double { 1 - span(t, travelEnd - 0.04, travelEnd) }
        /// How far a value flown from where it was given has gone, 0...1.
        static func fly(_ t: Double) -> Double { ease(span(t, inStart, 1)) }
        /// Opacity of that value: it lifts off its "letter = value" as the new pieces start.
        static func flying(_ t: Double) -> Double { span(t, inStart, inStart + 0.08) }
    }

    /// Each row worked out after the first takes this share of the first's time.
    static let stageShare = 0.8

    /// The morph's length in units of a one-stage morph.
    static func length(stages: Int) -> Double { 1 + stageShare * Double(max(stages - 1, 0)) }

    /// The whole morph's 0...1 as stage `stage`'s own 0...1: the stages play one after another.
    static func stageTime(_ t: Double, stage: Int, stages: Int) -> Double {
        guard stages > 1 else { return t }
        let total = length(stages: stages)
        let start = stage == 0 ? 0 : (1 + stageShare * Double(stage - 1)) / total
        let end = (1 + stageShare * Double(stage)) / total
        return span(t, start, end)
    }

    /// How many rows of a block are worked out one after another going from `source` to `target`
    /// (1 for a line that morphs or crossfades in one go).
    static func stages(from source: String, to target: String) -> Int {
        guard case .morph(let rows) = plan(from: source, to: target) else { return 1 }
        return (rows.map(\.stage).max() ?? 0) + 1
    }

    /// When each stage (row) of a morph plays, in seconds from its start. Stage `k` runs over
    /// `starts[k] ..< starts[k] + lengths[k]`; a stage past the last given plays with the last.
    struct Pacing: Equatable, Sendable {
        var starts: [Double]
        var lengths: [Double]

        /// The fixed rhythm with no voice to follow: each row after the first takes `stageShare`
        /// of the first's `stage` seconds, straight after the one above.
        static func even(stage: Double, stages: Int) -> Pacing {
            let count = max(stages, 1)
            let lengths = (0..<count).map { $0 == 0 ? stage : stage * stageShare }
            var starts: [Double] = [], at = 0.0
            for length in lengths { starts.append(at); at += length }
            return Pacing(starts: starts, lengths: lengths)
        }

        /// Seconds until the last stage has played.
        var total: Double { zip(starts, lengths).map { $0 + $1 }.max() ?? 0 }

        /// Stage `stage`'s own 0...1 at `seconds` into the morph.
        func stageTime(_ seconds: Double, stage: Int) -> Double {
            guard !starts.isEmpty, !lengths.isEmpty else { return 1 }
            let start = starts[min(stage, starts.count - 1)], length = lengths[min(stage, lengths.count - 1)]
            guard length > 0 else { return seconds >= start ? 1 : 0 }
            return min(max((seconds - start) / length, 0), 1)
        }
    }

    /// 0...1 eased in and out.
    static func ease(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// `t` mapped from `start...end` onto 0...1.
    static func span(_ t: Double, _ start: Double, _ end: Double) -> Double {
        min(max((t - start) / max(end - start, 0.0001), 0), 1)
    }
}

/// The view: `from` becoming `to` over `duration` from `started`, or held at `frozen` (snapshots).
/// At the end (and with Reduce Motion, a fade) it is the typeset line as `MathView` draws it.
struct EquationMorphView: View {
    let from: String
    let to: String
    /// The size asked for; drawn at `fontSize`, larger on a big screen's stage (`StageScale`).
    var nominalSize: CGFloat
    var started: Date
    /// One stage's seconds, when no `pacing` is given.
    var duration: Double
    /// Share (0...1) of the whole morph held still, for snapshots.
    var frozen: Double? = nil
    var alignment: Alignment = .leading
    /// When each row plays, in seconds from `started` (the lesson paces them to its voice);
    /// nil plays them at the fixed rhythm of `duration`.
    var pacing: EquationMorph.Pacing? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.stageScale) private var stageScale
    @State private var finished = false

    init(
        from: String, to: String, fontSize: CGFloat, started: Date, duration: Double, frozen: Double? = nil,
        alignment: Alignment = .leading, pacing: EquationMorph.Pacing? = nil
    ) {
        self.from = from
        self.to = to
        nominalSize = fontSize
        self.started = started
        self.duration = duration
        self.frozen = frozen
        self.alignment = alignment
        self.pacing = pacing
    }

    private var fontSize: CGFloat { nominalSize * stageScale }

    var body: some View {
        // The formulas inside are drawn at `fontSize` already.
        morph.environment(\.stageScale, 1)
    }

    @ViewBuilder
    private var morph: some View {
        let schedule = self.schedule
        Group {
            if let frozen {
                frame(at: min(max(frozen, 0), 1) * schedule.total, schedule)
            } else if finished {
                MathView(latex: to, fontSize: fontSize)
            } else {
                TimelineView(.animation) { context in
                    frame(at: context.date.timeIntervalSince(started), schedule)
                }
            }
        }
        .task(id: TaskKey(started: started, total: schedule.total)) {
            guard frozen == nil else { return }
            finished = false
            let left = schedule.total - Date().timeIntervalSince(started)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            if !Task.isCancelled { finished = true }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: LatexText.unicode(to)))
    }

    /// The wait for the end starts again when the voice moves a row later.
    private struct TaskKey: Equatable { var started: Date; var total: Double }

    /// The rows' timing. A crossfade (or reduced motion) is one stage: the first row's.
    private var schedule: EquationMorph.Pacing {
        let stages = reduceMotion ? 1 : (Self.prepared(from: from, to: to, fontSize: fontSize)?.stages ?? 1)
        guard let pacing else { return .even(stage: duration, stages: stages) }
        guard stages > 1 else { return EquationMorph.Pacing(starts: [0], lengths: [pacing.lengths.first ?? duration]) }
        return EquationMorph.Pacing(starts: Array(pacing.starts.prefix(stages)), lengths: Array(pacing.lengths.prefix(stages)))
    }

    @ViewBuilder private func frame(at seconds: Double, _ schedule: EquationMorph.Pacing) -> some View {
        if seconds >= schedule.total {
            MathView(latex: to, fontSize: fontSize)
        } else if !reduceMotion, let prepared = Self.prepared(from: from, to: to, fontSize: fontSize) {
            morph(prepared, seconds, schedule)
        } else {
            crossfade(schedule.stageTime(seconds, stage: 0))
        }
    }

    /// The plan and its layout for two lines, nil when they crossfade. Worked out once per pair
    /// of lines, not on every frame.
    struct Prepared {
        var rows: [EquationMorph.RowMorph]
        var laid: Laid
        var stages: Int { (rows.map(\.stage).max() ?? 0) + 1 }
    }

    private static var memo: [String: Prepared?] = [:]

    static func prepared(from: String, to: String, fontSize: CGFloat) -> Prepared? {
        let id = "\(fontSize)|\(from)|\(to)"
        if let known = memo[id] { return known }
        var result: Prepared?
        if drawnAsOneFormula(from), drawnAsOneFormula(to), case .morph(let rows) = EquationMorph.plan(from: from, to: to),
           let laid = Laid(from: from, to: to, fontSize: fontSize, rows: rows) {
            result = Prepared(rows: rows, laid: laid)
        }
        if memo.count > 64 { memo.removeAll() }
        memo[id] = result
        return result
    }

    /// Whether `MathView` draws the line as one typeset formula (not a table, words, or words with
    /// accents): only then do its pieces typeset one by one look like it.
    static func drawnAsOneFormula(_ latex: String) -> Bool {
        LatexText.tableRows(latex) == nil && !LatexText.isProse(latex) && LatexText.accentedTextPieces(MathView.withAccents(latex)) == nil
    }

    private func crossfade(_ t: Double) -> some View {
        let source = EquationMorph.lastRow(from)
        // One after the other: the old line is gone before the new one shows, never both at once.
        return ZStack(alignment: alignment) {
            if !source.trimmingCharacters(in: .whitespaces).isEmpty, Timing.outgoing(t) > 0 {
                MathView(latex: source, fontSize: fontSize)
                    .offset(y: reduceMotion ? 0 : fontSize * Timing.lift(t))
                    .opacity(Timing.outgoing(t))
            }
            MathView(latex: to, fontSize: fontSize)
                .offset(y: reduceMotion ? 0 : fontSize * Timing.rise(t))
                .opacity(Timing.incoming(t))
        }
        .frame(maxWidth: .infinity, alignment: alignment)
    }

    private func morph(_ prepared: Prepared, _ seconds: Double, _ schedule: EquationMorph.Pacing) -> some View {
        let laid = prepared.laid
        // Sized as the new line, where `MathView` will draw it: the last frame is the line itself.
        return ZStack(alignment: .topLeading) {
            ForEach(Array(prepared.rows.enumerated()), id: \.offset) { _, row in
                let t = schedule.stageTime(seconds, stage: row.stage)
                if let a = row.from, let b = row.to {
                    ForEach(Array(row.changes.enumerated()), id: \.offset) { _, change in
                        self.change(change, before: laid.before[a], after: laid.after[b], laid: laid, t: t)
                    }
                } else if let above = row.previous, let b = row.to, laid.after.indices.contains(above) {
                    // The row above stays; a copy of it comes down and becomes this row. Nothing
                    // leaves a copy, so it starts where the pieces start to travel.
                    if t > 0 {
                        let t = Timing.travelStart + (1 - Timing.travelStart) * t
                        ForEach(Array(row.changes.enumerated()), id: \.offset) { _, change in
                            self.change(change, before: laid.after[above], after: laid.after[b], laid: laid, t: t, copy: true)
                        }
                    }
                } else if let a = row.from {
                    // A row with no row after it leaves whole: lifted and faded, nothing struck.
                    ForEach(Array(laid.before[a].enumerated()), id: \.offset) { _, placed in
                        if Timing.outgoing(t) > 0 { leaving(placed, t) }
                    }
                } else if let b = row.to {
                    ForEach(Array(laid.after[b].enumerated()), id: \.offset) { _, placed in arriving(placed, t, fromAbove: row.stage > 0) }
                }
            }
        }
        // Tall enough for every piece drawn, so nothing below the line is drawn over.
        .frame(width: laid.width, height: laid.extent, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: alignment)
    }

    private typealias Timing = EquationMorph.Timing

    /// A copy (`copy`) is of a row that stays: what goes from it is not drawn (the row itself
    /// stays), and what is new drops in from the row above.
    @ViewBuilder private func change(
        _ change: EquationMorph.Change, before: [Laid.Placed], after: [Laid.Placed], laid: Laid, t: Double, copy: Bool = false
    ) -> some View {
        let travel = Timing.travel(t), outgoing = copy ? 0 : Timing.outgoing(t)
        // A copy shows as it comes away from the row it copies, never doubled over it.
        let separated = copy ? EquationMorph.span(travel, 0.45, 0.75) : 1
        switch change {
        case .keep(let a, let b):
            // Stays put while the others go, then slides into its place before the new ones come.
            piece(before[a], x: lerp(before[a].x, after[b].x, travel), y: lerp(before[a].y, after[b].y, travel))
                .opacity(separated)
        case .move(let a, let b):
            // Lifted over the pieces it passes.
            piece(before[a], x: lerp(before[a].x, after[b].x, travel), y: lerp(before[a].y, after[b].y, travel) - sin(.pi * travel) * fontSize * 0.45)
                .opacity(separated)
        case .gather(let a, let b):
            // The factor's other copy travels into the one in front of the bracket, arcing over the
            // terms between, and is gone as it lands on it.
            if Timing.gathering(t) > 0 {
                piece(before[a], x: lerp(before[a].x, after[b].x, travel), y: lerp(before[a].y, after[b].y, travel) - sin(.pi * travel) * fontSize * 0.45)
                    .opacity(Timing.gathering(t) * separated)
            }
        case .cancel(let a):
            if outgoing > 0 {
                let lift = fontSize * Timing.lift(t)
                if before[a].strikes {
                    piece(before[a], x: before[a].x, y: before[a].y + lift)
                        .overlay(alignment: .topLeading) { strike(before[a], drawn: Timing.strike(t)).offset(y: lift) }
                        .opacity(outgoing)
                } else {
                    leaving(before[a], t)
                }
            }
        case .merge(let gone, let b):
            // The old pieces leave where they are; the new one comes only once they are gone.
            if outgoing > 0 {
                ForEach(gone, id: \.self) { a in leaving(before[a], t) }
            }
            arriving(after[b], t, fromAbove: copy)
        case .combine(let gone, let b):
            // The terms close in on the place of what they come to, fading; then it comes in.
            // From a row that stays, only the result comes down: its terms stay where they are.
            let shown = copy ? 0 : Timing.outgoing(t)
            if shown > 0 {
                let centre = after[b].x + after[b].width / 2
                ForEach(gone, id: \.self) { a in
                    piece(before[a], x: lerp(before[a].x, centre - before[a].width / 2, Timing.closeIn(t)), y: lerp(before[a].y, after[b].y, Timing.closeIn(t)))
                        .opacity(shown)
                }
            }
            arriving(after[b], t, fromAbove: copy)
        case .substitute(let gone, let b, let origin):
            if outgoing > 0 {
                ForEach(gone, id: \.self) { a in leaving(before[a], t) }
            }
            if let origin, laid.before.indices.contains(origin.row), laid.before[origin.row].indices.contains(origin.index) {
                // The value lifts off where it was given and flies into the letter's place.
                let source = laid.before[origin.row][origin.index], fly = Timing.fly(t)
                if Timing.flying(t) > 0 {
                    piece(after[b], x: lerp(source.x, after[b].x, fly), y: lerp(source.y, after[b].y, fly) - sin(.pi * fly) * fontSize * 0.6)
                        .opacity(Timing.flying(t))
                }
            } else {
                // The value drops into the letter's place from above.
                piece(after[b], x: after[b].x, y: after[b].y - fontSize * Timing.rise(t)).opacity(Timing.incoming(t))
            }
        case .appear(let b):
            arriving(after[b], t, fromAbove: copy)
        }
    }

    private func leaving(_ placed: Laid.Placed, _ t: Double) -> some View {
        piece(placed, x: placed.x, y: placed.y + fontSize * Timing.lift(t)).opacity(Timing.outgoing(t))
    }

    /// Rises into place; a row worked out from the one above drops into place from it instead.
    private func arriving(_ placed: Laid.Placed, _ t: Double, fromAbove: Bool = false) -> some View {
        piece(placed, x: placed.x, y: placed.y + fontSize * Timing.rise(t) * (fromAbove ? -1 : 1)).opacity(Timing.incoming(t))
    }

    /// The one mark of the morph: a hand-drawn line through what goes, in the accent.
    private func strike(_ placed: Laid.Placed, drawn: Double) -> some View {
        Path { path in
            let y = placed.y + placed.baseline - placed.height * 0.28
            path.move(to: CGPoint(x: placed.x - 2, y: y + 2))
            path.addLine(to: CGPoint(x: placed.x + placed.width + 2, y: y - 2))
        }
        .trim(from: 0, to: drawn)
        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    private func piece(_ placed: Laid.Placed, x: CGFloat, y: CGFloat) -> some View {
        Image(nsImage: placed.image)
            .frame(width: placed.width, height: placed.height)
            .offset(x: x, y: y)
            .shadow(color: .black.opacity(0.7), radius: 4)
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * CGFloat(t) }

    /// Both lines' pieces typeset and placed row by row, in the new line's frame (its typeset
    /// image from the top left); nil when they would not look like the typeset lines (then the
    /// lines crossfade). The old line is placed so the first pair of rows share a baseline, and
    /// their alignment columns (two blocks) or left edges line up.
    struct Laid {
        struct Placed {
            var image: NSImage
            var x: CGFloat
            /// The piece's top.
            var y: CGFloat
            var width: CGFloat
            var height: CGFloat
            /// From the piece's top down to its baseline.
            var baseline: CGFloat
            /// Struck out if it goes (see `EquationMorph.strikes`).
            var strikes = true
        }
        var before: [[Placed]]
        var after: [[Placed]]
        var width: CGFloat
        var height: CGFloat
        /// The bottom of everything drawn: the new line's height, or lower where the old line's
        /// pieces reach further down.
        var extent: CGFloat {
            (before + after).joined().reduce(height) { max($0, $1.y + $1.height) }
        }

        init?(from: String, to: String, fontSize: CGFloat, rows morphs: [EquationMorph.RowMorph]) {
            #if canImport(SwiftMath)
            func typeset(_ latex: String) -> MathLabel.Typeset? {
                MathLabel.render(MathView.resolvingColors(LatexText.normalized(latex)), fontSize: fontSize)
            }
            struct Side {
                var rows: [[Placed]]
                var lefts: [CGFloat]
                var baselines: [CGFloat]
                var columns: [CGFloat?]
                var width: CGFloat
                var height: CGFloat
            }
            func side(_ latex: String) -> Side? {
                guard let rows = EquationMorph.rows(latex), !rows.isEmpty, let whole = typeset(latex) else { return nil }
                var laidRows: [[Placed]] = [], widths: [Double] = [], columns: [Double?] = [], ascents: [Double] = [], descents: [Double] = []
                for row in rows {
                    guard let set = rows.count == 1 ? whole : typeset(row.latex) else { return nil }
                    var sets: [MathLabel.Typeset] = []
                    for token in row.tokens {
                        guard let piece = typeset(token.latex) else { return nil }
                        sets.append(piece)
                    }
                    let widthsOfPieces = sets.map { Double($0.image.size.width) }
                    let fixed = row.tokens.map { $0.spaceBefore * Double(fontSize) }
                    let rowWidth = Double(set.image.size.width)
                    guard EquationMorph.layoutAgrees(parts: widthsOfPieces.reduce(0, +) + fixed.reduce(0, +), whole: rowWidth) else { return nil }
                    var lefts = EquationMorph.positions(
                        widths: widthsOfPieces, weights: row.tokens.indices.map { EquationMorph.spaceWeight(row.tokens, at: $0) }, fixed: fixed, whole: rowWidth
                    )
                    // Each piece goes where the typeset row draws it (found by its ink near where the
                    // spacing puts it), so nothing shifts as the pieces fade and the row takes over.
                    var tops = sets.map { -$0.baseline }
                    if let rowInk = Ink(set.image) {
                        for index in sets.indices {
                            guard let ink = Ink(sets[index].image),
                                  let found = rowInk.locate(ink, near: CGPoint(x: lefts[index], y: set.baseline + tops[index]), reach: fontSize * 0.5)
                            else { continue }
                            lefts[index] = Double(found.x)
                            tops[index] = found.y - set.baseline
                        }
                    }
                    // Placed on the row's baseline at y = 0.
                    laidRows.append(row.tokens.indices.map { index in
                        let set = sets[index]
                        return Placed(
                            image: set.image, x: CGFloat(lefts[index]), y: tops[index], width: set.image.size.width, height: set.image.size.height,
                            baseline: set.baseline, strikes: EquationMorph.strikes(row.tokens[index])
                        )
                    })
                    widths.append(rowWidth)
                    columns.append(row.column.map { $0 < lefts.count ? lefts[$0] : rowWidth })
                    ascents.append(Double(set.baseline))
                    descents.append(Double(set.image.size.height - set.baseline))
                }
                let wholeHeight = Double(whole.image.size.height)
                let block = rows.count == 1
                    ? (lefts: [0.0], baselines: [Double(whole.baseline)], width: widths[0])
                    : EquationMorph.blockLayout(widths: widths, columns: columns, ascents: ascents, descents: descents, height: wholeHeight)
                // A block laid out row by row must come to the block's own width.
                let wholeWidth = Double(whole.image.size.width)
                guard block.width <= wholeWidth * 1.08, block.width >= wholeWidth * 0.85 else { return nil }
                var placedRows = laidRows.indices.map { row in
                    laidRows[row].map { placed in
                        var placed = placed
                        placed.x += CGFloat(block.lefts[row])
                        placed.y += CGFloat(block.baselines[row])
                        return placed
                    }
                }
                var lefts = block.lefts.map { CGFloat($0) }, baselines = block.baselines.map { CGFloat($0) }
                var blockColumns = zip(columns, block.lefts).map { column, left in column.map { CGFloat($0 + left) } }
                // The block is drawn typeset whole before and after the move, and its rows do not sit
                // quite where they sit typeset one by one: each row is moved onto its ink in the whole.
                if rows.count > 1, let fits = Ink.rowFits(whole: whole.image, rows: placedRows) {
                    for (row, fit) in fits.enumerated() {
                        placedRows[row] = placedRows[row].map { placed in
                            var placed = placed
                            placed.x = fit.x(placed.x)
                            placed.y += fit.dy
                            return placed
                        }
                        lefts[row] = fit.x(lefts[row])
                        baselines[row] += fit.dy
                        blockColumns[row] = blockColumns[row].map(fit.x)
                    }
                }
                return Side(
                    rows: placedRows, lefts: lefts, baselines: baselines, columns: blockColumns,
                    width: CGFloat(wholeWidth), height: CGFloat(wholeHeight)
                )
            }
            guard let old = side(from), let new = side(to),
                  let anchor = morphs.first(where: { $0.from != nil && $0.to != nil }), let a = anchor.from, let b = anchor.to,
                  old.rows.indices.contains(a), new.rows.indices.contains(b) else { return nil }
            let twoBlocks = old.rows.count > 1 && new.rows.count > 1
            let dx: CGFloat
            if twoBlocks, let oldColumn = old.columns[a], let newColumn = new.columns[b] {
                dx = newColumn - oldColumn
            } else {
                dx = new.lefts[b] - old.lefts[a]
            }
            let dy = new.baselines[b] - old.baselines[a]
            before = old.rows.map { $0.map { placed in var placed = placed; placed.x += dx; placed.y += dy; return placed } }
            after = new.rows
            width = new.width
            height = new.height
            #else
            return nil
            #endif
        }
    }
}

extension EquationMorphView {
    /// Where a typeset image has ink, read from its pixels.
    struct Ink {
        /// Ink bounds of one row: left and right edges, top and bottom, in points.
        struct Bounds: Equatable { var left, right, top, bottom: CGFloat }

        /// How a row laid out piece by piece is moved onto the row in the whole block: its pieces'
        /// left edges stretched from its own ink span onto the whole's, then shifted down by `dy`.
        struct Fit: Equatable {
            var from: (left: CGFloat, right: CGFloat)
            var to: (left: CGFloat, right: CGFloat)
            var dy: CGFloat
            func x(_ x: CGFloat) -> CGFloat {
                let span = from.right - from.left
                guard span > 1 else { return x + to.left - from.left }
                return to.left + (x - from.left) * (to.right - to.left) / span
            }
            static func == (a: Fit, b: Fit) -> Bool {
                a.from == b.from && a.to == b.to && a.dy == b.dy
            }
        }

        static let scale: CGFloat = 2
        let width: Int, height: Int
        private let alpha: [UInt8]

        init?(_ image: NSImage) {
            let width = Int((image.size.width * Self.scale).rounded(.up)), height = Int((image.size.height * Self.scale).rounded(.up))
            guard width > 0, height > 0 else { return nil }
            var alpha = [UInt8](repeating: 0, count: width * height)
            let drawn = alpha.withUnsafeMutableBytes { buffer -> Bool in
                guard let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
                ) else { return false }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                let rect = CGRect(x: 0, y: 0, width: image.size.width * Self.scale, height: image.size.height * Self.scale)
                // The formula's own drawing: an NSImage reuses a bitmap it cached on an earlier draw
                // (another scale, or a headless context that drew it blank), and its ink is not this one's.
                if let rep = image.representations.first(where: { $0 is NSCustomImageRep }) {
                    rep.draw(in: rect)
                } else {
                    image.draw(in: rect)
                }
                NSGraphicsContext.restoreGraphicsState()
                return true
            }
            guard drawn else { return nil }
            self.width = width
            self.height = height
            self.alpha = alpha
        }

        /// Whether pixel (x, y), y from the top, is inked.
        func inked(_ x: Int, _ y: Int) -> Bool { alpha[y * width + x] > 60 }

        /// Ink bounds within the horizontal band `top..<bottom` (points from the top), nil when blank.
        func bounds(top: CGFloat = 0, bottom: CGFloat = .infinity) -> Bounds? {
            let y0 = max(0, Int(max(0, top) * Self.scale)), y1 = min(height, Int((min(bottom, CGFloat(height)) * Self.scale).rounded(.up)))
            var left = Int.max, right = -1, upper = Int.max, lower = -1
            if y0 < y1 {
                for y in y0..<y1 {
                    for x in 0..<width where inked(x, y) {
                        left = min(left, x); right = max(right, x); upper = min(upper, y); lower = max(lower, y)
                    }
                }
            }
            guard right >= 0 else { return nil }
            let s = Self.scale
            return Bounds(left: CGFloat(left) / s, right: CGFloat(right + 1) / s, top: CGFloat(upper) / s, bottom: CGFloat(lower + 1) / s)
        }

        /// The inked pixels, as (x, y) from the top-left.
        var inkedPixels: [(x: Int, y: Int)] {
            var pixels: [(x: Int, y: Int)] = []
            for y in 0..<height { for x in 0..<width where inked(x, y) { pixels.append((x, y)) } }
            return pixels
        }

        /// Where `piece` is drawn in this image: its top-left, in points, within `reach` of `near`,
        /// where (nearly) all its ink lands on ink here; the nearest of the best. Nil when it is
        /// not found there.
        func locate(_ piece: Ink, near: CGPoint, reach: CGFloat) -> CGPoint? {
            let pixels = piece.inkedPixels
            guard !pixels.isEmpty else { return nil }
            let s = Self.scale
            let x0 = Int((near.x * s).rounded()), y0 = Int((near.y * s).rounded())
            let r = Int((reach * s).rounded(.up))
            func hits(_ dx: Int, _ dy: Int) -> Int {
                var count = 0
                for pixel in pixels {
                    let x = pixel.x + dx, y = pixel.y + dy
                    if x >= 0, y >= 0, x < width, y < height, inked(x, y) { count += 1 }
                }
                return count
            }
            // Across first, on the line it was laid on; then up and down; then across again, finely.
            func best(_ candidates: [(Int, Int)], from origin: (Int, Int)) -> (offset: (Int, Int), hits: Int) {
                var found = (offset: origin, hits: -1), distance = Int.max
                for (dx, dy) in candidates {
                    let score = hits(dx, dy), away = abs(dx - origin.0) + abs(dy - origin.1)
                    if score > found.hits || (score == found.hits && away < distance) { found = ((dx, dy), score); distance = away }
                }
                return found
            }
            var at = best((-r...r).map { (x0 + $0, y0) }, from: (x0, y0)).offset
            at = best((-(r / 2)...(r / 2)).map { (at.0, y0 + $0) }, from: at).offset
            let found = best((-2...2).flatMap { dx in (-1...1).map { (at.0 + dx, at.1 + $0) } }, from: at)
            guard Double(found.hits) >= Double(pixels.count) * 0.85 else { return nil }
            return CGPoint(x: CGFloat(found.offset.0) / s, y: CGFloat(found.offset.1) / s)
        }

        /// Ink bounds of pieces placed in a frame (each at its x, y), nil when none has ink.
        static func bounds(of pieces: [Laid.Placed]) -> Bounds? {
            let all = pieces.compactMap { piece in
                Ink(piece.image)?.bounds().map {
                    Bounds(left: piece.x + $0.left, right: piece.x + $0.right, top: piece.y + $0.top, bottom: piece.y + $0.bottom)
                }
            }
            guard let first = all.first else { return nil }
            return all.dropFirst().reduce(first) {
                Bounds(left: min($0.left, $1.left), right: max($0.right, $1.right), top: min($0.top, $1.top), bottom: max($0.bottom, $1.bottom))
            }
        }

        /// Each row's fit onto the whole block: found in the band between the rows laid out
        /// above and below it. Nil when a row has no ink there, or would move by more than a
        /// small slip (then the layout is not the same block and stays as it is).
        static func rowFits(whole image: NSImage, rows: [[Laid.Placed]]) -> [Fit]? {
            guard let whole = Ink(image) else { return nil }
            let laid = rows.map { bounds(of: $0) }
            guard laid.allSatisfy({ $0 != nil }) else { return nil }
            let own = laid.compactMap { $0 }
            var fits: [Fit] = []
            for (row, bounds) in own.enumerated() {
                let top = row == 0 ? 0 : (own[row - 1].bottom + bounds.top) / 2
                let bottom = row == own.count - 1 ? CGFloat.infinity : (bounds.bottom + own[row + 1].top) / 2
                guard let found = whole.bounds(top: top, bottom: bottom) else { return nil }
                let fit = Fit(
                    from: (bounds.left, bounds.right), to: (found.left, found.right),
                    dy: ((found.top + found.bottom) - (bounds.top + bounds.bottom)) / 2
                )
                let slip = max(abs(found.left - bounds.left), abs(found.right - bounds.right), abs(fit.dy))
                guard slip < max(12, (bounds.bottom - bounds.top) * 0.6) else { return nil }
                fits.append(fit)
            }
            return fits
        }
    }
}
