import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor struct PremadeFigureBatch2Tests {
    @Test func galleryHasEveryBatch2Type() {
        let sampled = Set(PremadeFigure.batch2Gallery.map(\.type))
        #expect(sampled == Set(PremadeFigure.Batch2Kind.allCases.map(\.rawValue)))
        // The debug gallery (-premadeGallery) draws these together with the earlier animated figures.
        let everything = PremadeFigure.galleryEverything
        #expect(everything.count == PremadeFigure.animatedGallery.count + PremadeFigure.batch2Gallery.count + PremadeFigure.batch3Gallery.count + PremadeFigure.batch4Gallery.count)
        #expect(Set(everything.map(\.type)).isSuperset(of: sampled))
    }

    @Test func theModelIsToldAboutEveryBatch2Type() {
        let prompt = IllustrationPrompt.system(language: "English")
        for kind in PremadeFigure.Batch2Kind.allCases { #expect(prompt.contains(kind.rawValue), "\(kind.rawValue) missing from the prompt") }
    }

    @Test func everyBatch2FigureFitsDrawsAndMoves() {
        for figure in PremadeFigure.batch2Gallery {
            let name = "\(figure.type) \(figure.params)"
            guard let scene = AnimatedFigureCheck.scene(figure) else {
                Issue.record("\(name) did not compile")
                continue
            }
            #expect((scene.duration ?? 0) > 0, "\(name) has no duration")
            #expect(CompiledIllustration(scene).isDrawable, "\(name) is not drawable")
            #expect(AnimatedFigureCheck.animates(scene), "\(name) does not change over its duration")
            #expect(PremadeFigure.withinBounds(scene), "\(name) leaves the picture")
            for time in AnimatedFigureCheck.times(scene) {
                let outside = AnimatedFigureCheck.boundsProblems(scene, at: time)
                #expect(outside.isEmpty, "\(name): \(outside.prefix(3))")
                let covered = AnimatedFigureCheck.overlapProblems(scene, at: time)
                #expect(covered.isEmpty, "\(name): \(covered.prefix(3))")
            }
        }
    }

    @Test func everyBatch2FigureIsAlsoReachableThroughTheModelsIllustration() {
        for figure in PremadeFigure.batch2Gallery {
            var free = Illustration(title: "t", width: 10, height: 6, parameters: [], elements: [])
            free.premade = figure
            let built = free.applyingPremadeFigure(language: "English")
            #expect(!built.elements.isEmpty, "\(figure.type)")
        }
    }

    @Test func unknownOrInvalidParamsFallBack() {
        let invalid: [(String, String)] = [
            ("electricFieldLines", #"{"kind": "triangle"}"#),
            ("electricFieldLines", #"{"kind": "dipole", "q": 0}"#),
            ("electricFieldLines", #"{"kind": "dipole", "q": 50}"#),
            ("equipotentials", #"{"kind": "quadrupole"}"#),
            ("parallelPlates", #"{"voltage": -5}"#),
            ("parallelPlates", #"{"distance": 0}"#),
            ("parallelPlates", #"{"charge": "neutral"}"#),
            ("parallelPlates", #"{"positivePlate": "left"}"#),
            ("magneticField", #"{"kind": "toroid"}"#),
            ("magneticField", #"{"kind": "wire", "current": "sideways"}"#),
            ("magneticField", #"{"kind": "solenoid", "turns": 40}"#),
            ("lorentzForce", #"{"charge": "neutral"}"#),
            ("lorentzForce", #"{"field": "up"}"#),
            ("faradayLenz", #"{"pole": "X"}"#),
            ("faradayLenz", #"{"motion": "spin"}"#),
            ("rcCircuitCurve", #"{"mode": "sideways"}"#),
            ("rcCircuitCurve", #"{"tau": -1}"#),
            ("acSignal", #"{"peak": 0}"#),
            ("acSignal", #"{"frequency": -50}"#),
            ("mirrorRays", #"{"kind": "spherical"}"#),
            ("mirrorRays", #"{"kind": "concave", "focal": -2}"#),
            ("mirrorRays", #"{"kind": "concave", "objectDistance": 0}"#),
            ("lensRays", #"{"kind": "converging"}"#),
            ("lensRays", #"{"kind": "converging", "focal": 2, "objectDistance": -1}"#),
            ("lensRays", #"{"kind": "thick", "focal": 2}"#),
            ("refraction", #"{"n1": 1, "n2": 1.5, "angle": 95}"#),
            ("refraction", #"{"n1": 0.5, "n2": 1.5, "angle": 30}"#),
            ("prismDispersion", #"{"incidence": 20}"#),
            ("doubleSlit", #"{"wavelength": 0}"#),
            ("doubleSlit", #"{"separation": -1}"#),
            ("hypercube", "{}"),
        ]
        for (type, json) in invalid {
            #expect(PremadeFigure.sample(type, json).compile(title: "t", language: "English") == nil, "\(type) \(json) was accepted")
        }
    }

    @Test func invalidBatch2FigureFallsBackToTheModelsOwnDrawing() {
        let free = Illustration(title: "t", width: 10, height: 6, parameters: [], elements: [.init(kind: .point, x: "1", y: "1")])
        var withBadPremade = free
        withBadPremade.premade = PremadeFigure.sample("lensRays", #"{"kind": "converging"}"#)
        #expect(withBadPremade.applyingPremadeFigure(language: "English").elements.count == 1)
    }

    @Test func existingLensFigureIsStillThere() {
        // lens (the static diagram) keeps working next to lensRays, which adds the three principal rays.
        let old = PremadeFigure(type: "lens", params: ["converging": .bool(true), "focal": .number(2)])
        #expect(old.compile(title: "t", language: "English") != nil)
    }
}
