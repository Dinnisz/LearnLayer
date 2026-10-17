import Foundation
import Testing
@testable import LearnLayer

/// The heating curve premade: stages, energies, plateaus, sliders, registration.
@Suite @MainActor
struct HeatingCurveTests {

    private func heating(_ json: String, language: String = "Portuguese (Portugal)") -> PremadeFigure {
        PremadeFigure.sample("heatingCurve", json)
    }

    @Test func theHeatingCurveHasTheStagesAndTheEnergyOfEach() throws {
        let curve = try #require(heating(#"{"m": 100, "T0": -20, "T1": 120}"#).heatingCurve())
        let stages = curve.stages
        #expect(stages.map(\.kind) == [.ice, .fusion, .liquid, .boiling, .vapour])
        // 0,1 kg: 2,10·20 = 4,2 · 334 = 33,4 · 4,18·100 = 41,8 · 2260 = 226 · 2,0·20 = 4,0 kJ.
        let expected = [4.2, 33.4, 41.8, 226.0, 4.0]
        for (stage, energy) in zip(stages, expected) { #expect(abs(stage.energy - energy) < 1e-9, "\(stage.kind)") }
        #expect(abs(curve.totalEnergy - 309.4) < 1e-9)
        // Only the stages between the two temperatures.
        let partial = try #require(heating(#"{"m": 200, "T0": -10, "T1": 60}"#).heatingCurve())
        #expect(partial.stages.map(\.kind) == [.ice, .fusion, .liquid])
        #expect(try #require(heating(#"{"m": 50, "T0": 20, "T1": 80}"#).heatingCurve()).stages.map(\.kind) == [.liquid])
        #expect(try #require(heating(#"{"m": 50, "T0": -5, "T1": -1}"#).heatingCurve()).stages.map(\.kind) == [.ice])
        // The constants can be the exam's own.
        let own = try #require(heating(#"{"m": 100, "T0": -10, "T1": 0, "cIce": 2.0}"#).heatingCurve())
        #expect(abs(own.totalEnergy - 2.0) < 1e-9)
    }

    @Test func theHeatingCurveRejectsParamsThatMakeNoSense() {
        for json in [#"{}"#, #"{"m": 100}"#, #"{"m": -5, "T0": -10, "T1": 50}"#, #"{"m": 100, "T0": 50, "T1": 20}"#,
                     #"{"m": 100, "T0": -10, "T1": 50, "Lf": 0}"#, #"{"m": 100, "T0": "frio", "T1": 50}"#] {
            #expect(heating(json).compile(title: "t", language: "Portuguese (Portugal)") == nil, "\(json)")
        }
    }

    @Test func theHeatingCurveIsDrawnWithPlateausAtTheMeltingAndBoilingPoints() throws {
        let scene = try #require(heating(#"{"m": 100, "T0": -20, "T1": 120}"#).compile(title: "Aquecimento do gelo e da água", language: "Portuguese (Portugal)"))
        #expect(scene.premade?.type == "heatingCurve")
        let finished = 0.95 * (scene.duration ?? 0)
        let curves = Batch4Check.shownElements(scene, kind: .curve, at: finished)
        #expect(curves.count == 5)
        // The two state changes are flat: the same height at both ends.
        let flat = curves.filter { $0.color == "accent" }
        #expect(flat.count == 2)
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: finished)
        for curve in flat {
            let start = try #require(AnimatedFigureCheck.curvePoints(curve, scene, at: finished, samples: 8).first)
            let end = try #require(AnimatedFigureCheck.curvePoints(curve, scene, at: finished, samples: 8).last)
            #expect(abs(start.y - end.y) < 1e-6)
            #expect(end.x > start.x)
        }
        _ = (compiled, values)
        // The temperatures and the energy of every stage are written in Portuguese, with the decimal comma.
        let words = Batch4Check.finalShown(scene).map(\.text)
        #expect(words.contains("fusão") && words.contains("ebulição") && words.contains("gelo"))
        #expect(words.contains("Q total = 309 kJ"))
        let stepTexts = (scene.stepPlayback?.boundaries ?? []).flatMap { Batch4Check.shownLabels(scene, at: $0).map(\.text) }
        #expect(stepTexts.contains { $0.contains("Q = m·Lf = 33,4 kJ") })
        #expect(stepTexts.contains { $0.contains("Q = m·Lv = 226 kJ") })
    }

    @Test func theHeatingCurveHasSlidersThatRecompileIt() throws {
        let figure = heating(#"{"m": 100, "T0": -20, "T1": 120}"#)
        let scene = try #require(figure.compile(title: "t", language: "Portuguese (Portugal)"))
        #expect(scene.parameters?.map(\.name) == ["m", "T0", "T1"])
        #expect(figure.needsParameterRecompile)
        let heavier = try #require(figure.mergingParameters(["m": 200]).compile(title: "t", language: "Portuguese (Portugal)"))
        #expect(Batch4Check.finalShown(heavier).map(\.text).contains("Q total = 619 kJ"))
    }

    @Test func theModelIsToldToUseTheHeatingCurve() {
        let prompt = IllustrationPrompt.system(language: "Portuguese (Portugal)")
        #expect(prompt.contains("heatingCurve"))
        #expect(prompt.contains("is the premade \"heatingCurve\""))
        #expect(PremadeFigure.batch3Gallery.contains { $0.type == "heatingCurve" })
        #expect(PremadeFigure.galleryEverything.contains { $0.type == "heatingCurve" })
    }
}
