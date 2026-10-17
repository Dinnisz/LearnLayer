//
//  PremadeFigureLogic.swift
//  LearnLayer
//

import Foundation

// MARK: - Propositional formulas

/// The connectives the logic figures know.
enum PropOp: String, CaseIterable {
    case and, or, xor, implies, iff, nand, nor

    var symbol: String {
        switch self {
        case .and: return "∧"
        case .or: return "∨"
        case .xor: return "⊕"
        case .implies: return "→"
        case .iff: return "↔"
        case .nand: return "⊼"
        case .nor: return "⊽"
        }
    }

    func apply(_ a: Bool, _ b: Bool) -> Bool {
        switch self {
        case .and: return a && b
        case .or: return a || b
        case .xor: return a != b
        case .implies: return !a || b
        case .iff: return a == b
        case .nand: return !(a && b)
        case .nor: return !(a || b)
        }
    }
}

/// A formula of propositional logic over single-letter variables, read from text and evaluated by the app.
indirect enum PropFormula: Equatable {
    case variable(Character)
    case not(PropFormula)
    case binary(PropOp, PropFormula, PropFormula)

    /// The variables in alphabetical order.
    var variables: [Character] {
        var found = Set<Character>()
        collectVariables(into: &found)
        return found.sorted()
    }

    private func collectVariables(into found: inout Set<Character>) {
        switch self {
        case .variable(let name): found.insert(name)
        case .not(let inner): inner.collectVariables(into: &found)
        case .binary(_, let left, let right):
            left.collectVariables(into: &found)
            right.collectVariables(into: &found)
        }
    }

    func evaluate(_ values: [Character: Bool]) -> Bool {
        switch self {
        case .variable(let name): return values[name] ?? false
        case .not(let inner): return !inner.evaluate(values)
        case .binary(let op, let left, let right): return op.apply(left.evaluate(values), right.evaluate(values))
        }
    }

    /// The formula as written in the figures: every compound part inside a compound one in brackets.
    var text: String {
        switch self {
        case .variable(let name): return String(name)
        case .not(let inner): return inner.isCompound ? "¬(" + inner.text + ")" : "¬" + inner.text
        case .binary(let op, let left, let right): return left.bracketed + " " + op.symbol + " " + right.bracketed
        }
    }

    private var isCompound: Bool {
        if case .binary = self { return true }
        return false
    }

    private var bracketed: String { isCompound ? "(" + text + ")" : text }

    /// Every part that is not a bare variable, innermost first, each once: the columns of a truth table.
    var subformulas: [PropFormula] {
        var result: [PropFormula] = []
        appendSubformulas(to: &result)
        return result
    }

    private func appendSubformulas(to result: inout [PropFormula]) {
        switch self {
        case .variable: return
        case .not(let inner): inner.appendSubformulas(to: &result)
        case .binary(_, let left, let right):
            left.appendSubformulas(to: &result)
            right.appendSubformulas(to: &result)
        }
        if !result.contains(self) { result.append(self) }
    }

    /// Every row of the truth table: the first is all true, the last all false.
    static func assignments(of names: [Character]) -> [[Character: Bool]] {
        let count = names.count
        return (0..<(1 << count)).map { row in
            var values: [Character: Bool] = [:]
            for (index, name) in names.enumerated() {
                values[name] = ((row >> (count - 1 - index)) & 1) == 0
            }
            return values
        }
    }

    enum Verdict { case tautology, contradiction, contingent }

    /// Tautology, contradiction or contingent, from the rows.
    static func verdict(of values: [Bool]) -> Verdict {
        if values.allSatisfy({ $0 }) { return .tautology }
        if values.allSatisfy({ !$0 }) { return .contradiction }
        return .contingent
    }

    /// Reads a formula from text: ¬ ! ~ not, ∧ & and, ∨ | or, ⊕ xor, → -> =>, ↔ <-> <=>, ⊼ nand, ⊽ nor.
    /// Precedence: not, and, or, implies (to the right), iff. Nil when it cannot be read.
    static func parse(_ text: String) -> PropFormula? {
        guard text.count <= 80, let tokens = PropReader.tokenize(text), !tokens.isEmpty else { return nil }
        var reader = PropReader(tokens: tokens)
        return reader.parseAll()
    }
}

private enum PropToken: Equatable {
    case variable(Character)
    case not
    case op(PropOp)
    case open
    case close
}

private struct PropReader {
    var tokens: [PropToken]
    var index = 0

    static let symbols: [(String, PropToken)] = [
        ("<->", .op(.iff)), ("<=>", .op(.iff)), ("↔", .op(.iff)), ("⇔", .op(.iff)),
        ("->", .op(.implies)), ("=>", .op(.implies)), ("→", .op(.implies)), ("⇒", .op(.implies)),
        ("&&", .op(.and)), ("&", .op(.and)), ("∧", .op(.and)),
        ("||", .op(.or)), ("|", .op(.or)), ("∨", .op(.or)),
        ("⊕", .op(.xor)), ("⊻", .op(.xor)), ("⊼", .op(.nand)), ("⊽", .op(.nor)),
        ("¬", .not), ("~", .not), ("!", .not),
        ("(", .open), ("[", .open), (")", .close), ("]", .close),
    ]

    static let words: [String: PropToken] = [
        "and": .op(.and), "or": .op(.or), "not": .not, "xor": .op(.xor),
        "nand": .op(.nand), "nor": .op(.nor), "iff": .op(.iff), "implies": .op(.implies),
    ]

    static func tokenize(_ text: String) -> [PropToken]? {
        let characters = Array(text)
        var tokens: [PropToken] = []
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == " " || character == "\t" {
                index += 1
                continue
            }
            let rest = String(characters[index...])
            var matched = false
            for (pattern, token) in symbols where rest.hasPrefix(pattern) {
                tokens.append(token)
                index += pattern.count
                matched = true
                break
            }
            if matched { continue }
            guard character.isLetter else { return nil }
            var end = index
            while end < characters.count, characters[end].isLetter { end += 1 }
            let word = String(characters[index..<end]).lowercased()
            if let token = words[word] {
                tokens.append(token)
            } else if word.count == 1, let letter = word.first {
                tokens.append(.variable(letter))
            } else {
                return nil
            }
            index = end
        }
        return tokens
    }

    mutating func parseAll() -> PropFormula? {
        guard let formula = parseIff(), index == tokens.count else { return nil }
        return formula
    }

    private func peekOp(in ops: [PropOp]) -> PropOp? {
        guard index < tokens.count, case .op(let op) = tokens[index], ops.contains(op) else { return nil }
        return op
    }

    private mutating func parseIff() -> PropFormula? {
        guard var left = parseImplies() else { return nil }
        while let op = peekOp(in: [.iff]) {
            index += 1
            guard let right = parseImplies() else { return nil }
            left = .binary(op, left, right)
        }
        return left
    }

    private mutating func parseImplies() -> PropFormula? {
        guard let left = parseOr() else { return nil }
        if let op = peekOp(in: [.implies]) {
            index += 1
            guard let right = parseImplies() else { return nil }
            return .binary(op, left, right)
        }
        return left
    }

    private mutating func parseOr() -> PropFormula? {
        guard var left = parseAnd() else { return nil }
        while let op = peekOp(in: [.or, .xor, .nor]) {
            index += 1
            guard let right = parseAnd() else { return nil }
            left = .binary(op, left, right)
        }
        return left
    }

    private mutating func parseAnd() -> PropFormula? {
        guard var left = parseUnary() else { return nil }
        while let op = peekOp(in: [.and, .nand]) {
            index += 1
            guard let right = parseUnary() else { return nil }
            left = .binary(op, left, right)
        }
        return left
    }

    private mutating func parseUnary() -> PropFormula? {
        guard index < tokens.count else { return nil }
        if tokens[index] == .not {
            index += 1
            guard let inner = parseUnary() else { return nil }
            return .not(inner)
        }
        return parseAtom()
    }

    private mutating func parseAtom() -> PropFormula? {
        guard index < tokens.count else { return nil }
        switch tokens[index] {
        case .variable(let name):
            index += 1
            return .variable(name)
        case .open:
            index += 1
            guard let inner = parseIff(), index < tokens.count, tokens[index] == .close else { return nil }
            index += 1
            return inner
        default:
            return nil
        }
    }
}

// MARK: - Truth tables

extension PremadeFigure {
    static let truthTableConnectives: [PropOp] = [.and, .or, .implies, .iff, .xor, .nand, .nor]

    static let truthTableConnectiveNames: [PropOp: (pt: String, en: String)] = [
        .and: ("Conjunção", "Conjunction"),
        .or: ("Disjunção", "Disjunction"),
        .implies: ("Condicional (implicação)", "Conditional (implication)"),
        .iff: ("Bicondicional (equivalência)", "Biconditional (equivalence)"),
        .xor: ("Disjunção exclusiva", "Exclusive disjunction (XOR)"),
        .nand: ("NAND: negação da conjunção", "NAND: negated conjunction"),
        .nor: ("NOR: negação da disjunção", "NOR: negated disjunction"),
    ]

    struct TruthLaw {
        let key: String
        let pt: String
        let en: String
        let text: String
    }

    /// Well-known laws, for the slider that walks through them.
    static let truthTableLaws: [TruthLaw] = [
        TruthLaw(key: "deMorgan1", pt: "Lei de De Morgan (1)", en: "De Morgan's law (1)", text: "¬(p ∧ q) ↔ (¬p ∨ ¬q)"),
        TruthLaw(key: "deMorgan2", pt: "Lei de De Morgan (2)", en: "De Morgan's law (2)", text: "¬(p ∨ q) ↔ (¬p ∧ ¬q)"),
        TruthLaw(key: "contrapositive", pt: "Lei da contraposição", en: "Contraposition law", text: "(p → q) ↔ (¬q → ¬p)"),
        TruthLaw(key: "implication", pt: "Condicional como disjunção", en: "Conditional as a disjunction", text: "(p → q) ↔ (¬p ∨ q)"),
        TruthLaw(key: "excludedMiddle", pt: "Terceiro excluído", en: "Excluded middle", text: "p ∨ ¬p"),
        TruthLaw(key: "contradiction", pt: "Contradição: p e não p", en: "Contradiction: p and not p", text: "p ∧ ¬p"),
        TruthLaw(key: "modusPonens", pt: "Modus ponens", en: "Modus ponens", text: "((p → q) ∧ p) → q"),
        TruthLaw(key: "converse", pt: "A recíproca não é equivalente", en: "The converse is not equivalent", text: "(p → q) ↔ (q → p)"),
    ]

    private enum TruthTableMode {
        case expression
        case connective(Int)
        case law(Int)
    }

    /// The formula to tabulate and how it was asked for: an `expression`, a `law` or a `connective`.
    private func truthTableSource() -> (formula: PropFormula, mode: TruthTableMode, name: (pt: String, en: String)?)? {
        if let text = textParam("expression") {
            guard let formula = PropFormula.parse(text) else { return nil }
            return (formula, .expression, nil)
        }
        if params["law"] != nil {
            guard let index = choiceIndex("law", keys: Self.truthTableLaws.map(\.key)),
                  let formula = PropFormula.parse(Self.truthTableLaws[index].text) else { return nil }
            let law = Self.truthTableLaws[index]
            return (formula, .law(index), (law.pt, law.en))
        }
        if params["connective"] != nil {
            guard let index = choiceIndex("connective", keys: Self.truthTableConnectives.map(\.rawValue)) else { return nil }
            let op = Self.truthTableConnectives[index]
            let name = Self.truthTableConnectiveNames[op]
            return (.binary(op, .variable("p"), .variable("q")), .connective(index), name.map { ($0.pt, $0.en) })
        }
        return nil
    }

    func compileTruthTable(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        guard let source = truthTableSource() else { return nil }
        let formula = source.formula
        let names = formula.variables
        let subs = formula.subformulas
        guard (1...3).contains(names.count), !subs.isEmpty else { return nil }
        let headers = names.map { String($0) } + subs.map(\.text)
        let widths = headers.map { max(0.62, Double($0.count) * 0.13 + 0.36) }
        let total = widths.reduce(0, +)
        guard total <= 9.5 else { return nil }

        let assignments = PropFormula.assignments(of: names)
        let rowCount = assignments.count
        let columnCount = headers.count
        func cell(_ row: Int, _ column: Int) -> Bool {
            column < names.count ? (assignments[row][names[column]] ?? false) : subs[column - names.count].evaluate(assignments[row])
        }
        let results = (0..<rowCount).map { cell($0, columnCount - 1) }
        let verdict = PropFormula.verdict(of: results)
        let trueRows = results.filter { $0 }.count

        let left = (10 - total) / 2
        var lefts: [Double] = []
        var cursor = left
        for width in widths {
            lefts.append(cursor)
            cursor += width
        }
        func centre(_ column: Int) -> Double { lefts[column] + widths[column] / 2 }

        let headerY = 4.95, ruleY = 4.68
        let pitch = rowCount > 4 ? 0.48 : 0.56
        func rowBottom(_ row: Int) -> Double { ruleY - pitch * Double(row + 1) }
        func rowCentre(_ row: Int) -> Double { rowBottom(row) + pitch / 2 }
        let trueText = canvas.say("V", "T"), falseText = canvas.say("F", "F")

        // Timing: the headers one after the other (the variables, then each part from the inside out), then a row at a time.
        let headersDone = 0.2 + 0.25 * Double(subs.count) + 0.4
        let rowStep = 0.45 + 0.1 * Double(subs.count)
        let tableEnd = headersDone + rowStep * Double(rowCount)

        let heading = source.name.map { canvas.say($0.pt, $0.en) } ?? canvas.say("Tabela de verdade", "Truth table")
        canvas.caption(heading, row: 0, color: "white", visible: Anim.after(0.1))

        // Frame: the rule under the headers and the divide between the variables and the parts built from them.
        canvas.line(left, ruleY, left + total, ruleY, color: "muted")
        let divideX = left + widths[0..<names.count].reduce(0, +)
        canvas.line(divideX, headerY + 0.25, divideX, rowBottom(rowCount - 1), color: "muted")

        for column in 0..<columnCount {
            let appears = column < names.count ? 0.2 : 0.2 + 0.25 * Double(column - names.count + 1)
            let color: String = column == columnCount - 1 ? "accent" : "white"
            canvas.label(headers[column], centre(column), headerY, anchor: "center", color: color, visible: Anim.after(appears))
        }

        for row in 0..<rowCount {
            let start = headersDone + rowStep * Double(row)
            canvas.box(left, rowBottom(row), width: total, height: pitch, color: "muted",
                       visible: Anim.window(start, start + rowStep))
            for column in 0..<columnCount {
                let delay = column < names.count ? 0.0 : 0.25 + 0.1 * Double(column - names.count)
                let text = cell(row, column) ? trueText : falseText
                canvas.label(text, centre(column), rowCentre(row), anchor: "center", color: "white", visible: Anim.after(start + delay))
            }
        }

        // The result column, marked once every row is in.
        let last = columnCount - 1
        for row in 0..<rowCount where verdict != .contingent || results[row] {
            let color: String = verdict == .contradiction ? "second" : "accent"
            canvas.box(lefts[last] + 0.04, rowBottom(row) + 0.04, width: widths[last] - 0.08, height: pitch - 0.08,
                       color: color, visible: Anim.after(tableEnd))
        }

        var verdictText: String
        var isEquivalence = false
        if case .binary(.iff, _, _) = formula { isEquivalence = true }
        switch verdict {
        case .tautology:
            verdictText = isEquivalence
                ? canvas.say("Tautologia: as duas fórmulas são equivalentes", "Tautology: the two formulas are equivalent")
                : canvas.say("Tautologia: verdadeira em todas as linhas", "Tautology: true in every row")
        case .contradiction:
            verdictText = canvas.say("Contradição: falsa em todas as linhas", "Contradiction: false in every row")
        case .contingent:
            verdictText = isEquivalence
                ? canvas.say("Não equivalentes: valores diferentes em \(rowCount - trueRows) de \(rowCount) linhas",
                             "Not equivalent: different values in \(rowCount - trueRows) of \(rowCount) rows")
                : canvas.say("Contingência: verdadeira em \(trueRows) de \(rowCount) linhas", "Contingent: true in \(trueRows) of \(rowCount) rows")
        }
        let verdictColor: String = verdict == .tautology ? "accent" : verdict == .contradiction ? "second" : "white"
        canvas.caption(verdictText, row: 1, color: verdictColor, visible: Anim.after(tableEnd))

        var parameters: [Illustration.Parameter] = []
        switch source.mode {
        case .law(let index):
            parameters = [Self.slider("law", label: canvas.say("lei (0 a 7)", "law (0 to 7)"), value: Double(index),
                                      min: 0, max: Double(Self.truthTableLaws.count - 1))]
        case .connective(let index):
            parameters = [Self.slider("connective", label: canvas.say("conetivo: 0∧ 1∨ 2→ 3↔ 4⊕ 5⊼ 6⊽", "connective: 0∧ 1∨ 2→ 3↔ 4⊕ 5⊼ 6⊽"),
                                      value: Double(index), min: 0, max: Double(Self.truthTableConnectives.count - 1))]
        case .expression:
            break
        }

        var boundaries: [Double] = [0, headersDone]
        for row in 0..<rowCount { boundaries.append(headersDone + rowStep * Double(row + 1)) }
        boundaries.append(tableEnd + 0.8)
        canvas.recordSettledSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: tableEnd + 1.0), parameters: parameters)
    }
}

// MARK: - Logic gates

/// A gate drawn with the IEC rectangular symbol: & for and, ≥1 for or, =1 for xor, 1 for not, a bubble for the inverted ones.
enum GateKind: String, CaseIterable {
    case and, or, xor, not, nand, nor

    var symbol: String {
        switch self {
        case .and, .nand: return "&"
        case .or, .nor: return "≥1"
        case .xor: return "=1"
        case .not: return "1"
        }
    }

    var inverted: Bool { self == .not || self == .nand || self == .nor }

    func apply(_ inputs: [Bool]) -> Bool {
        switch self {
        case .not: return !(inputs.first ?? false)
        case .and: return inputs.allSatisfy { $0 }
        case .or: return inputs.contains(true)
        case .xor: return inputs.filter { $0 }.count % 2 == 1
        case .nand: return !inputs.allSatisfy { $0 }
        case .nor: return !inputs.contains(true)
        }
    }

    init?(_ op: PropOp) {
        switch op {
        case .and: self = .and
        case .or: self = .or
        case .xor: self = .xor
        case .nand: self = .nand
        case .nor: self = .nor
        case .implies, .iff: return nil
        }
    }

    /// The formula a lone gate computes on p (and q).
    var formula: PropFormula {
        switch self {
        case .not: return .not(.variable("p"))
        case .and: return .binary(.and, .variable("p"), .variable("q"))
        case .or: return .binary(.or, .variable("p"), .variable("q"))
        case .xor: return .binary(.xor, .variable("p"), .variable("q"))
        case .nand: return .binary(.nand, .variable("p"), .variable("q"))
        case .nor: return .binary(.nor, .variable("p"), .variable("q"))
        }
    }

    /// The order of the slider that picks a lone gate.
    static let sliderOrder: [GateKind] = [.and, .or, .xor, .not, .nand, .nor]
}

/// A formula as gates and wires: one gate per operator, in the order they can be computed.
struct GateCircuit {
    enum Source: Equatable {
        case variable(Character)
        case gate(Int)
    }

    struct Gate {
        var kind: GateKind
        var sources: [Source]
        var depth = 1
    }

    var gates: [Gate] = []

    /// Nil when the formula uses → or ↔ (those are not gates).
    init?(formula: PropFormula) {
        guard add(formula) != nil else { return nil }
    }

    private mutating func add(_ formula: PropFormula) -> Source? {
        switch formula {
        case .variable(let name):
            return .variable(name)
        case .not(let inner):
            guard let source = add(inner) else { return nil }
            return append(Gate(kind: .not, sources: [source]))
        case .binary(let op, let left, let right):
            guard let kind = GateKind(op), let a = add(left), let b = add(right) else { return nil }
            return append(Gate(kind: kind, sources: [a, b]))
        }
    }

    private mutating func append(_ gate: Gate) -> Source {
        var gate = gate
        var depth = 0
        for source in gate.sources {
            if case .gate(let index) = source { depth = max(depth, gates[index].depth) }
        }
        gate.depth = depth + 1
        gates.append(gate)
        return .gate(gates.count - 1)
    }

    var maxDepth: Int { gates.map(\.depth).max() ?? 0 }

    /// The output of every gate for the given inputs.
    func outputs(_ inputs: [Character: Bool]) -> [Bool] {
        var values: [Bool] = []
        for gate in gates {
            let ins = gate.sources.map { source -> Bool in
                switch source {
                case .variable(let name): return inputs[name] ?? false
                case .gate(let index): return values[index]
                }
            }
            values.append(gate.kind.apply(ins))
        }
        return values
    }
}

extension PremadeFigure {
    /// The input values of row `number` of the circuit's table: p is the leftmost binary digit.
    static func gateInputs(_ number: Int, names: [Character]) -> [Character: Bool] {
        var values: [Character: Bool] = [:]
        for (index, name) in names.enumerated() {
            values[name] = ((number >> (names.count - 1 - index)) & 1) == 1
        }
        return values
    }

    func compileLogicGates(title: String, language: String) -> Illustration? {
        var canvas = FigureCanvas(language: language)
        let formula: PropFormula
        var gateChoice: Int?
        if let text = textParam("expression") {
            guard let parsed = PropFormula.parse(text) else { return nil }
            formula = parsed
        } else if params["gate"] != nil {
            guard let index = choiceIndex("gate", keys: GateKind.sliderOrder.map(\.rawValue)) else { return nil }
            gateChoice = index
            formula = GateKind.sliderOrder[index].formula
        } else {
            return nil
        }
        let names = formula.variables
        guard (1...3).contains(names.count), let circuit = GateCircuit(formula: formula),
              (1...5).contains(circuit.gates.count), circuit.maxDepth <= 4 else { return nil }
        let rows = 1 << names.count
        // A lone gate follows its slider, so an input row from a gate with more inputs is brought back into range.
        let chosen = params["inputs"] == nil ? rows - 1 : integerParam("inputs")
        guard let asked = chosen, gateChoice != nil || (0..<rows).contains(asked) else { return nil }
        let number = min(max(asked, 0), rows - 1)
        let inputs = Self.gateInputs(number, names: names)
        let outputs = circuit.outputs(inputs)
        let result = outputs[outputs.count - 1]

        // Geometry: a vertical rail per variable, one gate per row, columns by depth.
        // A small circuit is drawn larger, to use the picture.
        let roomy = circuit.gates.count <= 2
        let railX = names.indices.map { 0.75 + 0.7 * Double($0) }
        let firstX = roomy ? 3.0 : 2.55, pitchX = roomy ? 1.65 : 1.25
        let boxW = roomy ? 0.95 : 0.7, boxH = roomy ? 0.8 : 0.6, bubble = roomy ? 0.26 : 0.2, pinGap = boxH / 4
        let count = circuit.gates.count
        let rowPitch = count <= 1 ? 0.0 : min(roomy ? 1.3 : 0.85, 3.0 / Double(count - 1))
        let topY = 3.0 + rowPitch * Double(count - 1) / 2
        func centreY(_ gate: Int) -> Double { topY - rowPitch * Double(gate) }
        func boxLeft(_ gate: Int) -> Double { firstX + pitchX * Double(circuit.gates[gate].depth - 1) }
        func outPin(_ gate: Int) -> Double { boxLeft(gate) + boxW + (circuit.gates[gate].kind.inverted ? bubble : 0) }
        func pinY(_ gate: Int, _ slot: Int) -> Double {
            circuit.gates[gate].sources.count == 1 ? centreY(gate) : centreY(gate) + (slot == 0 ? pinGap : -pinGap)
        }
        // The input labels stand on two rows when there are several, so "p=1 q=0" never run together.
        func labelY(_ rail: Int) -> Double { names.count == 1 ? 5.0 : (rail % 2 == 0 ? 4.92 : 5.24) }

        let inputsAt = 0.9
        func levelTime(_ depth: Int) -> Double { inputsAt + 1.0 * Double(depth) }

        canvas.caption(canvas.say("Circuito lógico: S = ", "Logic circuit: S = ") + formula.text, row: 0, color: "white", visible: Anim.after(0.1))

        // Rails and their values.
        var lowestTap: [Character: Double] = [:]
        for (index, gate) in circuit.gates.enumerated() {
            for (slot, source) in gate.sources.enumerated() {
                if case .variable(let name) = source {
                    lowestTap[name] = min(lowestTap[name] ?? .infinity, pinY(index, slot))
                }
            }
        }
        for (index, name) in names.enumerated() {
            let on = inputs[name] ?? false
            let top = labelY(index)
            canvas.label("\(name)=\(on ? 1 : 0)", railX[index], top, anchor: "center", color: on ? "accent" : "muted",
                         visible: Anim.after(0.3))
            if let bottom = lowestTap[name] {
                canvas.line(railX[index], top - 0.2, railX[index], bottom, color: "muted")
                if on { canvas.line(railX[index], top - 0.2, railX[index], bottom, color: "accent", visible: Anim.after(inputsAt)) }
            }
        }

        // Gates, then the wires into them.
        var wireCount = 0
        for (index, gate) in circuit.gates.enumerated() {
            let cy = centreY(index), left = boxLeft(index)
            canvas.box(left, cy - boxH / 2, width: boxW, height: boxH, color: "white")
            canvas.label(gate.kind.symbol, left + boxW / 2, cy, anchor: "center", color: "white")
            if gate.kind.inverted {
                canvas.ring(left + boxW + bubble / 2, cy, radius: bubble / 2, color: "white")
            }
            for (slot, source) in gate.sources.enumerated() {
                let py = pinY(index, slot)
                switch source {
                case .variable(let name):
                    guard let railIndex = names.firstIndex(of: name) else { return nil }
                    let on = inputs[name] ?? false
                    canvas.line(railX[railIndex], py, left, py, color: "muted")
                    canvas.dot(railX[railIndex], py, color: "muted")
                    if on { canvas.line(railX[railIndex], py, left, py, color: "accent", visible: Anim.after(inputsAt)) }
                case .gate(let child):
                    let startX = outPin(child), cy0 = centreY(child)
                    let midX = left - 0.08 - 0.07 * Double(wireCount)
                    wireCount += 1
                    let on = outputs[child]
                    let color: String = "muted"
                    canvas.line(startX, cy0, midX, cy0, color: color)
                    canvas.line(midX, cy0, midX, py, color: color)
                    canvas.line(midX, py, left, py, color: color)
                    if on {
                        let shown = Anim.after(levelTime(circuit.gates[child].depth))
                        canvas.line(startX, cy0, midX, cy0, color: "accent", visible: shown)
                        canvas.line(midX, cy0, midX, py, color: "accent", visible: shown)
                        canvas.line(midX, py, left, py, color: "accent", visible: shown)
                    }
                    canvas.label(outputs[child] ? "1" : "0", startX + 0.17, cy0 + 0.24, anchor: "center",
                                 color: on ? "accent" : "muted", visible: Anim.after(levelTime(circuit.gates[child].depth)))
                }
            }
        }

        // The output.
        let root = count - 1
        let rootDepthTime = levelTime(circuit.gates[root].depth)
        let stubStart = outPin(root)
        canvas.line(stubStart, centreY(root), stubStart + 0.4, centreY(root), color: "muted")
        if result { canvas.line(stubStart, centreY(root), stubStart + 0.4, centreY(root), color: "accent", visible: Anim.after(rootDepthTime)) }
        // The output is named at the gate from the start; its value replaces the question mark when the signal arrives.
        canvas.label("S=?", stubStart + 0.48, centreY(root), anchor: "leading", color: "white", visible: Anim.window(-1, rootDepthTime))
        canvas.label("S=\(result ? 1 : 0)", stubStart + 0.48, centreY(root), anchor: "leading", color: result ? "accent" : "white",
                     visible: Anim.after(rootDepthTime), claim: false)

        // The table of the circuit, with the row being shown.
        let tableLeft = 8.4, columnWidth = 0.36
        let columns = names.count + 1
        canvas.line(tableLeft, 4.68, tableLeft + columnWidth * Double(columns), 4.68, color: "muted")
        for (index, name) in names.enumerated() {
            canvas.label(String(name), tableLeft + columnWidth * (Double(index) + 0.5), 4.95, anchor: "center", color: "white")
        }
        canvas.label("S", tableLeft + columnWidth * (Double(names.count) + 0.5), 4.95, anchor: "center", color: "accent")
        let rowHeight = 0.48
        for row in 0..<rows {
            let rowInputs = Self.gateInputs(row, names: names)
            let rowResult = circuit.outputs(rowInputs).last ?? false
            let bottom = 4.68 - rowHeight * Double(row + 1)
            if row == number {
                canvas.box(tableLeft, bottom, width: columnWidth * Double(columns), height: rowHeight, color: "accent", visible: Anim.after(0.3))
            }
            for (index, name) in names.enumerated() {
                canvas.label((rowInputs[name] ?? false) ? "1" : "0", tableLeft + columnWidth * (Double(index) + 0.5), bottom + rowHeight / 2,
                             anchor: "center", color: "white")
            }
            canvas.label(rowResult ? "1" : "0", tableLeft + columnWidth * (Double(names.count) + 0.5), bottom + rowHeight / 2,
                         anchor: "center", color: "accent")
        }

        let given = names.map { "\($0) = \((inputs[$0] ?? false) ? 1 : 0)" }
        let givenText: String
        if given.count == 1 {
            givenText = given[0]
        } else {
            givenText = given.dropLast().joined(separator: ", ") + canvas.say(" e ", " and ") + (given.last ?? "")
        }
        canvas.caption(canvas.say("Com \(givenText), S = \(result ? 1 : 0)", "With \(givenText), S = \(result ? 1 : 0)"),
                       row: 1, color: result ? "accent" : "white", visible: Anim.after(rootDepthTime))

        var parameters: [Illustration.Parameter] = []
        if let gateChoice {
            parameters.append(Self.slider("gate", label: canvas.say("porta: 0& 1≥1 2=1 3¬ 4NAND 5NOR", "gate: 0& 1≥1 2=1 3¬ 4NAND 5NOR"),
                                          value: Double(gateChoice), min: 0, max: Double(GateKind.sliderOrder.count - 1)))
        }
        parameters.append(Self.slider("inputs", label: canvas.say("entradas (binário)", "inputs (binary)"), value: Double(number),
                                      min: 0, max: Double(rows - 1)))
        var boundaries: [Double] = [0, inputsAt + 0.3]
        for depth in 1...circuit.maxDepth { boundaries.append(levelTime(depth) + 0.3) }
        canvas.recordSettledSteps(boundaries)
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: levelTime(circuit.maxDepth) + 0.8), parameters: parameters)
    }
}
