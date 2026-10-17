import Foundation
import Testing
@testable import LearnLayer

@MainActor func parsed(_ text: String) throws -> PropFormula {
    try #require(PropFormula.parse(text))
}

/// A truth table read back from a drawn scene: the headers and the V/F cell of every row, as the renderer would show them.
@MainActor struct DrawnTruthTable {
    var headers: [String] = []
    /// Rows from the first (top) to the last; each cell is true for V.
    var rows: [[Bool]] = []

    init?(_ scene: Illustration, trueText: String = "V", falseText: String = "F") {
        let labels = Batch4Check.finalShown(scene)
        let header = labels.filter { abs($0.y - 4.95) < 0.001 }.sorted { $0.x < $1.x }
        guard !header.isEmpty else { return nil }
        headers = header.map(\.text)
        let cells = labels.filter { ($0.text == trueText || $0.text == falseText) && $0.y < 4.7 }
        let ys = Set(cells.map { String(format: "%.3f", $0.y) }).compactMap { Double($0) }.sorted(by: >)
        for y in ys {
            var row: [Bool] = []
            for column in header {
                guard let cell = cells.first(where: { abs($0.y - y) < 0.002 && abs($0.x - column.x) < 0.002 }) else { return nil }
                row.append(cell.text == trueText)
            }
            rows.append(row)
        }
    }

    func column(_ header: String) -> [Bool]? {
        guard let index = headers.firstIndex(of: header) else { return nil }
        return rows.map { $0[index] }
    }
}

@Suite @MainActor struct PremadeFormulaTests {
    @Test func readsAndPrintsFormulas() throws {
        #expect(try parsed(("(p -> q) <-> (!q -> !p)")).text == "(p → q) ↔ (¬q → ¬p)")
        #expect(try parsed(("¬(p ∧ q) ↔ (¬p ∨ ¬q)")).text == "¬(p ∧ q) ↔ (¬p ∨ ¬q)")
        // Precedence: and binds tighter than or, which binds tighter than implies and iff.
        #expect(try parsed(("p | q & r")).text == "p ∨ (q ∧ r)")
        #expect(try parsed(("p -> q -> r")).text == "p → (q → r)")
        #expect(try parsed(("p <-> q <-> r")).text == "(p ↔ q) ↔ r")
        #expect(try parsed(("p -> q | r <-> s")).text == "(p → (q ∨ r)) ↔ s")
        #expect(try parsed(("not p and q")).text == "¬p ∧ q")
        #expect(try parsed(("!!p | q")).text == "¬¬p ∨ q")
        #expect(try parsed(("p xor q")).text == "p ⊕ q")
        #expect(try parsed(("[p & q] | r")).text == "(p ∧ q) ∨ r")
        for bad in ["", "p q", "p &", "pp", "((p)", "p ^ q", "p ->", "-> p", "p & & q", "p $ q", "1 & p"] {
            #expect(PropFormula.parse(bad) == nil, "\(bad) was read")
        }
    }

    @Test func rowsStartAllTrueAndCountDownLikeATextbook() {
        let rows = PropFormula.assignments(of: ["p", "q"])
        #expect(rows.count == 4)
        #expect(rows.map { [$0["p"]!, $0["q"]!] } == [[true, true], [true, false], [false, true], [false, false]])
        let three = PropFormula.assignments(of: ["p", "q", "r"])
        #expect(three.count == 8)
        #expect(three.first?.values.allSatisfy { $0 } == true)
        #expect(three.last?.values.allSatisfy { !$0 } == true)
        #expect(Set(three.map { "\($0["p"]!)\($0["q"]!)\($0["r"]!)" }).count == 8)
    }

    @Test func connectivesHaveTheirTextbookTables() {
        let cases: [(PropOp, [Bool])] = [
            (.and, [true, false, false, false]),
            (.or, [true, true, true, false]),
            (.implies, [true, false, true, true]),
            (.iff, [true, false, false, true]),
            (.xor, [false, true, true, false]),
            (.nand, [false, true, true, true]),
            (.nor, [false, false, false, true]),
        ]
        let rows = PropFormula.assignments(of: ["p", "q"])
        for (op, expected) in cases {
            let formula = PropFormula.binary(op, .variable("p"), .variable("q"))
            #expect(rows.map { formula.evaluate($0) } == expected, "\(op)")
        }
    }

    @Test func subformulasComeInnermostFirstAndOnlyOnce() throws {
        let formula = try parsed(("¬(p ∧ q) ↔ (¬p ∨ ¬q)"))
        #expect(formula.subformulas.map(\.text) == ["p ∧ q", "¬(p ∧ q)", "¬p", "¬q", "¬p ∨ ¬q", "¬(p ∧ q) ↔ (¬p ∨ ¬q)"])
        let repeated = try parsed(("(p ∧ q) ∨ (p ∧ q)"))
        #expect(repeated.subformulas.map(\.text) == ["p ∧ q", "(p ∧ q) ∨ (p ∧ q)"])
        #expect(formula.variables == ["p", "q"])
    }

    @Test func tautologiesAndContradictionsAreClassifiedFromAllRows() throws {
        func verdict(_ text: String) throws -> PropFormula.Verdict {
            let formula = try parsed((text))
            return PropFormula.verdict(of: PropFormula.assignments(of: formula.variables).map { formula.evaluate($0) })
        }
        for law in PremadeFigure.truthTableLaws {
            let expected: PropFormula.Verdict
            switch law.key {
            case "contradiction": expected = .contradiction
            case "converse": expected = .contingent
            default: expected = .tautology
            }
            #expect(try verdict(law.text) == expected, "\(law.key)")
        }
        #expect(try verdict("p -> q") == .contingent)
        #expect(try verdict("(p -> q) & p & !q") == .contradiction)
        #expect(try verdict("p | q | !p") == .tautology)
    }
}

@Suite @MainActor struct PremadeTruthTableTests {
    @Test func theContrapositiveTableIsBuiltRowByRowWithAColumnPerPart() throws {
        let figure = PremadeFigure.sample("truthTable", #"{"expression": "(p -> q) <-> (!q -> !p)"}"#)
        let scene = try #require(Batch4Check.compile(figure))
        let table = try #require(DrawnTruthTable(scene))
        #expect(table.headers == ["p", "q", "p → q", "¬q", "¬p", "¬q → ¬p", "(p → q) ↔ (¬q → ¬p)"])
        #expect(table.rows.count == 4)
        #expect(table.column("p") == [true, true, false, false])
        #expect(table.column("q") == [true, false, true, false])
        #expect(table.column("p → q") == [true, false, true, true])
        #expect(table.column("¬q → ¬p") == [true, false, true, true])
        #expect(table.column("(p → q) ↔ (¬q → ¬p)") == [true, true, true, true])
        let final = Batch4Check.finalShown(scene).map(\.text)
        #expect(final.contains("Tautologia: as duas fórmulas são equivalentes"))
    }

    @Test func rowsAppearOneAfterTheOtherAndCellsFollowTheirColumns() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("truthTable", #"{"expression": "p & (q | r)"}"#)))
        let playback = try #require(scene.stepPlayback)
        // Steps: nothing, the headers, 8 rows, the verdict.
        #expect(playback.stepCount == 11)
        var previousCells = -1
        for (index, time) in playback.boundaries.enumerated() where index >= 1 && index <= 9 {
            let cells = Batch4Check.shownLabels(scene, at: time).filter { $0.text == "V" || $0.text == "F" }
            if index == 1 {
                #expect(cells.isEmpty)
            } else {
                // Each step completes one more row: 3 variables + 2 parts, 5 cells per row.
                #expect(cells.count == 5 * (index - 1), "step \(index) shows \(cells.count) cells")
            }
            #expect(cells.count > previousCells)
            previousCells = cells.count
        }
        let table = try #require(DrawnTruthTable(scene))
        #expect(table.headers == ["p", "q", "r", "q ∨ r", "p ∧ (q ∨ r)"])
        #expect(table.rows.count == 8)
        #expect(table.column("p ∧ (q ∨ r)") == [true, true, true, false, false, false, false, false])
        #expect(table.column("q ∨ r") == [true, true, true, false, true, true, true, false])
        #expect(Batch4Check.finalShown(scene).map(\.text).contains("Contingência: verdadeira em 3 de 8 linhas"))
    }

    @Test func aTautologyHasEveryResultHighlightedAndAContradictionAlsoButInTheOtherColour() throws {
        let tautology = try #require(Batch4Check.compile(PremadeFigure.sample("truthTable", #"{"law": "excludedMiddle"}"#)))
        let end = 0.95 * (tautology.duration ?? 0)
        func colours(_ scene: Illustration) -> [String] {
            Batch4Check.shownElements(scene, kind: .rect, at: 0.95 * (scene.duration ?? 0)).compactMap(\.color)
        }
        #expect(colours(tautology).filter { $0 == "accent" }.count == 2)
        #expect(Batch4Check.shownLabels(tautology, at: end).map(\.text).contains("Tautologia: verdadeira em todas as linhas"))
        let contradiction = try #require(Batch4Check.compile(PremadeFigure.sample("truthTable", #"{"law": "contradiction"}"#)))
        #expect(colours(contradiction).filter { $0 == "second" }.count == 2)
        #expect(colours(contradiction).filter { $0 == "accent" }.isEmpty)
        #expect(Batch4Check.finalShown(contradiction).map(\.text).contains("Contradição: falsa em todas as linhas"))
        // A contingent formula marks only the rows where it is true.
        let contingent = try #require(Batch4Check.compile(PremadeFigure.sample("truthTable", #"{"connective": "implies"}"#)))
        #expect(colours(contingent).filter { $0 == "accent" }.count == 3)
        #expect(Batch4Check.finalShown(contingent).map(\.text).contains("Contingência: verdadeira em 3 de 4 linhas"))
    }

    @Test func theConverseIsNotEquivalent() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("truthTable", #"{"law": "converse"}"#)))
        let table = try #require(DrawnTruthTable(scene))
        #expect(table.column("(p → q) ↔ (q → p)") == [true, false, false, true])
        #expect(Batch4Check.finalShown(scene).map(\.text).contains("Não equivalentes: valores diferentes em 2 de 4 linhas"))
    }

    @Test func everyLawGivesItsKnownVerdict() throws {
        let expected: [String: String] = [
            "deMorgan1": "Tautologia: as duas fórmulas são equivalentes",
            "deMorgan2": "Tautologia: as duas fórmulas são equivalentes",
            "contrapositive": "Tautologia: as duas fórmulas são equivalentes",
            "implication": "Tautologia: as duas fórmulas são equivalentes",
            "excludedMiddle": "Tautologia: verdadeira em todas as linhas",
            "contradiction": "Contradição: falsa em todas as linhas",
            "modusPonens": "Tautologia: verdadeira em todas as linhas",
            "converse": "Não equivalentes: valores diferentes em 2 de 4 linhas",
        ]
        #expect(expected.count == PremadeFigure.truthTableLaws.count)
        for law in PremadeFigure.truthTableLaws {
            let scene = try #require(Batch4Check.compile(PremadeFigure.sample("truthTable", "{\"law\": \"\(law.key)\"}")))
            #expect(Batch4Check.finalShown(scene).map(\.text).contains(expected[law.key] ?? "?"), "\(law.key)")
            #expect(Batch4Check.finalShown(scene).map(\.text).contains(law.pt), "\(law.key) lacks its name")
        }
    }

    @Test func theConnectiveSliderWalksThroughTheSevenTables() throws {
        let figure = PremadeFigure.sample("truthTable", #"{"connective": "and"}"#)
        let scene = try #require(Batch4Check.compile(figure))
        let slider = try #require(scene.parameters?.first)
        #expect(slider.name == "connective")
        #expect(slider.min == 0 && slider.max == 6)
        let expected: [[Bool]] = [
            [true, false, false, false], [true, true, true, false], [true, false, true, true], [true, false, false, true],
            [false, true, true, false], [false, true, true, true], [false, false, false, true],
        ]
        let symbols = ["∧", "∨", "→", "↔", "⊕", "⊼", "⊽"]
        for index in 0..<7 {
            let variant = figure.mergingParameters(["connective": Double(index) + 0.2])
            #expect(variant.params["connective"] == .number(Double(index)))
            let built = try #require(Batch4Check.compile(variant))
            let table = try #require(DrawnTruthTable(built))
            #expect(table.headers == ["p", "q", "p \(symbols[index]) q"])
            #expect(table.column("p \(symbols[index]) q") == expected[index], "connective \(index)")
        }
    }

    @Test func theLawSliderReplacesAnExpression() throws {
        let figure = PremadeFigure.sample("truthTable", #"{"expression": "p & q"}"#)
        let moved = figure.mergingParameters(["law": 4])
        #expect(moved.params["expression"] == nil)
        let scene = try #require(Batch4Check.compile(moved))
        #expect(Batch4Check.finalShown(scene).map(\.text).contains("Terceiro excluído"))
    }

    @Test func englishUsesTAndFAndItsOwnWords() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("truthTable", #"{"law": "deMorgan1"}"#), language: "English"))
        let table = try #require(DrawnTruthTable(scene, trueText: "T", falseText: "F"))
        #expect(table.rows.count == 4)
        #expect(Batch4Check.finalShown(scene).map(\.text).contains("Tautology: the two formulas are equivalent"))
        #expect(Batch4Check.finalShown(scene).map(\.text).contains("De Morgan's law (1)"))
    }
}

@Suite @MainActor struct PremadeLogicGateTests {
    private let expressions = ["!(p & q) | r", "p ⊕ q", "!p", "(p & q) ⊼ r", "p | !p", "(p ⊽ q) & (q | r)", "!(!p & !q)"]

    @Test func theCircuitComputesWhatTheFormulaSays() throws {
        for text in expressions {
            let formula = try parsed((text))
            let circuit = try #require(GateCircuit(formula: formula))
            for assignment in PropFormula.assignments(of: formula.variables) {
                #expect(circuit.outputs(assignment).last == formula.evaluate(assignment), "\(text) \(assignment)")
            }
        }
    }

    @Test func oneGatePerOperatorAndDepthFollowsTheTree() throws {
        let circuit = try #require(GateCircuit(formula: try parsed(("!(p & q) | r"))))
        #expect(circuit.gates.map(\.kind) == [.and, .not, .or])
        #expect(circuit.gates.map(\.depth) == [1, 2, 3])
        #expect(circuit.maxDepth == 3)
        #expect(GateCircuit(formula: try parsed(("p -> q"))) == nil)
        #expect(GateCircuit(formula: try parsed(("p <-> q"))) == nil)
    }

    @Test func iecSymbolsAndBubbles() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("logicGates", #"{"expression": "(p & q) ⊼ r | !p ⊽ q", "inputs": 0}"#)))
        let labels = Batch4Check.finalShown(scene).map(\.text)
        // The gates of the formula: and, nand, not, nor, or (five), each with its IEC symbol.
        #expect(labels.filter { $0 == "&" }.count == 2)
        #expect(labels.filter { $0 == "≥1" }.count == 2)
        #expect(labels.filter { $0 == "1" }.count >= 1)
        let bubbles = scene.elements.filter { $0.kind == .circle }.count
        #expect(bubbles == 3)
    }

    @Test func theSignalReachesTheOutputLevelByLevel() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("logicGates", #"{"expression": "!(p & q) | r", "inputs": 5}"#)))
        let playback = try #require(scene.stepPlayback)
        #expect(playback.stepCount == 5)
        // p = 1, q = 0, r = 1.
        let first = Batch4Check.shownLabels(scene, at: playback.boundaries[1]).map(\.text)
        #expect(first.contains("p=1") && first.contains("q=0") && first.contains("r=1"))
        #expect(!first.contains("S=1"))
        let outputsAfterOne = Batch4Check.shownLabels(scene, at: playback.boundaries[2]).map(\.text)
        #expect(outputsAfterOne.contains("0"))      // p ∧ q = 0
        #expect(!outputsAfterOne.contains("S=1"))
        let outputsAfterTwo = Batch4Check.shownLabels(scene, at: playback.boundaries[3]).map(\.text)
        #expect(outputsAfterTwo.contains("1"))      // ¬(p ∧ q) = 1
        #expect(!outputsAfterTwo.contains("S=1"))
        let last = Batch4Check.shownLabels(scene, at: playback.boundaries[4]).map(\.text)
        #expect(last.contains("S=1"))
        #expect(last.contains("Com p = 1, q = 0 e r = 1, S = 1"))
    }

    @Test func theTableOfTheCircuitMatchesAndMarksTheChosenRow() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("logicGates", #"{"gate": "xor", "inputs": 2}"#)))
        let labels = Batch4Check.finalShown(scene)
        // Rows in binary order 00, 01, 10, 11 with S = p ⊕ q: 0, 1, 1, 0.
        let table = labels.filter { $0.x > 8.3 && $0.y < 4.7 }
        let ys = Set(table.map { String(format: "%.3f", $0.y) }).compactMap { Double($0) }.sorted(by: >)
        #expect(ys.count == 4)
        let rows = ys.map { y in table.filter { abs($0.y - y) < 0.002 }.sorted { $0.x < $1.x }.map(\.text).joined() }
        #expect(rows == ["000", "011", "101", "110"])
        // The highlighted row is the one asked for (p = 1, q = 0).
        let highlight = try #require(Batch4Check.shownElements(scene, kind: .rect, at: 0.95 * (scene.duration ?? 0)).first { $0.color == "accent" })
        let top = try #require(Batch4Check.number(highlight.y, scene)), height = try #require(Batch4Check.number(highlight.h, scene))
        #expect(abs((top + height / 2) - ys[2]) < 0.01)
        #expect(labels.map(\.text).contains("Com p = 1 e q = 0, S = 1"))
    }

    @Test func theGateSliderAndTheInputSliderRecompile() throws {
        let figure = PremadeFigure.sample("logicGates", #"{"gate": "and", "inputs": 3}"#)
        let scene = try #require(Batch4Check.compile(figure))
        #expect(scene.parameters?.map(\.name) == ["gate", "inputs"])
        let symbols = ["&", "≥1", "=1", "1", "&", "≥1"]
        let outputs = [true, true, false, false, false, false]    // for p = q = 1 (inputs 3); the lone not takes p only
        for index in 0..<6 {
            let built = try #require(Batch4Check.compile(figure.mergingParameters(["gate": Double(index)])))
            let labels = Batch4Check.finalShown(built).map(\.text)
            #expect(labels.contains(symbols[index]), "gate \(index)")
            if index != 3 { #expect(labels.contains(outputs[index] ? "S=1" : "S=0"), "gate \(index)") }
        }
        // Moving to the lone not gate leaves one variable: inputs 3 is out of range there and is brought back to 1.
        let single = try #require(Batch4Check.compile(figure.mergingParameters(["gate": 3])))
        #expect(single.parameters?.last?.max == 1)
        #expect(single.parameters?.last?.value == 1)
    }

    @Test func aWideCircuitFitsItsPicture() throws {
        let figure = PremadeFigure.sample("logicGates", #"{"expression": "((p & q) | r) & !(p ⊕ r)", "inputs": 6}"#)
        let scene = try #require(Batch4Check.compile(figure))
        #expect(Batch4Check.problems(scene, name: "wide").isEmpty)
        for (label, variant) in Batch4Check.everyStop(figure, scene) {
            let built = try #require(Batch4Check.compile(variant), "\(label)")
            #expect(Batch4Check.problems(built, name: label).isEmpty)
        }
    }
}
