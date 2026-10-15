import Foundation
import Testing
@testable import LearnLayer

/// The logic-gate figure keeps its input labels apart and names the output at the gate.
@Suite @MainActor
struct LogicGatesLayoutTests {

    private func boxes(_ labels: [(text: String, x: Double, y: Double)], anchor: String = "center") -> [(String, LabelBoard.Box)] {
        labels.map { ($0.text, LabelBoard.box($0.text, x: $0.x, y: $0.y, anchor: anchor)) }
    }

    @Test func theInputLabelsOfAGateCircuitAreApartAndTheOutputIsNamedAtTheGate() throws {
        for json in [#"{"expression": "(p & q) | r", "inputs": 5}"#, #"{"expression": "a & b", "inputs": 3}"#, #"{"gate": "xor", "inputs": 2}"#] {
            let scene = try #require(PremadeFigure.sample("logicGates", json).compile(title: "t", language: "Portuguese (Portugal)"))
            // Once the inputs are shown: each "p=1" box keeps clear of the others, with a gap between.
            let playback = try #require(scene.stepPlayback)
            let inputs = Batch4Check.shownLabels(scene, at: playback.boundaries[1]).filter { $0.text.count == 3 && $0.text.contains("=") && $0.x < 4 }
            #expect(inputs.count >= 2, "\(json)")
            let placed = boxes(inputs)
            for (index, first) in placed.enumerated() {
                for second in placed[(index + 1)...] {
                    let apartX = first.1.minX >= second.1.maxX + 0.1 || second.1.minX >= first.1.maxX + 0.1
                    let apartY = first.1.minY >= second.1.maxY + 0.05 || second.1.minY >= first.1.maxY + 0.05
                    #expect(apartX || apartY, "\(json): \(first.0) and \(second.0) run together")
                }
            }
            // The output is named at the gate before the signal reaches it, so a still of the start shows it.
            let first = Batch4Check.shownLabels(scene, at: 0.5)
            let output = try #require(first.first { $0.text == "S=?" }, "\(json)")
            let gates = Batch4Check.shownElements(scene, kind: .rect, at: 0.5).compactMap { element -> Double? in
                guard let x = Batch4Check.number(element.x, scene), let w = Batch4Check.number(element.w, scene), x < 7 else { return nil }
                return x + w
            }
            let lastGate = try #require(gates.max())
            #expect(output.x > lastGate && output.x - lastGate < 1.2, "\(json): S sits \(output.x - lastGate) from the gate")
            // And its value replaces the question mark at the end.
            let final = Batch4Check.finalShown(scene).map(\.text)
            #expect(!final.contains("S=?") && (final.contains("S=1") || final.contains("S=0")), "\(json)")
        }
    }

    @Test func aSmallCircuitIsDrawnLargerToUseThePicture() throws {
        let small = try #require(PremadeFigure.sample("logicGates", #"{"expression": "a & b", "inputs": 3}"#).compile(title: "t", language: "Portuguese (Portugal)"))
        let large = try #require(PremadeFigure.sample("logicGates", #"{"expression": "((p & q) | r) & !(p ⊕ r)", "inputs": 6}"#).compile(title: "t", language: "Portuguese (Portugal)"))
        func gateWidth(_ scene: Illustration) -> Double {
            Batch4Check.shownElements(scene, kind: .rect, at: 0.95 * (scene.duration ?? 0)).filter { $0.color == "white" }
                .compactMap { element in Batch4Check.number(element.w, scene).flatMap { $0 < 2 ? $0 : nil } }.max() ?? 0
        }
        #expect(gateWidth(small) > gateWidth(large))
        #expect(Batch4Check.problems(small, name: "small").isEmpty)
        #expect(Batch4Check.problems(large, name: "large").isEmpty)
    }
}
