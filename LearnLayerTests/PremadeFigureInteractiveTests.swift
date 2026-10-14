import Foundation
import Testing
@testable import LearnLayer

@Suite struct PremadeFigureInteractiveTests {
    @Test func bubbleSortOf541YieldsExpectedSwaps() {
        let snapshots = PremadeFigure.sortSnapshots(values: [5, 1, 4], algorithm: "bubble")
        #expect(snapshots == [[0, 1, 2], [1, 0, 2], [1, 2, 0]])
        let finished = snapshots?.last?.map { [5, 1, 4][$0] }
        #expect(finished == [1, 4, 5])
    }

    @Test func parseNumberListAcceptsCommasAndSpaces() {
        #expect(PremadeFigure.parseNumberList("5, 1, 4") == [5, 1, 4])
        #expect(PremadeFigure.parseNumberList("3 3 3 3") == [3, 3, 3, 3])
        #expect(PremadeFigure.parseNumberList("1, 2") == nil)
        #expect(PremadeFigure.parseNumberList("5, -1, 4") == nil)
    }

    @Test func customValuesRecompileArrayBarsLocally() throws {
        let original = PremadeFigure.sample("arrayBars", #"{"values": [5, 2, 8], "algorithm": "bubble"}"#)
        let updated = try #require(original.withValues([5, 1, 4]))
        let scene = try #require(updated.compile(title: "Sort", language: "English"))
        #expect(scene.stepPlayback?.stepCount == 3)
        #expect(scene.premade == nil)
        let withPremade = Illustration(title: "Sort", width: 10, height: 6, parameters: [], elements: [], premade: updated)
            .applyingPremadeFigure(language: "English")
        #expect(withPremade.premade?.type == "arrayBars")
        #expect(withPremade.stepPlayback?.stepCount == 3)
    }

    @Test func algorithmPremadesExposeStepPlayback() throws {
        let samples: [(String, String)] = [
            ("binarySearch", #"{"values": [1, 3, 5, 7], "target": 5}"#),
            ("linkedList", #"{"values": ["1", "2", "3"], "operation": "insert", "index": 1, "value": "9"}"#),
            ("stackQueue", #"{"kind": "stack", "operations": ["push 5", "pop"]}"#),
            ("hashTable", #"{"size": 5, "keys": [3, 8, 3]}"#),
            ("binaryTree", #"{"values": [4, 2, 6], "traversal": "inorder"}"#),
            ("heap", #"{"values": [4, 2, 6], "kind": "min", "extract": true}"#),
            ("graph", #"{"nodes": ["A", "B", "C"], "edges": [{"from": "A", "to": "B"}], "algorithm": "bfs", "source": "A"}"#),
        ]
        for (type, json) in samples {
            let scene = try #require(PremadeFigure.sample(type, json).compile(title: "t", language: "English"))
            #expect((scene.stepPlayback?.stepCount ?? 0) > 1, "\(type) should be steppable")
        }
    }
}
