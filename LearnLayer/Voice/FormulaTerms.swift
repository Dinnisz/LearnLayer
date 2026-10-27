//
//  FormulaTerms.swift
//  LearnLayer
//

import Foundation

/// A box in a formula or a graph, origin at the top left, y growing downward.
nonisolated struct MarkRect: Equatable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

/// One symbol in a formula, including its subscript. `v_0` is base `v`, sub `0`.
nonisolated struct FormulaAtom: Equatable, Sendable {
    var base: String
    var sub: String?
    var sup: String?
    var rect: MarkRect
    /// UTF-16 offsets of the symbol and its scripts in `FormulaTerms.stripped(latex)`.
    var source: Range<Int> = 0..<0
}

/// Where a spoken symbol sits inside LaTeX, so a highlight can land on it.
/// The boxes are an estimate from the LaTeX alone; the typeset ink replaces them on screen.
nonisolated enum FormulaTerms {
    static func atoms(in latex: String, fontSize: Double = 20) -> [FormulaAtom] {
        layout(strip(latex), offset: 0, fontSize: fontSize, x: 0, y: 0).atoms
    }

    static func bounds(in latex: String, fontSize: Double = 20) -> MarkRect {
        let placed = layout(strip(latex), offset: 0, fontSize: fontSize, x: 0, y: 0)
        return MarkRect(x: 0, y: 0, width: max(placed.width, fontSize), height: max(placed.height, fontSize))
    }

    /// The LaTeX the atom offsets count in: without `$`, `\(` and `\)`.
    static func stripped(_ latex: String) -> String { strip(latex) }

    /// The first symbol that is `term`. `v0`, `v_0`, and `v_{0}` are the same symbol.
    /// A bare `a` does not match the `a` inside `\alpha` or `v_0`.
    static func box(for term: String, in latex: String, fontSize: Double = 20) -> MarkRect? {
        guard let index = atomIndex(for: term, in: latex) else { return nil }
        return atoms(in: latex, fontSize: fontSize)[index].rect
    }

    /// Position of that symbol in `atoms(in:)`. A Greek letter is the same symbol
    /// written `ω` or `\omega`; `Δ` and `δ` are told apart when both are there.
    static func atomIndex(for term: String, in latex: String) -> Int? {
        if let index = directIndex(for: term, in: latex) { return index }
        return spokenIndex(for: term, in: latex)
    }

    /// Operators and numbers as they are said, and the atoms that write them: "integral" is
    /// `\int`, "seno" is `\sin`, "dois" is `2`. Scripts do not matter: the integral from 0 to T
    /// is still the integral.
    static func spokenIndex(for term: String, in latex: String) -> Int? {
        let word = cleaned(term).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        guard let names = spokenSymbols[word] else { return nil }
        let atoms = atoms(in: latex)
        for name in names {
            if let index = atoms.firstIndex(where: { $0.base.lowercased() == name }) { return index }
        }
        return nil
    }

    private static let spokenSymbols: [String: [String]] = [
        "seno": ["sin"], "sen": ["sin"], "sine": ["sin"],
        "cosseno": ["cos"], "coseno": ["cos"], "cosine": ["cos"],
        "tangente": ["tan"], "tangent": ["tan"],
        "logaritmo": ["log", "ln"], "logarithm": ["log", "ln"],
        "integral": ["int", "oint"], "somatorio": ["sum"], "sumatorio": ["sum"], "summation": ["sum"], "soma": ["sum"],
        "limite": ["lim"], "limit": ["lim"], "infinito": ["infty"], "infinity": ["infty"],
        "vezes": ["cdot", "times"], "times": ["times", "cdot"], "produto": ["cdot", "times"],
        "parcial": ["partial"], "gradiente": ["nabla"], "nabla": ["nabla"],
        "zero": ["0"], "dois": ["2"], "duas": ["2"], "two": ["2"], "dos": ["2"],
        "tres": ["3"], "three": ["3"], "quatro": ["4"], "four": ["4"], "cuatro": ["4"],
        "cinco": ["5"], "five": ["5"], "seis": ["6"], "six": ["6"], "sete": ["7"], "seven": ["7"], "siete": ["7"],
        "oito": ["8"], "eight": ["8"], "ocho": ["8"], "nove": ["9"], "nine": ["9"], "nueve": ["9"],
        "dez": ["10"], "ten": ["10"], "diez": ["10"],
    ]

    private static func directIndex(for term: String, in latex: String) -> Int? {
        let want = key(term)
        guard !want.base.isEmpty else { return nil }
        let atoms = atoms(in: latex)
        let exact = greekName(of: cleaned(term).split(separator: "_").first.map(String.init) ?? "")
        if let exact, let index = atoms.firstIndex(where: { greekName(of: $0.base) == exact && $0.sub == want.sub }) {
            return index
        }
        return atoms.firstIndex { atom in
            (greekName(of: atom.base) ?? atom.base).lowercased() == want.base && atom.sub == want.sub
        }
    }

    /// Greek letters as the model and the page write them, and as LaTeX names them.
    static let greekLetters: [Character: String] = [
        "α": "alpha", "β": "beta", "γ": "gamma", "Γ": "Gamma", "δ": "delta", "Δ": "Delta", "ε": "epsilon",
        "ζ": "zeta", "η": "eta", "θ": "theta", "Θ": "Theta", "ι": "iota", "κ": "kappa", "λ": "lambda",
        "Λ": "Lambda", "μ": "mu", "ν": "nu", "ξ": "xi", "π": "pi", "Π": "Pi", "ρ": "rho", "σ": "sigma",
        "Σ": "Sigma", "τ": "tau", "φ": "phi", "Φ": "Phi", "χ": "chi", "ψ": "psi", "Ψ": "Psi", "ω": "omega", "Ω": "Omega",
    ]

    /// The LaTeX name of a Greek letter written `ω`, `omega`, `varphi`, or as it is
    /// said ("ómega", "teta", "alfa"); nil for anything else. A said name is lower case.
    static func greekName(of base: String) -> String? {
        if base.count == 1, let first = base.first, let name = greekLetters[first] { return name }
        let plain = base.hasPrefix("var") ? String(base.dropFirst(3)) : base
        if greekLetters.values.contains(plain) { return plain }
        let folded = plain.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        if let said = saidGreek[folded] { return said }
        return greekLetters.values.contains(folded) ? folded : nil
    }

    /// Greek letters as Portuguese, Spanish and English speech spells them.
    private static let saidGreek: [String: String] = [
        "alfa": "alpha", "gama": "gamma", "teta": "theta", "tita": "theta", "capa": "kappa", "lamda": "lambda",
        "mi": "mu", "miu": "mu", "ni": "nu", "niu": "nu", "csi": "xi", "ksi": "xi", "ro": "rho", "fi": "phi",
        "qui": "chi", "ji": "chi", "ipsilon": "upsilon",
    ]

    /// The atoms one symbol stands for, in order: `a`, `v_0`, `ω` is one atom; `Δt`
    /// is the Δ and the t written together, at the place they are written together,
    /// not the first Δ. Nil when the formula has no such symbol.
    static func symbolAtoms(for term: String, in latex: String) -> [Int]? {
        if let index = atomIndex(for: term, in: latex) { return [index] }
        let name = cleaned(term)
        let atoms = atoms(in: latex)
        var letters: [String] = []
        var rest = Substring(name)
        while let first = rest.first {
            if let greek = greekLetters.values.sorted(by: { $0.count > $1.count }).first(where: { rest.hasPrefix($0) }) {
                letters.append(greek)
                rest = rest.dropFirst(greek.count)
            } else {
                letters.append(greekLetters[first] ?? String(first))
                rest = rest.dropFirst()
            }
        }
        guard letters.count > 1, letters.count <= atoms.count else { return nil }
        for start in 0...(atoms.count - letters.count) {
            let slice = atoms[start..<(start + letters.count)]
            guard slice.allSatisfy({ $0.sub == nil }) else { continue }
            let matches = zip(slice, letters).allSatisfy { atom, letter in
                (greekName(of: atom.base) ?? atom.base) == letter
            }
            if matches { return Array(start..<(start + letters.count)) }
        }
        return nil
    }

    /// The single character a symbol shows: `\Delta` is `Δ`, `a` is `a`. Nil for a longer name.
    static func glyphCharacter(of base: String) -> Character? {
        if base.count == 1 { return base.first }
        guard let name = greekName(of: base) else { return nil }
        return greekLetters.first { $0.value == name }?.key
    }

    private static func cleaned(_ term: String) -> String {
        var text = term.trimmingCharacters(in: .whitespacesAndNewlines)
        for mark in ["$", "\\", "{", "}", " "] { text = text.replacingOccurrences(of: mark, with: "") }
        return text
    }

    static func key(_ term: String) -> (base: String, sub: String?) {
        var text = term.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: "$", with: "")
        text = text.replacingOccurrences(of: "\\", with: "")
        text = text.replacingOccurrences(of: "{", with: "")
        text = text.replacingOccurrences(of: "}", with: "")
        text = text.replacingOccurrences(of: " ", with: "")
        guard !text.isEmpty else { return ("", nil) }
        if let mark = text.firstIndex(of: "_") {
            let base = String(text[..<mark])
            let sub = String(text[text.index(after: mark)...])
            return ((greekName(of: base) ?? base).lowercased(), sub.isEmpty ? nil : sub)
        }
        if let name = greekName(of: text) { return (name.lowercased(), nil) }
        let scalars = Array(text)
        if let digit = scalars.firstIndex(where: \.isNumber), digit > 0, scalars[digit...].allSatisfy(\.isNumber) {
            return (String(scalars[..<digit]).lowercased(), String(scalars[digit...]))
        }
        return (text.lowercased(), nil)
    }

    private static func strip(_ latex: String) -> String {
        latex.replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "\\(", with: "")
            .replacingOccurrences(of: "\\)", with: "")
    }

    private static func layout(
        _ source: String, offset: Int, fontSize: Double, x: Double, y: Double
    ) -> (atoms: [FormulaAtom], width: Double, height: Double) {
        var atoms: [FormulaAtom] = []
        var cursor = x
        var height = fontSize
        var index = source.startIndex
        func at(_ position: String.Index) -> Int { offset + source.utf16.distance(from: source.startIndex, to: position) }
        func groupOffset(_ open: String.Index) -> Int {
            open < source.endIndex && source[open] == "{" ? at(open) + 1 : at(open)
        }
        func spanned(_ atom: inout FormulaAtom, from start: String.Index) {
            atom.source = at(start)..<at(index)
        }
        while index < source.endIndex {
            let character = source[index]
            if character.isWhitespace {
                index = source.index(after: index)
                continue
            }
            if character == "\\" {
                let start = index
                let commandStart = source.index(after: index)
                var commandEnd = commandStart
                while commandEnd < source.endIndex, source[commandEnd].isLetter { commandEnd = source.index(after: commandEnd) }
                let command = String(source[commandStart..<commandEnd])
                index = commandEnd
                if command == "frac" {
                    let numeratorAt = groupOffset(index)
                    let numerator = readGroup(&index, source)
                    let denominatorAt = groupOffset(index)
                    let denominator = readGroup(&index, source)
                    let top = layout(numerator, offset: numeratorAt, fontSize: fontSize * 0.72, x: cursor, y: y)
                    let bottom = layout(denominator, offset: denominatorAt, fontSize: fontSize * 0.72, x: cursor, y: y + fontSize * 0.85)
                    atoms.append(contentsOf: top.atoms)
                    atoms.append(contentsOf: bottom.atoms)
                    cursor += max(top.width, bottom.width) + fontSize * 0.15
                    height = max(height, fontSize * 1.7)
                    continue
                }
                if wrappers.contains(command) {
                    if command == "sqrt", index < source.endIndex, source[index] == "[" {
                        while index < source.endIndex, source[index] != "]" { index = source.index(after: index) }
                        if index < source.endIndex { index = source.index(after: index) }
                    }
                    let lead = command == "sqrt" ? fontSize * 0.7 : 0
                    let innerAt = groupOffset(index)
                    let group = readGroup(&index, source)
                    let inner = layout(group, offset: innerAt, fontSize: fontSize, x: cursor + lead, y: y)
                    atoms.append(contentsOf: inner.atoms)
                    cursor += lead + inner.width + fontSize * 0.08
                    height = max(height, inner.height + (command == "sqrt" ? fontSize * 0.2 : 0))
                    continue
                }
                if command.isEmpty || ["left", "right", "big", "Big"].contains(command) {
                    if index < source.endIndex, "()[]|.".contains(source[index]) { index = source.index(after: index) }
                    continue
                }
                if [",", ";", ":", "!", " ", "quad", "qquad"].contains(command) {
                    cursor += fontSize * (command.hasPrefix("q") ? 0.8 : 0.25)
                    continue
                }
                var atom = atom(command, x: cursor, y: y, fontSize: fontSize)
                attachScripts(to: &atom, index: &index, source: source, fontSize: fontSize)
                spanned(&atom, from: start)
                atoms.append(atom)
                cursor += atom.rect.width + fontSize * 0.08
                height = max(height, atom.rect.height)
                continue
            }
            if character == "{" {
                let innerAt = groupOffset(index)
                let group = readGroup(&index, source)
                let inner = layout(group, offset: innerAt, fontSize: fontSize, x: cursor, y: y)
                atoms.append(contentsOf: inner.atoms)
                cursor += inner.width
                height = max(height, inner.height)
                continue
            }
            if character == "}" {
                index = source.index(after: index)
                continue
            }
            if "=_+-*/()[]".contains(character) {
                cursor += fontSize * 0.42
                index = source.index(after: index)
                continue
            }
            if character.isNumber {
                let start = index
                var end = index
                while end < source.endIndex, source[end].isNumber { end = source.index(after: end) }
                var atom = atom(String(source[index..<end]), x: cursor, y: y, fontSize: fontSize)
                index = end
                attachScripts(to: &atom, index: &index, source: source, fontSize: fontSize)
                spanned(&atom, from: start)
                atoms.append(atom)
                cursor += atom.rect.width + fontSize * 0.08
                height = max(height, atom.rect.height)
                continue
            }
            if character.isLetter {
                let start = index
                var atom = atom(String(character), x: cursor, y: y, fontSize: fontSize)
                index = source.index(after: index)
                attachScripts(to: &atom, index: &index, source: source, fontSize: fontSize)
                spanned(&atom, from: start)
                atoms.append(atom)
                cursor += atom.rect.width + fontSize * 0.08
                height = max(height, atom.rect.height)
                continue
            }
            index = source.index(after: index)
        }
        return (atoms, max(0, cursor - x), height)
    }

    private static func atom(_ base: String, x: Double, y: Double, fontSize: Double) -> FormulaAtom {
        let width = fontSize * 0.62 * Double(max(base.count, 1)) * (base.count > 2 ? 0.5 : 1)
        return FormulaAtom(base: base, sub: nil, sup: nil, rect: MarkRect(x: x, y: y, width: width, height: fontSize))
    }

    /// Commands drawn round or over their argument: the symbols are the ones inside.
    private static let wrappers: Set<String> = [
        "sqrt", "overline", "underline", "vec", "hat", "bar", "dot", "ddot", "tilde", "widehat", "widetilde",
        "mathrm", "mathbf", "mathit", "mathsf", "boldsymbol", "operatorname",
    ]

    private static func attachScripts(to atom: inout FormulaAtom, index: inout String.Index, source: String, fontSize: Double) {
        if index < source.endIndex, source[index] == "_" {
            index = source.index(after: index)
            atom.sub = readScript(&index, source)
            atom.rect.width += fontSize * 0.28 * Double(max(atom.sub?.count ?? 1, 1))
            atom.rect.height += fontSize * 0.32
        }
        if index < source.endIndex, source[index] == "^" {
            index = source.index(after: index)
            atom.sup = readScript(&index, source)
            atom.rect.width += fontSize * 0.22
        }
    }

    private static func readScript(_ index: inout String.Index, _ source: String) -> String {
        guard index < source.endIndex else { return "" }
        if source[index] == "{" { return readGroup(&index, source) }
        if source[index] == "\\" {
            let start = source.index(after: index)
            var end = start
            while end < source.endIndex, source[end].isLetter { end = source.index(after: end) }
            index = end
            return String(source[start..<end])
        }
        let character = source[index]
        index = source.index(after: index)
        return String(character)
    }

    /// Reads `{...}` and returns the inside. The index moves past the closing brace.
    /// A missing brace reads one character.
    private static func readGroup(_ index: inout String.Index, _ source: String) -> String {
        guard index < source.endIndex else { return "" }
        if source[index] != "{" {
            let character = source[index]
            index = source.index(after: index)
            return String(character)
        }
        index = source.index(after: index)
        var depth = 1
        let start = index
        while index < source.endIndex, depth > 0 {
            if source[index] == "{" { depth += 1 }
            else if source[index] == "}" { depth -= 1 }
            if depth > 0 { index = source.index(after: index) }
        }
        let inner = String(source[start..<index])
        if index < source.endIndex, source[index] == "}" { index = source.index(after: index) }
        return inner
    }
}

/// Where a spoken mark sits on the formula or the question line.
/// The stroke rect is the glyph's box, so it intersects that symbol and not a neighbour.
nonisolated enum SpeechMarkLayout {
    enum Kind: Equatable, Sendable {
        case circle
        case underline
        case arrow
    }

    struct Stroke: Equatable, Sendable {
        var kind: Kind
        var rect: MarkRect
        /// True when `rect` uses the formula's coordinates. False uses the question line.
        var onFormula: Bool
        /// The formula atoms the stroke marks, as positions in `FormulaTerms.atoms(in:)`.
        /// An arrow lists its start, then its end. Empty for the whole formula or a word.
        var atoms: [Int] = []
    }

    /// The glyph box inside the formula's own view. A proposed size more than
    /// twice the formula is the card beside it, and is ignored, so a circle on
    /// `a` is not stretched into that empty space.
    static func placed(rect: MarkRect, bounds: MarkRect, proposedWidth: Double, proposedHeight: Double) -> MarkRect {
        let width = fitted(proposedWidth, natural: bounds.width)
        let height = fitted(proposedHeight, natural: bounds.height)
        let scaleX = width / max(bounds.width, 1)
        let scaleY = height / max(bounds.height, 1)
        return MarkRect(
            x: rect.x * scaleX,
            y: rect.y * scaleY,
            width: max(rect.width * scaleX, 1),
            height: max(rect.height * scaleY, 1)
        )
    }

    private static func fitted(_ proposed: Double, natural: Double) -> Double {
        let natural = max(natural, 1)
        if proposed > 1, proposed <= natural * 2 { return proposed }
        return natural
    }

    /// One style per thing: a single glyph is ringed (and tinted on screen), never
    /// underlined; a whole formula or a phrase gets one underline. Only a cue on the
    /// symbol itself rings it: a mark lit on a plain word ("position", "força") does
    /// not ring a glyph, even when its term is one.
    static func strokes(
        for command: VoiceDrawingCommand, latex: String, text: String, fontSize: Double = 22
    ) -> [Stroke] {
        if let circled = circleForMention(command, latex: latex, fontSize: fontSize) {
            return [circled]
        }
        // A circle or highlight on a figure label (H⁺, (B), the point D) that is not a
        // symbol of this formula belongs on the figure, not on the formula: draw nothing
        // here rather than underlining the whole formula or ringing a look-alike letter
        // (the C and B of "CB", the α of a formula about something else).
        if namesSomethingElse(command, latex: latex, spoken: text) { return [] }
        let drawn = marks(for: command, latex: latex, text: text, fontSize: fontSize).map { stroke in
            var stroke = stroke
            if stroke.onFormula, stroke.atoms.count == 1, stroke.kind == .underline { stroke.kind = .circle }
            return stroke
        }
        guard litOnAPlainWord(command, latex: latex) else { return drawn }
        let kept = drawn.filter { !($0.onFormula && $0.kind == .circle && !$0.atoms.isEmpty) }
        if kept.isEmpty, command.mentioned != nil { return formulaStroke(latex: latex, text: "", fontSize: fontSize) }
        return kept
    }

    /// True for a circle or highlight that belongs on the figure, not on `latex`: its term
    /// is no symbol of the formula ("H +", "(B)", "SO4"); it is said right after a figure
    /// word ("o ponto [[2]]B", "o ângulo [[7]]alfa"); or it is one capital letter that the
    /// formula only holds inside a longer name (the C of `CB`), which is the point itself.
    static func namesSomethingElse(_ command: VoiceDrawingCommand, latex: String, spoken: String = "") -> Bool {
        let term: String
        switch command.kind {
        case .highlight(let t), .circle(let t): term = t
        default: return false
        }
        let name = term.filter { !$0.isWhitespace && $0 != "(" && $0 != ")" }
        guard !name.isEmpty else { return false }
        if FigureLabels.saidAboutTheFigure(spoken: spoken, at: command.mentionUTF16) { return true }
        let formula = latex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !formula.isEmpty else { return false }
        let hasSymbol = FormulaTerms.atomIndex(for: name, in: formula) != nil
            || FormulaTerms.symbolAtoms(for: name, in: formula) != nil
            || greekRun(naming: name, term: nil, latex: formula) != nil
        // Only a label-like term (a letter, an ion, an option) is looked for on the figure; a spoken
        // phrase the formula does not hold still underlines the formula.
        let labelLike = !term.trimmingCharacters(in: .whitespaces).contains(" ") && name.count <= 6
            && (name.count <= 2 || name.contains { $0.isUppercase || $0.isNumber || "+-⁺⁻".contains($0) })
        guard hasSymbol else { return labelLike }
        return isPointInsideAName(name, latex: formula)
    }

    /// One capital letter written in `latex` only next to another capital (`CB`, `[BCD]`):
    /// a segment's or a triangle's name, so the letter alone is the point.
    static func isPointInsideAName(_ name: String, latex: String) -> Bool {
        guard name.count == 1, let letter = name.first, letter.isUppercase, letter.isLetter else { return false }
        let chars = Array(latex)
        var alone = false, inName = false
        for (i, c) in chars.enumerated() where c == letter {
            let prev = i > 0 ? chars[i - 1] : nil
            let next = i + 1 < chars.count ? chars[i + 1] : nil
            let neighbour = [prev, next].contains { $0.map { $0.isUppercase && $0.isLetter } ?? false }
            // A command such as \Delta is not a name.
            if prev == "\\" { continue }
            if neighbour { inName = true } else { alone = true }
        }
        return inName && !alone
    }

    /// True when a circle or highlight is lit on a word that is not a symbol of the
    /// formula: the word after its `[[n]]`, or else the first word of its anchor.
    private static func litOnAPlainWord(_ command: VoiceDrawingCommand, latex: String) -> Bool {
        switch command.kind {
        case .highlight, .circle: break
        default: return false
        }
        guard !latex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        let anchorWord = command.anchor?.split(whereSeparator: \.isWhitespace).first.map(String.init)
        guard let word = (command.mentioned ?? anchorWord)?.trimmingCharacters(in: .punctuationCharacters),
              !word.isEmpty else { return false }
        return FormulaTerms.atomIndex(for: word, in: latex) == nil
    }

    private static func marks(
        for command: VoiceDrawingCommand, latex: String, text: String, fontSize: Double
    ) -> [Stroke] {
        let drawn = placedStrokes(for: command, latex: latex, text: text, fontSize: fontSize)
        if marksTheFormula(command, latex: latex) {
            let onFormula = drawn.filter(\.onFormula)
            return onFormula.isEmpty ? formulaStroke(latex: latex, text: "", fontSize: fontSize) : onFormula
        }
        if !drawn.isEmpty { return drawn }
        guard command.mentioned != nil || drawsAcrossTheFormula(command) else { return [] }
        return formulaStroke(latex: latex, text: text, fontSize: fontSize)
    }

    /// A formula mark, or a marker on an article ("[[0]]o a") or in front of a phrase,
    /// means the formula, so it is drawn there and never on a lone word of the
    /// caption. A marked word that is a glyph has already been ringed.
    private static func marksTheFormula(_ command: VoiceDrawingCommand, latex: String) -> Bool {
        guard !latex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if case .formula = command.kind { return true }
        guard let word = command.mentioned else { return false }
        if SpeechSync.isArticle(word) { return true }
        switch command.kind {
        case .formula:
            return true
        case .highlight(let term), .circle(let term):
            return term.split(whereSeparator: \.isWhitespace).count > 1
        case .arrow, .plot:
            return false
        }
    }

    /// The word after `[[n]]`. A single formula glyph is circled, even when the
    /// command asked for a phrase underline. A word that only names a glyph
    /// ("acceleration", "aceleração") is not the glyph, and circles nothing.
    private static func circleForMention(
        _ command: VoiceDrawingCommand, latex: String, fontSize: Double
    ) -> Stroke? {
        let word = command.mentioned?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !word.isEmpty, !latex.isEmpty else { return nil }
        let atoms = FormulaTerms.atoms(in: latex, fontSize: fontSize)
        if let run = greekRun(naming: word, term: command.term, latex: latex) {
            return Stroke(kind: .circle, rect: union(run.map { atoms[$0].rect }), onFormula: true, atoms: run)
        }
        guard let index = FormulaTerms.atomIndex(for: word, in: latex) else { return nil }
        return Stroke(kind: .circle, rect: atoms[index].rect, onFormula: true, atoms: [index])
    }

    /// The atoms of a symbol written as a Greek letter and more, such as `Δt`, when
    /// `word` says it: the symbol itself, or its Greek letter ("delta"). It is the
    /// place the whole symbol is written, so "delta" of `Δt` is not the Δ of `Δx`.
    private static func greekRun(naming word: String, term: String?, latex: String) -> [Int]? {
        let atoms = FormulaTerms.atoms(in: latex)
        for symbol in [word, term].compactMap({ $0 }) {
            guard let run = FormulaTerms.symbolAtoms(for: symbol, in: latex), run.count > 1,
                  run.contains(where: { FormulaTerms.greekName(of: atoms[$0].base) != nil }) else { continue }
            if symbol == word { return run }
            let spaced = word.replacingOccurrences(of: " ", with: "")
            if spaced == symbol.replacingOccurrences(of: " ", with: "") { return run }
            if let said = FormulaTerms.greekName(of: word),
               said.lowercased() == FormulaTerms.greekName(of: atoms[run[0]].base)?.lowercased() { return run }
        }
        return nil
    }

    static func union(_ rects: [MarkRect]) -> MarkRect {
        guard let first = rects.first else { return MarkRect(x: 0, y: 0, width: 0, height: 0) }
        var minX = first.x, minY = first.y, maxX = first.x + first.width, maxY = first.y + first.height
        for rect in rects.dropFirst() {
            minX = min(minX, rect.x); minY = min(minY, rect.y)
            maxX = max(maxX, rect.x + rect.width); maxY = max(maxY, rect.y + rect.height)
        }
        return MarkRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private static func placedStrokes(
        for command: VoiceDrawingCommand, latex: String, text: String, fontSize: Double
    ) -> [Stroke] {
        switch command.kind {
        case .highlight(let term), .circle(let term):
            if let glyph = singleGlyph(term: term, latex: latex, fontSize: fontSize) {
                return [Stroke(kind: .circle, rect: glyph.rect, onFormula: true, atoms: glyph.atoms)]
            }
            let pen: Kind
            if case .circle = command.kind { pen = .circle } else { pen = .underline }
            return single(pen, names: [term, command.anchor], latex: latex, text: text, fontSize: fontSize)
        case .arrow(let from, let to):
            return arrow(from: from, to: to, anchor: command.anchor, latex: latex, text: text, fontSize: fontSize)
        case .formula:
            return single(.circle, names: [command.anchor], latex: latex, text: text, fontSize: fontSize)
        case .plot:
            return single(.circle, names: [command.anchor], latex: latex, text: text, fontSize: fontSize)
        }
    }

    /// The atoms for a symbol. `a` is that letter, not the pair `ma`.
    /// A term that is several juxtaposed atoms ("ma") still circles the last one,
    /// which is the symbol the underline was covering; a Greek letter written with
    /// more (`Δt`) is one symbol, and is circled whole.
    private static func singleGlyph(term: String, latex: String, fontSize: Double) -> (rect: MarkRect, atoms: [Int])? {
        let name = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !latex.isEmpty, !name.contains(where: \.isWhitespace) else { return nil }
        let atoms = FormulaTerms.atoms(in: latex, fontSize: fontSize)
        if let index = FormulaTerms.atomIndex(for: name, in: latex) { return (atoms[index].rect, [index]) }
        if let run = greekRun(naming: name, term: nil, latex: latex) {
            return (union(run.map { atoms[$0].rect }), run)
        }
        let letters = Array(name)
        guard letters.count > 1, letters.allSatisfy(\.isLetter) else { return nil }
        guard letters.count <= atoms.count else { return nil }
        for start in 0...(atoms.count - letters.count) {
            let slice = atoms[start..<(start + letters.count)]
            let shown = slice.map { FormulaTerms.glyphCharacter(of: $0.base) }
            guard slice.allSatisfy({ $0.sub == nil }), !shown.contains(nil) else { continue }
            let word = String(shown.compactMap { $0 })
            if word.compare(name, options: .caseInsensitive) == .orderedSame, let last = slice.last {
                return (last.rect, [start + letters.count - 1])
            }
        }
        return nil
    }

    /// A phrase or a bare segment has no single glyph. It still needs a stroke.
    private static func drawsAcrossTheFormula(_ command: VoiceDrawingCommand) -> Bool {
        switch command.kind {
        case .highlight(let term), .circle(let term):
            let name = term.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty { return true }
            return name.split(whereSeparator: \.isWhitespace).count > 1
        case .formula, .plot:
            return true
        case .arrow:
            return false
        }
    }

    private static func formulaStroke(latex: String, text: String, fontSize: Double) -> [Stroke] {
        let formula = latex.trimmingCharacters(in: .whitespacesAndNewlines)
        if !formula.isEmpty {
            return [Stroke(kind: .underline, rect: FormulaTerms.bounds(in: formula, fontSize: fontSize), onFormula: true)]
        }
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !line.isEmpty {
            return [Stroke(kind: .underline, rect: textBounds(line, fontSize: fontSize), onFormula: false)]
        }
        return []
    }

    static func intersects(_ a: MarkRect, _ b: MarkRect) -> Bool {
        a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height
    }

    /// The line that holds word glyphs, in the same space as `strokes` that are not on the formula.
    static func textBounds(_ text: String, fontSize: Double) -> MarkRect {
        let width = characterWidth(fontSize) * Double(max((text as NSString).length, 1))
        return MarkRect(x: 0, y: 0, width: width, height: fontSize * 1.25)
    }

    private static func single(
        _ kind: Kind, names: [String?], latex: String, text: String, fontSize: Double
    ) -> [Stroke] {
        guard let placed = place(names, latex: latex, text: text, fontSize: fontSize) else { return [] }
        return [Stroke(kind: kind, rect: placed.rect, onFormula: placed.onFormula, atoms: placed.atom.map { [$0] } ?? [])]
    }

    private static func arrow(
        from: String, to: String, anchor: String?, latex: String, text: String, fontSize: Double
    ) -> [Stroke] {
        guard let start = place([from, anchor], latex: latex, text: text, fontSize: fontSize),
              let end = place([to], latex: latex, text: text, fontSize: fontSize),
              start.onFormula == end.onFormula else {
            return single(.circle, names: [to, from, anchor], latex: latex, text: text, fontSize: fontSize)
        }
        let span = arrowSpan(from: start.rect, to: end.rect, fontSize: fontSize)
        let ends = [start.atom, end.atom].compactMap { $0 }
        return [
            Stroke(kind: .underline, rect: start.rect, onFormula: start.onFormula, atoms: start.atom.map { [$0] } ?? []),
            Stroke(kind: .arrow, rect: span, onFormula: start.onFormula, atoms: ends.count == 2 ? ends : []),
            Stroke(kind: .circle, rect: end.rect, onFormula: end.onFormula, atoms: end.atom.map { [$0] } ?? []),
        ]
    }

    /// The arrow between two boxes on one line, from the right of `start` to the left of `end`.
    static func arrowSpan(from start: MarkRect, to end: MarkRect, fontSize: Double) -> MarkRect {
        let left = min(start.x + start.width, end.x)
        let right = max(start.x, end.x)
        return MarkRect(
            x: left,
            y: min(start.y, end.y) + fontSize * 0.25,
            width: max(right - left, fontSize * 0.4),
            height: fontSize * 0.5
        )
    }

    private static func place(
        _ names: [String?], latex: String, text: String, fontSize: Double
    ) -> (rect: MarkRect, onFormula: Bool, atom: Int?)? {
        let candidates = names.compactMap { name -> String? in
            let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        if !latex.isEmpty {
            for name in candidates {
                if let index = FormulaTerms.atomIndex(for: name, in: latex) {
                    return (FormulaTerms.atoms(in: latex, fontSize: fontSize)[index].rect, true, index)
                }
            }
        }
        if !text.isEmpty {
            for name in candidates {
                if let box = textGlyph(of: name, in: text, fontSize: fontSize) {
                    return (box, false, nil)
                }
            }
        }
        return nil
    }

    private static func textGlyph(of term: String, in text: String, fontSize: Double) -> MarkRect? {
        guard let range = SpeechSync.wordRange(of: term, in: text), range.length > 0 else { return nil }
        let width = characterWidth(fontSize)
        return MarkRect(
            x: Double(range.location) * width,
            y: 0,
            width: Double(range.length) * width,
            height: fontSize
        )
    }

    private static func characterWidth(_ fontSize: Double) -> Double {
        fontSize * 0.52
    }
}

/// A word or a line on the PDF page. The line index is what the highlight aims at.
nonisolated enum PageTerms {
    static func line(of term: String, in page: String) -> Int? {
        let lines = page.components(separatedBy: .newlines)
        for (index, line) in lines.enumerated() {
            if SpeechSync.wordRange(of: term, in: line) != nil { return index }
        }
        return nil
    }
}
