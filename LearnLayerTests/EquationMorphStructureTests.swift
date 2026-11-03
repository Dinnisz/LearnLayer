//
//  EquationMorphStructureTests.swift
//  LearnLayerTests
//

import Foundation
import Testing
@testable import LearnLayer

/// A solution line becoming the next, read for its structure: rows of aligned blocks paired, a
/// factor taken out, a letter given its value, terms worked out or cancelled, and the same piece
/// written two ways. No network, no drawing.
@Suite(.serialized) @MainActor
struct EquationMorphStructureTests {
    private func refined(_ from: String, _ to: String, definitions: [EquationMorph.Row] = []) -> [EquationMorph.Change] {
        let before = EquationMorph.tokens(from), after = EquationMorph.tokens(to)
        return EquationMorph.refine(EquationMorph.diff(before, after), before, after) { symbol, value in
            EquationMorph.origin(of: value, for: symbol, in: definitions)
        }
    }

    private func rowMorphs(_ from: String, _ to: String) -> [EquationMorph.RowMorph]? {
        if case .morph(let rows) = EquationMorph.plan(from: from, to: to) { return rows }
        return nil
    }

    // MARK: Matching

    @Test func theSamePieceWrittenTwoWaysIsOneKey() {
        let key = { (latex: String) in EquationMorph.tokens(latex).map(\.key) }
        #expect(key("x^{2} − 1") == key("x^2 - 1"))
        #expect(key("x²") == key("x^{2}"))
        #expect(key("3 \\cdot 4") == key("3 \\times 4"))
        #expect(key("3·4") == key("3 \\times 4"))
        #expect(key("a \\le b \\lor c") == key("a \\leq b \\vee c"))
        #expect(key("0{,}05") == key("0,05"))
        // A superscript run is one script.
        #expect(EquationMorph.key("x¹⁰") == "x^{10}")
    }

    @Test func writtenSpaceIsKeptForTheLayout() {
        let tokens = EquationMorph.tokens(#"x = -1 \quad \vee \quad x = 3"#)
        #expect(tokens.map(\.latex) == ["x", "=", "-", "1", "\\vee", "x", "=", "3"])
        #expect(tokens[4].spaceBefore == 1 && tokens[5].spaceBefore == 1 && tokens[1].spaceBefore == 0)
        // It shifts what follows by exactly that much.
        let lefts = EquationMorph.positions(widths: [10, 10], weights: [0.5, 0.5], fixed: [0, 6], whole: 26)
        #expect(lefts == [0, 16])
    }

    @Test func aBracketGroupWrittenElsewhereMovesWhole() {
        let changes = EquationMorph.diff(EquationMorph.tokens("3(x-3)(x+1)"), EquationMorph.tokens("3(x+1)(x-3)"))
        #expect(!changes.contains { if case .cancel = $0 { true } else if case .appear = $0 { true } else if case .merge = $0 { true } else { false } })
        #expect(EquationMorph.matchRatio(changes, 11, 11) == 1)
    }

    @Test func aMultiplicationSignWrittenOrLeftOutIsNotStruck() {
        let tokens = EquationMorph.tokens(#"2 \cdot x + 1"#)
        #expect(!EquationMorph.strikes(tokens[1]))
        #expect(EquationMorph.strikes(tokens[0]) && EquationMorph.strikes(tokens[3]))
    }

    // MARK: Rows

    @Test func anAlignedBlockIsReadAsRowsOnItsColumn() throws {
        let rows = try #require(EquationMorph.rows(#"\begin{aligned} 3x^2 - 6x - 9 &= 0 \\[2pt] &\iff 3(x - 3)(x + 1) = 0 \\ x = 3 \end{aligned}"#))
        #expect(rows.count == 3)
        #expect(rows[0].column == 7 && rows[0].tokens[7].key == "=")
        // An empty left cell: the column is the row's start.
        #expect(rows[1].column == 0 && rows[1].tokens[0].key == "\\iff")
        // No mark: the row is all in the first column, so it ends at the column.
        #expect(rows[2].column == 3)
        #expect(EquationMorph.rows("x = 1")?.first?.column == nil)
        // A table or cases is not rows to morph.
        #expect(EquationMorph.rows(#"\begin{array}{c|c} x & 1 \\ \hline y & 2 \end{array}"#) == nil)
        #expect(EquationMorph.rows(#"\begin{cases} x & y \\ z & w \end{cases}"#) == nil)
    }

    @Test func rowsArePairedWithTheRowsTheyGrowOutOf() throws {
        let before = try #require(EquationMorph.rows(#"\begin{aligned} y &= 2x + 1 \\ 3x &= 6 \end{aligned}"#))
        let after = try #require(EquationMorph.rows(#"\begin{aligned} 3x &= 6 \\ x &= 2 \\ y &= 2 \cdot 2 + 1 \end{aligned}"#))
        let pairs = EquationMorph.pairRows(before, after).map { [$0.0, $0.1] }
        // In order: "3x = 6" stays "3x = 6"; the first row has no later row to pair with in order.
        #expect(pairs == [[1, 0]])
    }

    @Test func aLineBecomingABlockMorphsIntoItsMatchingRowAndTheOthersComeIn() throws {
        let rows = try #require(rowMorphs(
            "f'(x) = 3x^2 - 6x - 9",
            #"\begin{aligned} 3x^2 - 6x - 9 &= 0 \\ 3(x^2 - 2x - 3) &= 0 \\ 3(x - 3)(x + 1) &= 0 \end{aligned}"#
        ))
        let paired = try #require(rows.first { $0.from != nil && $0.to != nil })
        #expect(paired.from == 0 && paired.to == 0)
        #expect(rows.filter { $0.from == nil }.compactMap(\.to).sorted() == [1, 2])
        // The polynomial is kept; f'(x) goes.
        #expect(paired.changes.filter { if case .keep = $0 { true } else { false } }.count >= 7)
    }

    @Test func twoBlocksKeepTheirAlignmentColumnInPlace() {
        // Row 0 "x = 1" has its column at 10, row 1 "3x + 2 = 5" at 40: the first row shifts right
        // so the two "=" line up.
        let layout = EquationMorph.blockLayout(widths: [30, 60], columns: [10, 40], ascents: [10, 10], descents: [4, 4], height: 34)
        #expect(layout.lefts == [30, 0])
        #expect(layout.lefts[0] + 10 == layout.lefts[1] + 40)
        #expect(layout.baselines == [10, 30])
        #expect(layout.width == 60)
        // Two blocks with the same rows morph with the "=" kept.
        let block = #"\begin{aligned} x + 1 &= 3 \\ x &= 2 \end{aligned}"#
        let next = #"\begin{aligned} x + 1 &= 3 \\ x &= 3 - 1 \\ x &= 2 \end{aligned}"#
        guard case .morph(let rows) = EquationMorph.plan(from: block, to: next) else { Issue.record("blocks should morph"); return }
        #expect(rows.contains { $0.from == 0 && $0.to == 0 && $0.changes.allSatisfy { if case .keep = $0 { true } else { false } } })
    }

    // MARK: Factor out

    @Test func aCommonFactorGathersInFrontOfTheBracket() {
        let changes = refined("6x - 6 = 0", "6(x - 1) = 0")
        // The second 6 travels into the first, now in front of the bracket; nothing is struck out.
        #expect(changes.contains(.gather(from: 3, into: 0)))
        #expect(!changes.contains { if case .cancel = $0 { true } else { false } })
        guard case .morph = EquationMorph.plan(from: "6x - 6 = 0", to: "6(x - 1) = 0") else { Issue.record("a factor-out should morph"); return }
    }

    @Test func factoringKeepsTheFactorInFrontAndRegroupsTheRest() {
        let changes = refined("3x^2 - 6x - 9", "3(x^2 - 2x - 3)")
        #expect(changes.first == .keep(from: 0, to: 0))
        #expect(changes.contains(.appear(to: 1)))
        // 6 becomes 2 and 9 becomes 3, each in its own place; the closing bracket comes in.
        #expect(changes.contains(.merge(from: [3], into: 4)))
        #expect(changes.contains(.merge(from: [6], into: 7)))
        guard case .morph = EquationMorph.plan(from: "3x^2 - 6x - 9", to: "3(x^2 - 2x - 3)") else { Issue.record("should morph"); return }
        guard case .morph = EquationMorph.plan(from: "3(x^2 - 2x - 3)", to: "3(x - 3)(x + 1)") else { Issue.record("should morph"); return }
    }

    @Test func aRepeatedLetterThatIsNotATermOfASumDoesNotGather() {
        // "PP" and "Pp" are names, not terms: no sign between the copies.
        let changes = refined(#"PP: \frac{1}{4} \qquad Pp: \frac{1}{4}"#, #"P(pp) = \frac{1}{4}"#)
        #expect(!changes.contains { if case .gather = $0 { true } else { false } })
    }

    // MARK: Substitution

    @Test func aLetterGivenItsValueIsASubstitution() {
        let changes = refined(#"C_{n}=C_{0}\,(1+r)^{n}"#, #"C_{10}=1000\,(1+0{,}05)^{10}"#)
        #expect(changes.contains(.substitute(from: [2], into: 2, origin: nil)))
        #expect(changes.contains(.substitute(from: [6], into: 6, origin: nil)))
        // A letter becoming another letter is only replaced.
        #expect(changes.contains(.merge(from: [0], into: 0)))
        // Half a match each: the shape held.
        let before = EquationMorph.tokens(#"C_{n}=C_{0}\,(1+r)^{n}"#), after = EquationMorph.tokens(#"C_{10}=1000\,(1+0{,}05)^{10}"#)
        #expect(EquationMorph.confidence(changes, before, after) > EquationMorph.matchRatio(EquationMorph.diff(before, after), before.count, after.count))
    }

    @Test func aValueFliesFromWhereItWasGiven() throws {
        let block = #"\begin{aligned} r &= 0{,}05 \\ C &= C_0(1 + r) \end{aligned}"#
        let rows = try #require(rowMorphs(block, #"C = C_0(1 + 0{,}05)"#))
        let paired = try #require(rows.first { $0.from == 1 && $0.to == 0 })
        #expect(paired.changes.contains(.substitute(from: [6], into: 6, origin: EquationMorph.Origin(row: 0, index: 2))))
        // The definition row leaves whole.
        #expect(rows.contains { $0.from == 0 && $0.to == nil })
    }

    @Test func aValueWithNoDefinitionDropsInPlace() {
        #expect(EquationMorph.origin(of: "2", for: "x", in: EquationMorph.rows("y = 3") ?? []) == nil)
        #expect(EquationMorph.isSymbol("v_{0y}") && EquationMorph.isSymbol("\\theta") && EquationMorph.isSymbol("C_0"))
        #expect(!EquationMorph.isSymbol("\\frac{a}{b}") && !EquationMorph.isSymbol("12"))
        #expect(EquationMorph.isValue("0,05") && EquationMorph.isValue("\\frac{1}{2}") && !EquationMorph.isValue("x"))
    }

    // MARK: Simplification

    @Test func termsWorkedOutIntoOneCombine() {
        let changes = refined("y = -1 - 3 + 9 + 5", "y = 10")
        #expect(changes.contains { if case .combine(let from, 2) = $0 { from.count >= 6 } else { false } })
    }

    @Test func aTermAndItsOppositeAreStruckOut() {
        let changes = refined("a = 5 + k - k + 2", "a = 7")
        // "+ k" and "− k" struck; 5 + 2 worked out into 7.
        for index in 3...6 { #expect(changes.contains(.cancel(from: index)), "piece \(index) should be struck") }
        #expect(changes.contains(.combine(from: [2, 7, 8], into: 2)))
    }

    @Test func everyPieceIsAccountedForOnceAfterRefining() {
        let cases = [
            ("6x - 6 = 0", "6(x - 1) = 0"), ("a = 5 + k - k + 2", "a = 7"), ("y = -1 - 3 + 9 + 5", "y = 10"),
            (#"C_{n}=C_{0}\,(1+r)^{n}"#, #"C_{10}=1000\,(1+0{,}05)^{10}=1000\times 1{,}05^{10}"#),
            ("3(x-3)(x+1) = 0", "3(x+1)(x-3) = 0"), ("2x + 2y", "2(x + y)"),
        ]
        for (from, to) in cases {
            let before = EquationMorph.tokens(from), after = EquationMorph.tokens(to)
            var used: [Int] = [], made: [Int] = []
            for change in refined(from, to) {
                switch change {
                case .keep(let a, let b), .move(let a, let b): used.append(a); made.append(b)
                case .cancel(let a): used.append(a)
                case .gather(let a, _): used.append(a)
                case .merge(let a, let b), .combine(let a, let b), .substitute(let a, let b, _): used += a; made.append(b)
                case .appear(let b): made.append(b)
                }
            }
            #expect(used.sorted() == Array(before.indices), "\(from) → \(to)")
            #expect(made.sorted() == Array(after.indices), "\(from) → \(to)")
        }
    }

    @Test func unrelatedLinesStillCrossfade() {
        #expect(EquationMorph.plan(from: "a+b+c", to: #"\sqrt{y}\approx 7"#) == .crossfade(.lowMatch))
        #expect(EquationMorph.plan(from: #"\text{PP}"#, to: #"\begin{aligned} m &= 3 \\ n &= 4 \end{aligned}"#) == .crossfade(.lowMatch))
    }

    // MARK: Rows worked out one after another

    private let cubic = #"\begin{aligned} 3x^2 - 6x - 9 &= 0 \\ 3(x^2 - 2x - 3) &= 0 \\ 3(x - 3)(x + 1) &= 0 \end{aligned}"#

    @Test func eachNewRowGrowsOutOfTheRowAboveInTurn() throws {
        let rows = try #require(rowMorphs("f'(x) = 3x^2 - 6x - 9", cubic))
        let second = try #require(rows.first { $0.to == 1 }), third = try #require(rows.first { $0.to == 2 })
        #expect(second.from == nil && second.previous == 0 && second.stage == 1)
        #expect(third.from == nil && third.previous == 1 && third.stage == 2)
        // The first row comes from the old line, first.
        #expect(rows.first { $0.to == 0 }?.stage == 0)
        // Worked out, not faded in: the "3", the "x" and the "= 0" come down from the row above.
        let found = { (row: EquationMorph.RowMorph) in
            row.changes.filter { if case .keep = $0 { true } else if case .move = $0 { true } else { false } }.count
        }
        #expect(found(second) >= 5 && found(third) >= 5)
    }

    @Test func aChainedRowAccountsForEveryPieceOfBothRows() throws {
        let rows = try #require(rowMorphs("f'(x) = 3x^2 - 6x - 9", cubic))
        let block = try #require(EquationMorph.rows(cubic))
        for row in rows {
            guard let above = row.previous, let to = row.to else { continue }
            var made: [Int] = []
            for change in row.changes {
                switch change {
                case .keep(_, let b), .move(_, let b), .merge(_, let b), .appear(let b), .combine(_, let b), .substitute(_, let b, _): made.append(b)
                case .cancel, .gather: break
                }
            }
            #expect(made.sorted() == Array(block[to].tokens.indices), "row \(to) from \(above)")
            // No value flies from the old line into a row worked out from the new one.
            #expect(!row.changes.contains { if case .substitute(_, _, let origin) = $0 { origin != nil } else { false } })
        }
    }

    @Test func aFormulaIsGivenItsDataThenWorkedOutRowByRow() throws {
        let rows = try #require(rowMorphs(
            "v = v_0 + a t", #"\begin{aligned} v &= v_0 + a t \\ v &= 5 + 2 \cdot 3 \\ v &= 11 \end{aligned}"#
        ))
        let data = try #require(rows.first { $0.to == 1 }), sum = try #require(rows.first { $0.to == 2 })
        // The formula is kept as it is as the first row: the data come in at once, the sum after.
        #expect(data.previous == 0 && data.stage == 0 && sum.previous == 1 && sum.stage == 1)
        // Each letter drops its value in; the "·" now written comes in between them.
        let given = data.changes.compactMap { if case .substitute(let from, let into, _) = $0 { [from[0], into] } else { nil } }
        #expect(given == [[2, 2], [4, 4], [5, 6]])
        #expect(data.changes.contains(.appear(to: 5)))
        // 5 + 2·3 is worked out into 11.
        #expect(sum.changes.contains { if case .combine(let from, 2) = $0 { from == [2, 3, 4, 5, 6] } else { false } })
    }

    @Test func aRowUnlikeTheOneAboveComesInWholeInItsTurn() throws {
        let rows = try #require(rowMorphs("a + b = 0", #"\begin{aligned} a + b + c &= 0 \\ \sqrt{y} &\approx 7 \end{aligned}"#))
        let last = try #require(rows.first { $0.to == 1 })
        #expect(last.previous == nil && last.stage == 1)
        #expect(last.changes.allSatisfy { if case .appear = $0 { true } else { false } })
    }

    @Test func stagesPlayOneAfterAnother() {
        // One stage is the whole morph.
        #expect(EquationMorph.stageTime(0.3, stage: 0, stages: 1) == 0.3)
        #expect(EquationMorph.length(stages: 1) == 1 && EquationMorph.length(stages: 3) > 2)
        for step in 0...400 {
            let t = Double(step) / 400
            let stages = (0..<3).map { EquationMorph.stageTime(t, stage: $0, stages: 3) }
            // A later row has not started until the one before it has finished.
            #expect(stages[1] == 0 || stages[0] == 1, "t=\(t)")
            #expect(stages[2] == 0 || stages[1] == 1, "t=\(t)")
        }
        #expect(EquationMorph.stageTime(1, stage: 2, stages: 3) == 1)
        #expect(EquationMorph.stageTime(0, stage: 0, stages: 3) == 0)
    }

    @Test func evenPacingIsTheFixedRhythm() {
        let pacing = EquationMorph.Pacing.even(stage: 2, stages: 3)
        #expect(pacing.starts == [0, 2, 3.6] && pacing.lengths == [2, 1.6, 1.6])
        #expect(abs(pacing.total - 2 * EquationMorph.length(stages: 3)) < 1e-9)
        for step in 0...200 {
            let t = Double(step) / 200
            #expect(abs(pacing.stageTime(t * pacing.total, stage: 1) - EquationMorph.stageTime(t, stage: 1, stages: 3)) < 1e-9)
        }
        // Rows past the last given play with the last; before its start a row has not begun.
        #expect(pacing.stageTime(5.2, stage: 7) == 1 && pacing.stageTime(1, stage: 2) == 0)
    }

    @Test func aBlockStagesOnePerRowWorkedOut() {
        #expect(EquationMorph.stages(from: "6x - 6 = 0", to: "6(x - 1) = 0") == 1)
        #expect(EquationMorph.stages(from: "f'(x) = 3x^2 - 6x - 9", to: Self.cubicBlock) == 3)
    }

    static let cubicBlock = #"\begin{aligned} 3x^2 - 6x - 9 &= 0 \\ 3(x^2 - 2x - 3) &= 0 \\ 3(x - 3)(x + 1) &= 0 \implies x = -1 \ \vee\ x = 3 \end{aligned}"#

    @Test func aBlocksRowsEndWhereTheTypesetBlockDrawsThem() throws {
        // The last frame gives way to the block typeset whole: its rows must not jump there.
        for (from, to) in [
            ("f'(x) = 3x^2 - 6x - 9", Self.cubicBlock),
            ("v = v_0 + a t", #"\begin{aligned} v &= v_0 + a t \\ v &= 5 + 2 \cdot 3 \\ v &= 11 \end{aligned}"#),
        ] {
            let rows = try #require(rowMorphs(from, to))
            let laid = try #require(EquationMorphView.Laid(from: from, to: to, fontSize: 21, rows: rows))
            let whole = try #require(MathLabel.render(MathView.resolvingColors(LatexText.normalized(to)), fontSize: 21))
            let ink = try #require(EquationMorphView.Ink(whole.image))
            for row in laid.after.indices {
                let drawn = try #require(EquationMorphView.Ink.bounds(of: laid.after[row]))
                let typeset = try #require(ink.bounds(top: drawn.top - 2, bottom: drawn.bottom + 2))
                #expect(abs(drawn.left - typeset.left) <= 0.5 && abs(drawn.right - typeset.right) <= 0.5, "\(to) row \(row): \(drawn) vs \(typeset)")
                #expect(abs(drawn.top - typeset.top) <= 0.5 && abs(drawn.bottom - typeset.bottom) <= 0.5, "\(to) row \(row): \(drawn) vs \(typeset)")
            }
        }
    }

    @Test func everyPieceSitsWhereTheTypesetLineDrawsIt() throws {
        // Laid at their final places, nothing shifts inside a row while pieces fade and the
        // typeset line takes over (as around "−1 ∨" did). Written with \quad as a model writes it.
        let quads = ProblemSolution.Card(title: "", latex: Self.cubicBlock.replacingOccurrences(of: #"\ \vee\ "#, with: #"\quad \vee \quad "#)).latex
        for (from, to) in [("f'(x) = 3x^2 - 6x - 9", quads), ("x + 1 = 0 \\vee x - 3 = 0", "x = -1 \\vee x = 3")] {
            let rows = try #require(rowMorphs(from, to))
            let laid = try #require(EquationMorphView.Laid(from: from, to: to, fontSize: 21, rows: rows), "\(to)")
            let whole = try #require(MathLabel.render(MathView.resolvingColors(LatexText.normalized(to)), fontSize: 21))
            let ink = try #require(EquationMorphView.Ink(whole.image))
            for placed in laid.after.joined() {
                let piece = try #require(EquationMorphView.Ink(placed.image))
                let found = try #require(ink.locate(piece, near: CGPoint(x: placed.x, y: placed.y), reach: 3), "\(to): a piece not on its ink")
                #expect(abs(found.x - placed.x) <= 0.5 && abs(found.y - placed.y) <= 0.5, "\(to): \(placed.x),\(placed.y) vs \(found)")
            }
        }
    }

    @Test func aRowFitStretchesOntoTheWholesInk() {
        let fit = EquationMorphView.Ink.Fit(from: (10, 110), to: (13, 108), dy: 1.5)
        #expect(fit.x(10) == 13 && fit.x(110) == 108 && fit.x(60) == 60.5)
        // A row too narrow to stretch only shifts.
        #expect(EquationMorphView.Ink.Fit(from: (5, 5.5), to: (8, 9), dy: 0).x(20) == 23)
    }

    @Test func theMorphIsTallEnoughForEverythingItDraws() throws {
        // Typesets: the frame is the new block's height, or more where an old piece reaches lower.
        let pairs = [
            ("f'(x) = 3x^2 - 6x - 9", cubic),
            (#"\begin{aligned} x + 1 &= 3 \\ x &= 3 - 1 \\ x &= 2 \end{aligned}"#, "x = 2"),
        ]
        for (from, to) in pairs {
            let prepared = try #require(EquationMorphView.prepared(from: from, to: to, fontSize: 21), "\(from) → \(to)")
            let laid = prepared.laid
            #expect(laid.extent >= laid.height)
            for placed in (laid.before + laid.after).joined() {
                #expect(placed.y + placed.height <= laid.extent + 0.01)
            }
        }
        #expect(try #require(EquationMorphView.prepared(from: "f'(x) = 3x^2 - 6x - 9", to: cubic, fontSize: 21)).stages == 3)
    }

    // MARK: Timing

    @Test func newMotionsKeepWhatGoesAndWhatComesApart() {
        typealias Timing = EquationMorph.Timing
        for step in 0...200 {
            let t = Double(step) / 200
            // A flown value shows only once the letter it replaces is gone.
            #expect(Timing.flying(t) == 0 || Timing.outgoing(t) == 0, "both visible at t=\(t)")
            // Combined terms have closed in by the time they are gone.
            if Timing.outgoing(t) == 0 { #expect(Timing.closeIn(t) == 1) }
        }
        // A gathered copy is there while it travels and gone once it lands on its twin.
        #expect(Timing.gathering(Timing.travelStart) == 1 && Timing.gathering(Timing.travelEnd) == 0)
        #expect(Timing.fly(Timing.inStart) == 0 && Timing.fly(1) == 1)
    }
}
