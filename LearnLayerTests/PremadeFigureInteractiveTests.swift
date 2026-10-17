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

    @Test func batch2FiguresExposeLocalParameterSliders() throws {
        let samples: [(String, String, [String])] = [
            ("lensRays", #"{"kind": "converging", "focal": 2, "objectDistance": 5}"#, ["objectDistance"]),
            ("mirrorRays", #"{"kind": "concave", "focal": 2, "objectDistance": 5}"#, ["objectDistance"]),
            ("refraction", #"{"n1": 1, "n2": 1.5, "angle": 40}"#, ["angle", "n2"]),
            ("prismDispersion", #"{"incidence": 60}"#, ["incidence"]),
            ("doubleSlit", #"{"wavelength": 600, "separation": 0.5, "screenDistance": 2}"#, ["wavelength", "separation"]),
            ("parallelPlates", #"{"voltage": 100, "distance": 0.02}"#, ["voltage", "distance"]),
            ("lorentzForce", #"{"charge": "positive", "field": "into"}"#, ["v", "B"]),
            ("rcCircuitCurve", #"{"mode": "both"}"#, ["R", "C"]),
            ("acSignal", #"{"peak": 325, "frequency": 50}"#, ["peak", "frequency"]),
        ]
        for (type, json, names) in samples {
            let premade = PremadeFigure.sample(type, json)
            #expect(premade.needsParameterRecompile)
            let scene = try #require(premade.compile(title: "t", language: "English"))
            for name in names {
                #expect(scene.parameters?.contains(where: { $0.name == name }) == true, "\(type) missing \(name)")
            }
            #expect(scene.premade?.type == type)
        }
    }

    @MainActor
    @Test func batch2SliderValuesRecompileDrawably() throws {
        let premade = PremadeFigure.sample("refraction", #"{"n1": 1.5, "n2": 1, "angle": 30}"#)
        let base = try #require(premade.compile(title: "t", language: "English"))
        let merged = premade.mergingParameters(["angle": 60, "n2": 1])
        let scene = try #require(merged.compile(title: "t", language: "English"))
        #expect(CompiledIllustration(scene).isDrawable)
        #expect((scene.duration ?? 0) > 0)
        #expect(scene.parameters?.first(where: { $0.name == "angle" })?.value == 60)
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains { $0.contains("reflexão total") || $0.lowercased().contains("total internal") })

        let rc = PremadeFigure.sample("rcCircuitCurve", #"{"mode": "charge", "tau": 2, "V0": 10}"#)
        let tuned = rc.mergingParameters(["R": 20, "C": 100])
        let rcScene = try #require(tuned.compile(title: "t", language: "English"))
        #expect(AnimatedFigureCheck.finalLabels(rcScene).contains { $0.contains("τ = RC") })
        let tauFromSliders = (tuned.numberParam("R") ?? 0) * (tuned.numberParam("C") ?? 0) * 1e-3
        #expect(abs(tauFromSliders - 2) < 0.01)

        let lorentz = PremadeFigure.sample("lorentzForce", #"{"charge": "positive", "field": "into"}"#)
        let wider = lorentz.mergingParameters(["v": 2.5, "B": 0.5])
        #expect(wider.compile(title: "t", language: "English") != nil)
        #expect((base.stepPlayback?.stepCount ?? 0) >= 0)
    }

    @MainActor
    @Test func batch2InteractiveLabelsAvoidOverlapAtSliderExtremes() throws {
        let figures = [
            PremadeFigure.sample("lensRays", #"{"kind": "converging", "focal": 2, "objectDistance": 2}"#),
            PremadeFigure.sample("mirrorRays", #"{"kind": "plane", "objectDistance": 3}"#),
            PremadeFigure.sample("refraction", #"{"n1": 1.5, "n2": 1, "angle": 45}"#),
            PremadeFigure.sample("parallelPlates", #"{"voltage": 100, "distance": 0.02}"#),
            PremadeFigure.sample("lorentzForce", #"{"charge": "positive", "field": "into"}"#),
            PremadeFigure.sample("rcCircuitCurve", #"{"mode": "both"}"#),
            PremadeFigure.sample("acSignal", #"{"peak": 230, "frequency": 50}"#),
            PremadeFigure.sample("doubleSlit", #"{"wavelength": 550, "separation": 0.8, "screenDistance": 2}"#),
            PremadeFigure.sample("prismDispersion", #"{"incidence": 62}"#),
        ]
        for figure in figures {
            guard let base = figure.compile(title: "t", language: AnimatedFigureCheck.language),
                  let sliders = base.parameters, !sliders.isEmpty else {
                Issue.record("\(figure.type) did not expose sliders")
                continue
            }
            let settings: [[String: Double]] = [
                Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.min) }),
                Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.max) }),
                Dictionary(uniqueKeysWithValues: sliders.map { ($0.name, $0.value) }),
            ]
            for values in settings {
                let scene = try #require(figure.mergingParameters(values).compile(title: "t", language: AnimatedFigureCheck.language))
                #expect(CompiledIllustration(scene).isDrawable, "\(figure.type) \(values)")
                for time in AnimatedFigureCheck.times(scene) {
                    let overlaps = AnimatedFigureCheck.overlapProblems(scene, at: time)
                    #expect(overlaps.isEmpty, "\(figure.type) \(values) t=\(time): \(overlaps.prefix(2))")
                }
            }
        }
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
