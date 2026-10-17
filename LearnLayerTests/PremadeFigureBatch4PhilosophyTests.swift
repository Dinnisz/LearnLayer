import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor struct PremadeArgumentMapTests {
    private func check(_ premises: [String], _ conclusion: String) throws -> ArgumentCheck {
        ArgumentCheck(premises: try premises.map { try parsed($0) }, conclusion: try parsed(conclusion))
    }

    @Test func theClassicFormsAreValidOrNotAsTheTextbooksSay() throws {
        let expected: [String: Bool] = [
            "modusPonens": true, "modusTollens": true, "hypotheticalSyllogism": true, "disjunctiveSyllogism": true,
            "affirmingConsequent": false, "denyingAntecedent": false, "validButUnsound": true,
        ]
        #expect(expected.count == PremadeFigure.argumentForms.count)
        for form in PremadeFigure.argumentForms {
            let argument = try check(form.premises, form.conclusion)
            #expect(argument.isValid == expected[form.key], "\(form.key)")
        }
        // A valid form has no row with true premises and a false conclusion, and the invalid ones have exactly the textbook one.
        let affirming = try check(["p -> q", "q"], "p")
        #expect(affirming.counterexample.map { affirming.rows[$0] } == ["p": false, "q": true])
        let denying = try check(["p -> q", "!p"], "!q")
        #expect(denying.counterexample.map { denying.rows[$0] } == ["p": false, "q": true])
    }

    @Test func onlyRowsWithTruePremisesDecideValidity() throws {
        let ponens = try check(["p -> q", "p"], "q")
        #expect(ponens.criticalRows == [0])
        let syllogism = try check(["p -> q", "q -> r"], "p -> r")
        #expect(syllogism.rows.count == 8)
        for row in syllogism.criticalRows { #expect(syllogism.conclusion.evaluate(syllogism.rows[row])) }
        let contradictory = try check(["p", "!p"], "q")
        #expect(contradictory.criticalRows.isEmpty && contradictory.isValid)
        #expect(try check(["p | q"], "p").isValid == false)
        #expect(try check(["p & q"], "p").isValid)
        #expect(try check(["p"], "p | q").isValid)
    }

    private func highlightRows(_ scene: Illustration) -> [(color: String, y: Double)] {
        Batch4Check.shownElements(scene, kind: .rect, at: 0.95 * (scene.duration ?? 0)).compactMap { element in
            guard let color = element.color, color == "accent" || color == "second",
                  let x = Batch4Check.number(element.x, scene), x > 5.2,
                  let y = Batch4Check.number(element.y, scene), let h = Batch4Check.number(element.h, scene), h < 0.5 else { return nil }
            return (color, y + h / 2)
        }
    }

    @Test func modusPonensIsValidAndSound() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("argumentMap", #"{"form": "modusPonens"}"#)))
        let table = try #require(DrawnTruthTable(scene))
        #expect(table.headers == ["p", "q", "p → q", "p", "q"])
        #expect(table.rows == [[true, true, true, true, true], [true, false, false, true, false], [false, true, true, false, true], [false, false, true, false, false]])
        let labels = Batch4Check.finalShown(scene).map(\.text)
        for text in ["Modus ponens", "Se chove, a rua fica molhada.", "Chove.", "Logo, a rua fica molhada.", "P1", "P2", "C",
                     "Válido: premissas verdadeiras ⇒ conclusão verdadeira", "Sólido: válido e premissas verdadeiras"] {
            #expect(labels.contains(text), "\(text)")
        }
        // One row has true premises, and the conclusion is true in it.
        let marked = highlightRows(scene)
        #expect(marked.count == 1 && marked[0].color == "accent")
    }

    @Test func affirmingTheConsequentShowsItsCounterexampleRow() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("argumentMap", #"{"form": "affirmingConsequent"}"#)))
        let labels = Batch4Check.finalShown(scene).map(\.text)
        #expect(labels.contains("Inválido: contraexemplo com p = F; q = V"))
        #expect(labels.contains("Inválido: não pode ser sólido"))
        let marked = highlightRows(scene).sorted { $0.y > $1.y }
        // Rows with true premises: p, q = V, V and F, V; the second one is the counterexample, in the other colour.
        #expect(marked.map(\.color) == ["accent", "second"])
        let table = try #require(DrawnTruthTable(scene))
        let rowYs = Batch4Check.finalShown(scene).filter { $0.text == "V" || $0.text == "F" }.map(\.y)
        let ys = Set(rowYs.map { String(format: "%.3f", $0) }).compactMap { Double($0) }.sorted(by: >)
        #expect(abs(marked[1].y - ys[2]) < 0.01)
        #expect(table.rows[2].prefix(2).map { $0 } == [false, true])
    }

    @Test func aValidArgumentWithAFalsePremiseIsNotSound() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("argumentMap", #"{"form": "validButUnsound"}"#)))
        let labels = Batch4Check.finalShown(scene).map(\.text)
        #expect(labels.contains("Válido: premissas verdadeiras ⇒ conclusão verdadeira"))
        #expect(labels.contains("Válido, mas não sólido: P1 falsa"))
        #expect(!labels.contains("Sólido: válido e premissas verdadeiras"))
    }

    @Test func yourOwnPremisesAndTextsAreChecked() throws {
        let valid = try #require(Batch4Check.compile(PremadeFigure.sample("argumentMap", #"{"premises": ["p & q"], "conclusion": "p", "premiseTexts": ["Chove e faz frio."], "conclusionText": "Logo, chove.", "premisesTrue": [true]}"#)))
        let labels = Batch4Check.finalShown(valid).map(\.text)
        #expect(labels.contains("Chove e faz frio.") && labels.contains("Logo, chove."))
        #expect(labels.contains("Válido: premissas verdadeiras ⇒ conclusão verdadeira"))
        #expect(labels.contains("Sólido: válido e premissas verdadeiras"))
        let invalid = try #require(Batch4Check.compile(PremadeFigure.sample("argumentMap", #"{"premises": ["p | q"], "conclusion": "p"}"#)))
        let invalidLabels = Batch4Check.finalShown(invalid).map(\.text)
        // Without texts of its own the boxes show the formulas; p ∨ q, p fails when p is false and q true.
        #expect(invalidLabels.contains("p ∨ q") && invalidLabels.contains("Logo, p"))
        #expect(invalidLabels.contains("Inválido: contraexemplo com p = F; q = V"))
        let inconsistent = try #require(Batch4Check.compile(PremadeFigure.sample("argumentMap", #"{"premises": ["p", "!p"], "conclusion": "q"}"#)))
        #expect(Batch4Check.finalShown(inconsistent).map(\.text).contains("Válido, mas as premissas são incompatíveis"))
        // Texts that do not fit their box, or a table that is too wide, are refused rather than squeezed.
        #expect(PremadeFigure.sample("argumentMap", #"{"premises": ["p -> q", "q -> r"], "conclusion": "p -> r", "premiseTexts": ["uma frase muito longa que nunca cabe em duas linhas de caixa porque tem demasiadas palavras para isso mesmo", "x"], "conclusionText": "y"}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("argumentMap", #"{"premises": ["(p -> q) <-> (!q -> !p)", "(r & q) | (p -> r)"], "conclusion": "(p | q) -> (q & r)"}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func theFormSliderWalksThroughTheSevenForms() throws {
        let figure = PremadeFigure.sample("argumentMap", #"{"form": "modusPonens"}"#)
        let scene = try #require(Batch4Check.compile(figure))
        #expect(scene.parameters?.map(\.name) == ["form"] && scene.parameters?.first?.max == 6)
        for (index, form) in PremadeFigure.argumentForms.enumerated() {
            let built = try #require(Batch4Check.compile(figure.mergingParameters(["form": Double(index)])))
            #expect(Batch4Check.finalShown(built).map(\.text).contains(form.name.pt), "\(form.key)")
            #expect(Batch4Check.problems(built, name: form.key).isEmpty)
        }
    }

    // MARK: Layout of every sample and form, in both languages

    /// Every argumentMap in the gallery, each classic form, and written arguments of one, two and three variables.
    private var everyArgumentMap: [PremadeFigure] {
        var figures = PremadeFigure.batch4Gallery.filter { $0.type == "argumentMap" }
        for index in 0..<PremadeFigure.argumentForms.count { figures.append(PremadeFigure.sample("argumentMap", "{\"form\": \(index)}")) }
        figures += [
            PremadeFigure.sample("argumentMap", #"{"premises": ["p -> q", "q -> r"], "conclusion": "p -> r"}"#),
            PremadeFigure.sample("argumentMap", #"{"premises": ["p -> q", "q -> r"], "conclusion": "p -> r", "premisesTrue": [true, false]}"#),
            PremadeFigure.sample("argumentMap", #"{"premises": ["p -> q", "q -> r"], "conclusion": "r -> p"}"#),
            PremadeFigure.sample("argumentMap", #"{"premises": ["p | q"], "conclusion": "p"}"#),
            PremadeFigure.sample("argumentMap", #"{"premises": ["p & q"], "conclusion": "p", "premisesTrue": [true]}"#),
            PremadeFigure.sample("argumentMap", #"{"premises": ["p", "!p"], "conclusion": "q"}"#),
            PremadeFigure.sample("argumentMap", #"{"premises": ["p"], "conclusion": "p"}"#),
        ]
        return figures
    }

    private struct Shown {
        let text: String
        let minX: Double, maxX: Double, minY: Double, maxY: Double
        init(_ label: (text: String, x: Double, y: Double)) {
            text = label.text
            // Every label of an argument map is centred; the width is the conservative one text is wrapped to.
            let width = Double(label.text.count) * PremadeFigure.textCharWidth
            minX = label.x - width / 2
            maxX = label.x + width / 2
            minY = label.y - LabelBoard.labelHeight / 2
            maxY = label.y + LabelBoard.labelHeight / 2
        }
        func intersects(minX otherMinX: Double, maxX otherMaxX: Double, minY otherMinY: Double, maxY otherMaxY: Double) -> Bool {
            minX < otherMaxX && otherMinX < maxX && minY < otherMaxY && otherMinY < maxY
        }
    }

    private func layoutProblems(_ scene: Illustration, name: String) -> [String] {
        let time = 0.95 * (scene.duration ?? 0)
        let labels = Batch4Check.shownLabels(scene, at: time)
        let shown = labels.map(Shown.init)
        var found: [String] = []

        // The table: the header row and the V/F (or T/F) cells.
        let header = shown.filter { abs(($0.minY + $0.maxY) / 2 - 4.95) < 0.001 }.sorted { $0.minX < $1.minX }
        let cells = labels.filter { $0.y < 4.7 && ["V", "F", "T"].contains($0.text) }.map(Shown.init)
        guard !header.isEmpty, !cells.isEmpty else { return ["\(name): no truth table was drawn"] }
        let table = (minX: (header + cells).map(\.minX).min()! - 0.05, maxX: (header + cells).map(\.maxX).max()! + 0.05,
                     minY: cells.map(\.minY).min()! - 0.05, maxY: header.map(\.maxY).max()! + 0.05)

        // 1. The verdict and the soundness text (every longer label in the bottom strip) stay clear of the table.
        let bottomText = labels.filter { $0.y < 1.6 && $0.text.count > 1 }.map(Shown.init)
        if bottomText.isEmpty { found.append("\(name): no verdict was drawn") }
        for text in bottomText where text.intersects(minX: table.minX, maxX: table.maxX, minY: table.minY, maxY: table.maxY) {
            found.append("\(name): “\(text.text)” runs into the truth table")
        }

        // 2. The header cells do not touch each other.
        for (left, right) in zip(header, header.dropFirst()) where right.minX - left.maxX < 0.1 {
            found.append("\(name): header “\(left.text)” and “\(right.text)” are squashed together")
        }

        // 3. Text in a box keeps padding from the box's edges, and from the P1/P2/C label beside it.
        let boxes = Batch4Check.boxSpans(scene, at: time).filter { $0.minX < 2 }
        let tags = shown.filter { $0.text == "C" || ($0.text.count == 2 && $0.text.hasPrefix("P")) }
        if boxes.isEmpty { found.append("\(name): no boxes were drawn") }
        for box in boxes {
            let inside = shown.filter { $0.minX < box.maxX && $0.maxX > box.minX && ($0.minY + $0.maxY) / 2 > box.minY && ($0.minY + $0.maxY) / 2 < box.maxY }
            for text in inside {
                if text.minX < box.minX + 0.15 || text.maxX > box.maxX - 0.15 { found.append("\(name): “\(text.text)” is too close to the edge of its box") }
                for tag in tags where tag.maxX < box.minX && ((tag.minY + tag.maxY) / 2 > box.minY && (tag.minY + tag.maxY) / 2 < box.maxY) {
                    if text.minX - tag.maxX < 0.15 { found.append("\(name): “\(text.text)” touches “\(tag.text)”") }
                }
            }
        }
        return found
    }

    @Test func everyArgumentMapKeepsItsTextApartInBothLanguages() throws {
        for figure in everyArgumentMap {
            for language in ["Portuguese (Portugal)", "English"] {
                let name = "\(figure.params) in \(language)"
                let scene = try #require(Batch4Check.compile(figure, language: language), "\(name) did not compile")
                let found = layoutProblems(scene, name: name)
                #expect(found.isEmpty, "\(found.prefix(4))")
                let everything = Batch4Check.problems(scene, name: name)
                #expect(everything.isEmpty, "\(everything.prefix(4))")
            }
        }
    }

    @Test func everyTableCellLiesInsideTheTableAndItsHighlight() throws {
        for figure in everyArgumentMap {
            for language in ["Portuguese (Portugal)", "English"] {
                let name = "\(figure.params) in \(language)"
                let scene = try #require(Batch4Check.compile(figure, language: language), "\(name) did not compile")
                let labels = Batch4Check.finalShown(scene)
                let header = labels.filter { abs($0.y - 4.95) < 0.001 }
                let cells = labels.filter { $0.y < 4.7 && ["V", "F", "T"].contains($0.text) }
                try #require(!header.isEmpty && !cells.isEmpty, "\(name): no truth table")
                // The columns: a cell is under the header it shares its x with, and the table ends where the last header ends.
                let tableMaxX = header.map { $0.x + Double($0.text.count) * PremadeFigure.textCharWidth / 2 }.max()! + 0.05
                let tableMinX = header.map { $0.x - Double($0.text.count) * PremadeFigure.textCharWidth / 2 }.min()! - 0.05
                let halfCell = Double(1) * PremadeFigure.textCharWidth / 2
                for cell in cells {
                    #expect(cell.x - halfCell >= tableMinX && cell.x + halfCell <= tableMaxX, "\(name): “\(cell.text)” at x = \(cell.x) is outside the table")
                    #expect(header.contains { abs($0.x - cell.x) < 0.002 }, "\(name): “\(cell.text)” at x = \(cell.x) is under no header")
                }
                // Every cell of a highlighted row, including the conclusion's, is inside the highlight.
                let highlights = Batch4Check.boxSpans(scene, at: 0.95 * (scene.duration ?? 0)).filter { $0.minX > 5.2 && $0.maxY - $0.minY < 0.5 }
                // Only a figure with a row where every premise is true has a row to highlight.
                let columns = header.sorted { $0.x < $1.x }
                var variables: [String] = []
                for column in columns {
                    guard column.text.count == 1, column.text.first!.isLetter, !variables.contains(column.text) else { break }
                    variables.append(column.text)
                }
                let premiseXs = columns.dropFirst(variables.count).dropLast().map(\.x)
                let rows = Dictionary(grouping: cells) { ($0.y * 1000).rounded() }
                let hasCriticalRow = rows.values.contains { row in
                    premiseXs.allSatisfy { x in row.contains { abs($0.x - x) < 0.002 && ["V", "T"].contains($0.text) } }
                }
                if hasCriticalRow { #expect(!highlights.isEmpty, "\(name): no highlighted row") }
                for highlight in highlights {
                    let row = cells.filter { $0.y > highlight.minY && $0.y < highlight.maxY }
                    #expect(!row.isEmpty, "\(name): a highlighted row with no cells")
                    for cell in row where cell.x > highlight.minX {
                        #expect(cell.x + halfCell <= highlight.maxX, "\(name): “\(cell.text)” at x = \(cell.x) sticks out of the highlight ending at \(highlight.maxX)")
                    }
                    // The conclusion (the last column) is one of them.
                    let last = header.map(\.x).max()!
                    #expect(row.contains { abs($0.x - last) < 0.002 }, "\(name): the conclusion cell is not in the highlighted row")
                }
            }
        }
    }

    @Test func wrappedBoxTextKeepsPaddingAboveAndBelow() throws {
        for figure in everyArgumentMap {
            for language in ["Portuguese (Portugal)", "English"] {
                let name = "\(figure.params) in \(language)"
                let scene = try #require(Batch4Check.compile(figure, language: language), "\(name) did not compile")
                let time = 0.95 * (scene.duration ?? 0)
                let labels = Batch4Check.shownLabels(scene, at: time)
                for box in Batch4Check.boxSpans(scene, at: time).filter({ $0.minX < 2 }) {
                    let inside = labels.filter { $0.x > box.minX && $0.x < box.maxX && $0.y > box.minY && $0.y < box.maxY && $0.text.count > 2 }
                    for line in inside {
                        #expect(line.y + LabelBoard.labelHeight / 2 <= box.maxY - 0.03, "\(name): “\(line.text)” touches the top of its box")
                        #expect(line.y - LabelBoard.labelHeight / 2 >= box.minY + 0.03, "\(name): “\(line.text)” touches the bottom of its box")
                    }
                }
            }
        }
    }

    @Test func aWrappedSentenceIsOneLabelToReadBack() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("argumentMap", #"{"form": "modusPonens"}"#)))
        let sentences = scene.elements.compactMap(\.sentence)
        #expect(sentences == ["Se chove, a rua fica molhada.", "Logo, a rua fica molhada."])
        // Drawn in lines, one under the other.
        let time = 0.95 * (scene.duration ?? 0)
        // The premise's own box: the highest box on the left.
        let box = try #require(Batch4Check.boxSpans(scene, at: time).filter { $0.minX < 2 }.max { $0.maxY < $1.maxY })
        let lines = Batch4Check.shownLabels(scene, at: time).filter {
            $0.x > box.minX && $0.x < box.maxX && $0.y > box.minY && $0.y < box.maxY && "Se chove, a rua fica molhada.".contains($0.text) && $0.text.count > 5
        }
        #expect(lines.count == 2 && lines[0].y > lines[1].y)
    }

    @Test func aHighlightedTableRowIsNotSomethingForCellsToKeepClearOf() {
        // At 46 px per unit a row highlight of 0.42 is 19 px tall around 14 pt text: a frame, so the cell inside stays put.
        #expect(IllustrationRenderer.isTextBand(width: 134, height: 19, fontSize: 14))
        // A tall box or a square is an obstacle.
        #expect(!IllustrationRenderer.isTextBand(width: 190, height: 60, fontSize: 14))
        #expect(!IllustrationRenderer.isTextBand(width: 30, height: 20, fontSize: 14))
    }

    @Test func theWrittenThreeVariableArgumentHasRoomBesideItsTable() throws {
        let figure = PremadeFigure.sample("argumentMap", #"{"premises": ["p -> q", "q -> r"], "conclusion": "p -> r"}"#)
        let scene = try #require(Batch4Check.compile(figure))
        let table = try #require(DrawnTruthTable(scene))
        #expect(table.headers == ["p", "q", "r", "p → q", "q → r", "p → r"])
        let labels = Batch4Check.finalShown(scene).map(\.text)
        #expect(labels.contains { $0.hasPrefix("Solidez") })
    }

    @Test func englishUsesTAndFAndItsOwnSentences() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("argumentMap", #"{"form": "affirmingConsequent"}"#), language: "English"))
        let labels = Batch4Check.finalShown(scene).map(\.text)
        #expect(labels.contains("Invalid: counterexample with p = F, q = T"))
        #expect(labels.contains("If it rains, the street is wet.") && labels.contains("So it rained."))
    }
}

@Suite @MainActor struct PremadeSyllogismTests {
    private static let unconditional: Set<String> = [
        "AAA-1", "EAE-1", "AII-1", "EIO-1", "EAE-2", "AEE-2", "EIO-2", "AOO-2",
        "IAI-3", "AII-3", "OAO-3", "EIO-3", "AEE-4", "IAI-4", "EIO-4",
    ]
    private static let withImport: Set<String> = ["AAI-1", "EAO-1", "EAO-2", "AEO-2", "AAI-3", "EAO-3", "AEO-4", "AAI-4", "EAO-4"]

    private var everyMood: [Syllogism] {
        var all: [Syllogism] = []
        for figure in 1...4 {
            for major in CategoricalKind.allCases {
                for minor in CategoricalKind.allCases {
                    for conclusion in CategoricalKind.allCases {
                        all.append(Syllogism(major: major, minor: minor, conclusion: conclusion, figure: figure))
                    }
                }
            }
        }
        return all
    }

    @Test func theTraditionalFifteenAndNineValidMoodsAreExactlyTheValidOnes() {
        let all = everyMood
        #expect(all.count == 256)
        #expect(Set(all.filter { $0.verdict == .valid }.map(\.mood)) == Self.unconditional)
        #expect(Set(all.filter { $0.verdict == .validWithImport }.map(\.mood)) == Self.withImport)
        #expect(all.filter { $0.verdict == .invalid }.count == 256 - 15 - 9)
        #expect(!all.contains { $0.verdict == .incompatiblePremises })
        #expect(Set(Syllogism.names.keys) == Self.unconditional.union(Self.withImport))
        #expect(Set(Syllogism.names.values).count == 24)
    }

    @Test func figuresPlaceTheMiddleTermAsInTheTextbooks() throws {
        let barbara = try #require(Syllogism(mood: "AAA-1"))
        #expect(barbara.majorStatement == CategoricalStatement(kind: .a, subject: .middle, predicate: .predicate))
        #expect(barbara.minorStatement == CategoricalStatement(kind: .a, subject: .subject, predicate: .middle))
        #expect(barbara.conclusionStatement == CategoricalStatement(kind: .a, subject: .subject, predicate: .predicate))
        let cesare = try #require(Syllogism(mood: "EAE-2"))
        #expect(cesare.majorStatement == CategoricalStatement(kind: .e, subject: .predicate, predicate: .middle))
        #expect(cesare.minorStatement == CategoricalStatement(kind: .a, subject: .subject, predicate: .middle))
        let disamis = try #require(Syllogism(mood: "IAI-3"))
        #expect(disamis.majorStatement == CategoricalStatement(kind: .i, subject: .middle, predicate: .predicate))
        #expect(disamis.minorStatement == CategoricalStatement(kind: .a, subject: .middle, predicate: .subject))
        let camenes = try #require(Syllogism(mood: "AEE-4"))
        #expect(camenes.majorStatement == CategoricalStatement(kind: .a, subject: .predicate, predicate: .middle))
        #expect(camenes.minorStatement == CategoricalStatement(kind: .e, subject: .middle, predicate: .subject))
        #expect(Syllogism(mood: "aaa 1")?.mood == "AAA-1")
        for bad in ["AAA", "AAA-5", "AAA-0", "XAA-1", "AAAA-1", "AA-1", ""] { #expect(Syllogism(mood: bad) == nil, "\(bad)") }
    }

    @Test func theDiagramMethodAgreesWithTheProofForEveryMood() {
        for mood in everyMood {
            #expect(mood.diagramShowsConclusion == (mood.verdict == .valid), "\(mood.mood)")
        }
    }

    @Test func poleOfEveryRegionLiesInItAndAwayFromTheEdges() throws {
        for region in 1...7 {
            let pole = try #require(VennDiagram.poles[region])
            #expect(VennDiagram.region(at: pole.point) == region, "region \(region)")
            #expect(pole.clearance > 0.1, "region \(region) is too thin to mark")
        }
        #expect(VennDiagram.poles[0] == nil)
        let points = (1...7).compactMap { VennDiagram.poles[$0]?.point }
        for first in points.indices { for second in points.indices where second > first { #expect(points[first].distance(to: points[second]) > 0.4) } }
    }

    @Test func universalPremisesShadeAndParticularOnesPutACross() throws {
        // Barbara: all M are P empties M∖P, all S are M empties S∖M.
        let barbara = try #require(Syllogism(mood: "AAA-1")).vennMarks()
        #expect(barbara.count == 2)
        #expect(barbara[0].shaded == [4, 5])             // M only, S and M but not P
        #expect(barbara[1].shaded == [1, 3, 4, 5])       // S only, S and P but not M, plus the above
        #expect(barbara[1].crosses.isEmpty)
        // Ferio: no M is P empties M∩P; some S is M puts a cross in S∩M, the part left open.
        let ferio = try #require(Syllogism(mood: "EIO-1")).vennMarks()
        #expect(ferio[0].shaded == [6, 7])
        #expect(ferio[1].crosses.count == 1)
        let cross = try #require(ferio[1].crosses.first)
        #expect(cross.regions == [5])
        #expect(VennDiagram.region(at: cross.point) == 5)
        // Universal premises are drawn first, whatever their order: Datisi lists a universal premise first, Disamis second.
        let disamis = try #require(Syllogism(mood: "IAI-3"))
        #expect(disamis.drawingOrder.map(\.kind) == [.a, .i])
        // Disamis: all M are S empties M∖S; some M is P is then put in M∩P∩S, the only part left open.
        let marks = disamis.vennMarks()
        #expect(marks[0].shaded == [4, 6])
        #expect(marks[1].crosses.first?.regions == [7])
        // With nothing shaded in the way, the cross sits on the edge between its two candidate regions.
        let both = try #require(Syllogism(mood: "IIO-1")).vennMarks()
        let edge = try #require(both[0].crosses.first)
        #expect(edge.regions.count == 2)
        // "Some M is P" is about M and P, so the edge it sits on is S's.
        let circle = VennDiagram.circles[SyllogismTerm.subject.rawValue]
        #expect(abs(hypot(edge.point.x - circle.centre.x, edge.point.y - circle.centre.y) - circle.radius) < 1e-6)
    }

    @Test func sceneShowsTheNamedFormItsMarksAndItsVerdict() throws {
        let barbara = try #require(Batch4Check.compile(PremadeFigure.sample("syllogismVenn", #"{"mood": "AAA-1", "S": "gato", "M": "mamífero", "P": "animal"}"#)))
        let labels = Batch4Check.finalShown(barbara).map(\.text)
        for text in ["Silogismo AAA-1: Barbara", "S = gato  ·  M = mamífero", "P = animal", "Válido: o diagrama das premissas contém a conclusão",
                     "S", "P", "M"] {
            #expect(labels.contains(text), "\(text)")
        }
        // Each proposition is wrapped to stay inside its box, so it is read across its lines.
        let written = labels.joined(separator: " ")
        for text in ["P1: Tudo o que é mamífero é animal", "P2: Tudo o que é gato é mamífero", "C: Tudo o que é gato é animal"] {
            #expect(written.contains(text), "\(text)")
        }
        // Four shaded regions, three strokes each, and nothing else drawn as strokes in the second colour but the premises' highlight.
        let strokes = Batch4Check.shownElements(barbara, kind: .line, at: 0.95 * (barbara.duration ?? 0)).filter { $0.color == "second" }
        #expect(strokes.count == 12)
        let circles = Batch4Check.shownElements(barbara, kind: .circle, at: 0.95 * (barbara.duration ?? 0))
        #expect(circles.count == 3)
        let ferio = try #require(Batch4Check.compile(PremadeFigure.sample("syllogismVenn", #"{"mood": "EIO-1", "S": "atleta", "M": "sedentário", "P": "campeão"}"#)))
        // Two shaded regions (six strokes) and one cross (two strokes).
        #expect(Batch4Check.shownElements(ferio, kind: .line, at: 0.95 * (ferio.duration ?? 0)).filter { $0.color == "second" }.count == 8)
        let conditional = try #require(Batch4Check.compile(PremadeFigure.sample("syllogismVenn", #"{"mood": "AAI-3", "S": "gato", "M": "mamífero", "P": "animal"}"#)))
        #expect(Batch4Check.finalShown(conditional).map(\.text).contains("Válido só se nenhum termo for vazio (pressuposto existencial)"))
        #expect(Batch4Check.finalShown(conditional).map(\.text).contains("Silogismo AAI-3: Darapti"))
        let invalid = try #require(Batch4Check.compile(PremadeFigure.sample("syllogismVenn", #"{"mood": "AAA-2", "S": "gato", "M": "mamífero", "P": "animal"}"#)))
        #expect(Batch4Check.finalShown(invalid).map(\.text).contains("Inválido: o diagrama das premissas não garante a conclusão"))
        #expect(Batch4Check.finalShown(invalid).map(\.text).contains("Silogismo AAA-2"))
    }

    @Test func theFourSlidersChangeTheMoodAndKeepTheTerms() throws {
        let figure = PremadeFigure.sample("syllogismVenn", #"{"mood": "AAA-1", "S": "gato", "M": "mamífero", "P": "animal"}"#)
        let scene = try #require(Batch4Check.compile(figure))
        #expect(scene.parameters?.map(\.name) == ["major", "minor", "conclusion", "figure"])
        let moved = figure.mergingParameters(["major": 1.2])
        #expect(moved.params["mood"] == nil)
        #expect(moved.params["major"] == .number(1) && moved.params["minor"] == .number(0) && moved.params["figure"] == .number(1))
        let built = try #require(Batch4Check.compile(moved))
        #expect(Batch4Check.finalShown(built).map(\.text).contains("Silogismo EAA-1"))
        #expect(Batch4Check.finalShown(built).map(\.text).joined(separator: " ").contains("P1: Nada do que é mamífero é animal"))
        // Every one of the 256 moods can be reached from the sliders, with its own verdict.
        var seen = Set<String>()
        for mood in everyMood {
            let variant = figure.mergingParameters(["major": Double(mood.major.rawValue), "minor": Double(mood.minor.rawValue),
                                                    "conclusion": Double(mood.conclusion.rawValue), "figure": Double(mood.figure)])
            let drawn = try #require(Batch4Check.compile(variant), "\(mood.mood)")
            let labels = Batch4Check.finalShown(drawn).map(\.text)
            #expect(labels.contains { $0.hasPrefix("Silogismo \(mood.mood)") }, "\(mood.mood)")
            let verdictText: String
            switch mood.verdict {
            case .valid: verdictText = "Válido: o diagrama das premissas contém a conclusão"
            case .validWithImport: verdictText = "Válido só se nenhum termo for vazio (pressuposto existencial)"
            case .invalid: verdictText = "Inválido: o diagrama das premissas não garante a conclusão"
            case .incompatiblePremises: verdictText = "Premissas incompatíveis: nenhuma situação as satisfaz"
            }
            #expect(labels.contains(verdictText), "\(mood.mood)")
            seen.insert(mood.mood)
        }
        #expect(seen.count == 256)
    }

    @Test func everyMoodFitsItsPictureWithoutOverlap() throws {
        let figure = PremadeFigure.sample("syllogismVenn", #"{"mood": "AAA-1", "S": "sedentário", "M": "mamífero", "P": "campeão"}"#)
        for mood in everyMood {
            let variant = figure.mergingParameters(["major": Double(mood.major.rawValue), "minor": Double(mood.minor.rawValue),
                                                    "conclusion": Double(mood.conclusion.rawValue), "figure": Double(mood.figure)])
            let scene = try #require(Batch4Check.compile(variant), "\(mood.mood)")
            let found = Batch4Check.problems(scene, name: mood.mood)
            #expect(found.isEmpty, "\(found.prefix(3))")
        }
    }

    @Test func termsAndTextsMustFit() {
        #expect(PremadeFigure.sample("syllogismVenn", #"{"mood": "AAA-1", "S": "gato", "M": "mamífero", "P": "um animal enorme"}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("syllogismVenn", #"{"mood": "AAA-1", "S": "gato", "M": "", "P": "animal"}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("syllogismVenn", #"{"mood": "AAA-1", "S": "gato", "M": "mamífero", "P": "animal", "texts": ["a", "b"]}"#).compile(title: "t", language: "English") == nil)
        let own = PremadeFigure.sample("syllogismVenn", #"{"mood": "AAA-1", "S": "gato", "M": "mamífero", "P": "animal", "texts": ["Todos os mamíferos são animais.", "Todos os gatos são mamíferos.", "Logo, todos os gatos são animais."]}"#)
        let scene = own.compile(title: "t", language: "Portuguese (Portugal)")
        #expect(scene != nil)
        #expect(scene.map { Batch4Check.finalShown($0).map(\.text).joined(separator: " ").contains("P1: Todos os mamíferos são animais.") } == true)
    }
}

@Suite @MainActor struct PremadeFallaciesTests {
    @Test func everyFallacyIsDrawnAndHasItsWordsInBothLanguages() throws {
        #expect(Fallacy.all.count == 11)
        #expect(Set(Fallacy.all.map(\.key)).count == 11)
        #expect(Set(Fallacy.all.map(\.name.pt)).count == 11)
        for fallacy in Fallacy.all {
            #expect(!fallacy.premises.isEmpty && fallacy.premises.count <= 2)
            for text in fallacy.premises.flatMap({ [$0.pt, $0.en] }) + [fallacy.conclusion.pt, fallacy.conclusion.en, fallacy.flaw.pt, fallacy.flaw.en, fallacy.name.pt, fallacy.name.en] {
                #expect(!text.trimmingCharacters(in: .whitespaces).isEmpty, "\(fallacy.key)")
            }
            for language in ["Portuguese (Portugal)", "English"] {
                let scene = try #require(Batch4Check.compile(PremadeFigure.sample("fallacies", "{\"fallacy\": \"\(fallacy.key)\"}"), language: language), "\(fallacy.key) \(language)")
                let found = Batch4Check.problems(scene, name: "\(fallacy.key) \(language)")
                #expect(found.isEmpty, "\(found.prefix(3))")
            }
        }
    }

    @Test func theExampleTheNameAndTheLeapAreShown() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("fallacies", #"{"fallacy": "hastyGeneralization"}"#)))
        // Long sentences are broken into lines, in order, so the text is read by joining them.
        let labels = Batch4Check.finalShown(scene).map(\.text).joined(separator: " ")
        for text in ["Falácia: Generalização apressada", "Dois alunos da turma B fizeram barulho.", "Logo, a turma B é toda barulhenta.",
                     "✗ não se segue", "Porque falha", "P1", "C"] {
            #expect(labels.contains(text), "\(text)")
        }
        // The steps: nothing, each box, the leap, the reason.
        let playback = try #require(scene.stepPlayback)
        #expect(playback.stepCount == 1 + 2 + 2)
        let early = Batch4Check.shownLabels(scene, at: playback.boundaries[1]).map(\.text).joined(separator: " ")
        #expect(early.contains("Dois alunos da turma B fizeram barulho.") && !early.contains("Logo, a turma"))
        #expect(!Batch4Check.shownLabels(scene, at: playback.boundaries[2]).map(\.text).contains("✗ não se segue"))
        #expect(Batch4Check.shownLabels(scene, at: playback.boundaries[3]).map(\.text).contains("✗ não se segue"))
    }

    @Test func formalFallaciesAreInvalidFormsWithTheirCounterexample() throws {
        for fallacy in Fallacy.all {
            guard let formal = fallacy.formal else { continue }
            let argument = ArgumentCheck(premises: try formal.premises.map { try parsed($0) }, conclusion: try parsed(formal.conclusion))
            #expect(!argument.isValid, "\(fallacy.key) is not a fallacy")
            let scene = try #require(Batch4Check.compile(PremadeFigure.sample("fallacies", "{\"fallacy\": \"\(fallacy.key)\"}")))
            #expect(Batch4Check.finalShown(scene).map(\.text).contains("Contraexemplo: p = F; q = V"), "\(fallacy.key)")
        }
        // Their valid neighbours really are valid, so the lesson is the difference.
        #expect(try ArgumentCheck(premises: [parsed("p -> q"), parsed("p")], conclusion: parsed("q")).isValid)
        #expect(try ArgumentCheck(premises: [parsed("p -> q"), parsed("!q")], conclusion: parsed("!p")).isValid)
        // The informal ones show no counterexample line.
        let informal = try #require(Batch4Check.compile(PremadeFigure.sample("fallacies", #"{"fallacy": "adHominem"}"#)))
        #expect(!Batch4Check.finalShown(informal).map(\.text).contains { $0.hasPrefix("Contraexemplo") })
    }

    @Test func theSliderWalksThroughAllEleven() throws {
        let figure = PremadeFigure.sample("fallacies", #"{"fallacy": "adHominem"}"#)
        let scene = try #require(Batch4Check.compile(figure))
        #expect(scene.parameters?.first?.min == 0 && scene.parameters?.first?.max == 10)
        for (index, fallacy) in Fallacy.all.enumerated() {
            let built = try #require(Batch4Check.compile(figure.mergingParameters(["fallacy": Double(index)])))
            #expect(Batch4Check.finalShown(built).map(\.text).contains("Falácia: \(fallacy.name.pt)"), "\(fallacy.key)")
        }
        let numeric = PremadeFigure.sample("fallacies", #"{"fallacy": 3}"#)
        #expect(Batch4Check.compile(numeric).map { Batch4Check.finalShown($0).map(\.text).contains("Falácia: Apelo ao povo") } == true)
    }
}

@Suite @MainActor struct PremadeSquareOfOppositionTests {
    private typealias Status = SquareOfOpposition.Status

    @Test func theTraditionalSquareFollowsFromS() throws {
        let t = Status.isTrue, f = Status.isFalse, o = Status.open
        // Rows: given A, E, I, O; the statuses of A, E, I, O when the given one is true, then when it is false.
        let whenTrue: [[Status]] = [[t, f, t, f], [f, t, f, t], [o, f, t, o], [f, o, o, t]]
        let whenFalse: [[Status]] = [[f, o, o, t], [o, f, t, o], [f, t, f, t], [t, f, t, f]]
        for kind in CategoricalKind.allCases {
            #expect(SquareOfOpposition.statuses(given: kind, value: true, existentialImport: true) == whenTrue[kind.rawValue], "\(kind) true")
            #expect(SquareOfOpposition.statuses(given: kind, value: false, existentialImport: true) == whenFalse[kind.rawValue], "\(kind) false")
        }
    }

    @Test func withoutExistentialImportOnlyTheContradictoriesRemain() throws {
        let t = Status.isTrue, f = Status.isFalse, o = Status.open
        let whenTrue: [[Status]] = [[t, o, o, f], [o, t, f, o], [o, f, t, o], [f, o, o, t]]
        let whenFalse: [[Status]] = [[f, o, o, t], [o, f, t, o], [o, t, f, o], [t, o, o, f]]
        for kind in CategoricalKind.allCases {
            #expect(SquareOfOpposition.statuses(given: kind, value: true, existentialImport: false) == whenTrue[kind.rawValue], "\(kind) true")
            #expect(SquareOfOpposition.statuses(given: kind, value: false, existentialImport: false) == whenFalse[kind.rawValue], "\(kind) false")
        }
        // Contradictories are opposite in both squares.
        for importFlag in [true, false] {
            for kind in CategoricalKind.allCases {
                for value in [true, false] {
                    let statuses = try #require(SquareOfOpposition.statuses(given: kind, value: value, existentialImport: importFlag))
                    let opposite: CategoricalKind = [.a: .o, .o: .a, .e: .i, .i: .e][kind] ?? .a
                    #expect(statuses[opposite.rawValue] == (value ? .isFalse : .isTrue))
                }
            }
        }
    }

    @Test func theRelationsAreNamedAsOnTheSquare() {
        #expect(SquareOfOpposition.relation(.a, .o) == .contradictory && SquareOfOpposition.relation(.i, .e) == .contradictory)
        #expect(SquareOfOpposition.relation(.a, .e) == .contrary)
        #expect(SquareOfOpposition.relation(.o, .i) == .subcontrary)
        #expect(SquareOfOpposition.relation(.a, .i) == .subalternation && SquareOfOpposition.relation(.o, .e) == .subalternation)
        #expect(SquareOfOpposition.relation(.a, .a) == nil)
    }

    /// The word under each box (and the given one's), by the box's letter, read from the finished picture.
    private func statuses(_ scene: Illustration) -> [String: String] {
        let centres: [String: Point2D] = ["A": Point2D(x: 2.0, y: 4.35), "E": Point2D(x: 8.0, y: 4.35), "I": Point2D(x: 2.0, y: 1.65), "O": Point2D(x: 8.0, y: 1.65)]
        var result: [String: String] = [:]
        let words = ["verdadeira", "falsa", "indeterminada", "dada verdadeira", "dada falsa"]
        for label in Batch4Check.finalShown(scene) where words.contains(label.text) {
            for (letter, centre) in centres where abs(label.x - centre.x) < 0.01 && abs(label.y - centre.y) < 0.9 { result[letter] = label.text }
        }
        return result
    }

    @Test func sceneShowsWhatFollowsInEachBox() throws {
        let a = try #require(Batch4Check.compile(PremadeFigure.sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "A", "value": true}"#)))
        #expect(statuses(a) == ["A": "dada verdadeira", "E": "falsa", "I": "verdadeira", "O": "falsa"])
        let labels = Batch4Check.finalShown(a).map(\.text)
        for text in ["Quadrado da oposição", "contraditórias", "contrárias", "subcontrárias",
                     "Dada A verdadeira: E falsa, I verdadeira, O falsa"] {
            #expect(labels.contains(text), "\(text)")
        }
        // The statements are broken into lines to stay inside their boxes, so they are read by joining the lines.
        let written = labels.joined(separator: " ")
        for text in ["A: Tudo o que é gato é preto", "E: Nada do que é gato é preto", "I: Existe algo que é gato e é preto",
                     "O: Existe algo que é gato e não é preto"] {
            #expect(written.contains(text), "\(text)")
        }
        #expect(labels.filter { $0 == "subalternas" }.count == 2)
        let i = try #require(Batch4Check.compile(PremadeFigure.sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "I", "value": false}"#)))
        #expect(statuses(i) == ["A": "falsa", "E": "verdadeira", "I": "dada falsa", "O": "verdadeira"])
        let e = try #require(Batch4Check.compile(PremadeFigure.sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "E", "value": true, "existentialImport": false}"#)))
        #expect(statuses(e) == ["A": "indeterminada", "E": "dada verdadeira", "I": "falsa", "O": "indeterminada"])
        #expect(Batch4Check.finalShown(e).map(\.text).contains("Quadrado da oposição, sem pressuposto existencial"))
    }

    @Test func theInferencesAppearOneAtATimeStrongestRelationFirst() throws {
        let scene = try #require(Batch4Check.compile(PremadeFigure.sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "A", "value": true}"#)))
        let playback = try #require(scene.stepPlayback)
        // Steps: nothing, the boxes, the given, three inferences, the summary.
        #expect(playback.stepCount == 8)
        var counts: [Int] = []
        for step in 0..<playback.stepCount {
            counts.append(statuses(scene: scene, at: playback.boundaries[step]).count)
        }
        #expect(counts == [0, 0, 0, 1, 2, 3, 4, 4])
        // For A the contradictory comes first (O false), then the contrary (E), then the subaltern (I).
        #expect(statuses(scene: scene, at: playback.boundaries[4]) == ["A": "dada verdadeira", "O": "falsa"])
        #expect(statuses(scene: scene, at: playback.boundaries[5])["E"] == "falsa")
        #expect(statuses(scene: scene, at: playback.boundaries[6])["I"] == "verdadeira")
    }

    private func statuses(scene: Illustration, at time: Double) -> [String: String] {
        let centres: [String: Point2D] = ["A": Point2D(x: 2.0, y: 4.35), "E": Point2D(x: 8.0, y: 4.35), "I": Point2D(x: 2.0, y: 1.65), "O": Point2D(x: 8.0, y: 1.65)]
        var result: [String: String] = [:]
        let words = ["verdadeira", "falsa", "indeterminada", "dada verdadeira", "dada falsa"]
        for label in Batch4Check.shownLabels(scene, at: time) where words.contains(label.text) {
            for (letter, centre) in centres where abs(label.x - centre.x) < 0.01 && abs(label.y - centre.y) < 0.9 { result[letter] = label.text }
        }
        return result
    }

    @Test func theThreeSlidersGiveEverySituation() throws {
        let figure = PremadeFigure.sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "A", "value": true}"#)
        let scene = try #require(Batch4Check.compile(figure))
        #expect(scene.parameters?.map(\.name) == ["given", "value", "existentialImport"])
        let letters = ["A", "E", "I", "O"]
        for given in 0..<4 {
            for value in [0.0, 1.0] {
                for importFlag in [0.0, 1.0] {
                    let variant = figure.mergingParameters(["given": Double(given), "value": value, "existentialImport": importFlag])
                    let built = try #require(Batch4Check.compile(variant), "\(given) \(value) \(importFlag)")
                    let expected = try #require(SquareOfOpposition.statuses(given: CategoricalKind(rawValue: given) ?? .a, value: value == 1, existentialImport: importFlag == 1))
                    let drawn = statuses(built)
                    for (index, letter) in letters.enumerated() where index != given {
                        let word = expected[index] == .isTrue ? "verdadeira" : expected[index] == .isFalse ? "falsa" : "indeterminada"
                        #expect(drawn[letter] == word, "given \(letters[given]) \(value) import \(importFlag): \(letter)")
                    }
                    #expect(Batch4Check.problems(built, name: "\(given) \(value) \(importFlag)").isEmpty)
                }
            }
        }
    }

    @Test func termsMustFitTheBoxes() {
        #expect(PremadeFigure.sample("squareOfOpposition", #"{"S": "gatinhos pretos", "P": "preto", "given": "A", "value": true}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": 7, "value": true}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "A"}"#).compile(title: "t", language: "English") == nil)
        let longest = PremadeFigure.sample("squareOfOpposition", #"{"S": "sedentár", "P": "campeões", "given": "O", "value": false}"#)
        #expect(PremadeFigure.sample("squareOfOpposition", #"{"S": "sedentário", "P": "campeões", "given": "O", "value": false}"#).compile(title: "t", language: "English") == nil)
        #expect(longest.compile(title: "t", language: "Portuguese (Portugal)") != nil)
        #expect(longest.compile(title: "t", language: "English") != nil)
    }
}
