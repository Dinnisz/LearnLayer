import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct SignTableTests {
    private func table(cells: [String]) -> SignTable {
        SignTable(
            variable: "x",
            points: [
                .init(text: "−∞", value: nil),
                .init(text: "1", value: 1),
                .init(text: "+∞", value: nil),
            ],
            rows: [
                .init(name: "x − 1", expression: "x-1", cells: cells),
            ],
            variation: .init(name: "f", expression: nil, cells: cells.map { cell in
                if cell == "−" || cell == "-" { return "↘" }
                if cell == "+" { return "↗" }
                return cell
            })
        )
    }

    @Test func aCorrectTableHasNoProblems() {
        let signCells = ["", "−", "0", "+", ""]
        var table = table(cells: signCells)
        table.variation = .init(name: "f", expression: nil, cells: ["", "↘", "", "↗", ""])
        table.rows[0].name = "f'(x)"
        #expect(table.problems().isEmpty)
        #expect(table.realigned() == table)
    }

    @Test func aSwappedSignIsDetected() {
        let table = table(cells: ["", "+", "0", "+", ""])
        #expect(!table.problems().isEmpty)
    }

    @Test func cellsThatStartOneColumnEarlyAreRealigned() {
        // The solver omitted the empty cell under −∞ and left a trailing blank.
        let shifted = table(cells: ["−", "0", "+", "", ""])
        #expect(!shifted.problems().isEmpty)
        let aligned = shifted.realigned()
        #expect(aligned.rows[0].cells == ["", "−", "0", "+", ""])
        #expect(aligned.problems().isEmpty)
    }

    @Test func aWrongColumnCountIsDetected() {
        let table = table(cells: ["", "−", "0", "+"])
        #expect(table.problems().contains { $0.contains("cells") })
    }
}
