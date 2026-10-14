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

    @Test func riemannSumImprovesWhenNIncreases() throws {
        let field = try #require(PlottedFunction("x^2"))
        let coarse = try #require(PremadeFigure.riemannSum(field, a: 0, b: 1, n: 4, rule: "midpoint"))
        let fine = try #require(PremadeFigure.riemannSum(field, a: 0, b: 1, n: 16, rule: "midpoint"))
        let exact = try #require(PremadeFigure.integral(field, a: 0, b: 1))
        #expect(abs(fine - exact) < abs(coarse - exact))
        let base = PremadeFigure.sample("riemannSums", #"{"f": "x^2", "a": 0, "b": 1, "n": 4, "rule": "midpoint"}"#)
        let scene = try #require(base.compile(title: "t", language: "English"))
        #expect((scene.stepPlayback?.stepCount ?? 0) > 4)
        let finer = try #require(base.mergingParameters(["n": 16]).compile(title: "t", language: "English"))
        #expect((finer.stepPlayback?.stepCount ?? 0) > (scene.stepPlayback?.stepCount ?? 0))
    }

    @Test func signTableAndOrbitalExposeSteps() throws {
        let sign = try #require(PremadeFigure.sample(
            "signTable",
            #"{"factors": [{"name": "x − 1", "root": 1, "sign": 1}, {"name": "x − 2", "root": 2, "sign": -1}]}"#
        ).compile(title: "t", language: "English"))
        #expect((sign.stepPlayback?.stepCount ?? 0) >= 3)
        let orbit = try #require(PremadeFigure.sample("orbitalDiagram", #"{"config": "1s2 2p3"}"#).compile(title: "t", language: "English"))
        #expect((orbit.duration ?? 0) > 0)
        #expect((orbit.stepPlayback?.stepCount ?? 0) >= 2)
    }

    @Test func projectileAndParabolaParametersRecompile() throws {
        let g = 9.8, v0 = 20.0
        let projectile = PremadeFigure(type: "projectile", params: ["v0": .number(v0), "angle": .number(45), "g": .number(g)])
        let flat = try #require(projectile.compile(title: "t", language: "English"))
        #expect(flat.parameters?.contains(where: { $0.name == "angle" }) == true)
        let steep = try #require(projectile.mergingParameters(["angle": 60]).compile(title: "t", language: "English"))
        #expect(steep.parameters?.first(where: { $0.name == "angle" })?.value == 60)
        let flatRange = PremadeFigure.projectileRange(v0: v0, angleDegrees: 45, g: g)
        let steepRange = PremadeFigure.projectileRange(v0: v0, angleDegrees: 60, g: g)
        let flatHeight = PremadeFigure.projectileMaxHeight(v0: v0, angleDegrees: 45, g: g)
        let steepHeight = PremadeFigure.projectileMaxHeight(v0: v0, angleDegrees: 60, g: g)
        #expect(flatRange > steepRange)
        #expect(steepHeight > flatHeight)
        let parabola = PremadeFigure(type: "parabola", params: ["a": .number(1), "vertexX": .number(0), "vertexY": .number(0)])
        let wide = try #require(parabola.mergingParameters(["a": 0.5]).compile(title: "t", language: "English"))
        #expect(wide.parameters?.first(where: { $0.name == "a" })?.value == 0.5)
        #expect(PremadeFigure.parabolaValue(a: 0.5, vertexX: 0, vertexY: 0, at: 2) < PremadeFigure.parabolaValue(a: 1, vertexX: 0, vertexY: 0, at: 2))
        #expect(PremadeFigure.parabolaValue(a: 0.5, vertexX: 0, vertexY: 0, at: 0) == 0)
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
