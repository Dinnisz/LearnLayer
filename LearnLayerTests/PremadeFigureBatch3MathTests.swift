import Foundation
import Testing
@testable import LearnLayer

/// Semantic checks of the batch 3 maths figures: the numbers, geometry and words they draw.
@Suite @MainActor struct PremadeFigureBatch3MathTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }

    private func scene(_ type: String, _ json: String) throws -> Illustration {
        try #require(AnimatedFigureCheck.scene(figure(type, json)))
    }

    // MARK: Modulus

    @Test func modulusSolutionsAreExact() throws {
        let linear = try #require(PlottedFunction("x-1"))
        let two = PremadeFigure.modulusSolutions(linear, k: 2, from: -4, to: 6)
        #expect(two.count == 2 && abs(two[0] + 1) < 1e-6 && abs(two[1] - 3) < 1e-6)
        let quadratic = try #require(PlottedFunction("x^2-4"))
        #expect(PremadeFigure.modulusSolutions(quadratic, k: 0, from: -4, to: 4).map { ($0 * 1e4).rounded() / 1e4 } == [-2, 2])
        #expect(PremadeFigure.modulusSolutions(quadratic, k: 5, from: -4, to: 4).map { ($0 * 1e4).rounded() / 1e4 } == [-3, 3])
        let four = PremadeFigure.modulusSolutions(quadratic, k: 3, from: -4, to: 4)
        #expect(four.count == 4)
        for x in four { #expect(abs(abs(x * x - 4) - 3) < 1e-6) }
        // |x² − 4| = 4 also holds at x = 0, where the graph only touches the line.
        let touching = PremadeFigure.modulusSolutions(quadratic, k: 4, from: -4, to: 4)
        #expect(touching.count == 3 && abs(touching[1]) < 1e-3)
        #expect(PremadeFigure.modulusSolutions(quadratic, k: -1, from: -4, to: 4).isEmpty)
        // Above every value of |f| there is nothing to solve.
        #expect(PremadeFigure.modulusSolutions(linear, k: 50, from: -4, to: 6).isEmpty)
    }

    @Test func modulusReflectsTheNegativePartAboveTheAxis() throws {
        let built = try scene("modulus", #"{"f": "x-1", "xMin": -4, "xMax": 6, "k": 2}"#)
        let time = 0.95 * (built.duration ?? 0)
        let axis = try #require(built.elements.first { $0.kind == .arrow }.flatMap { Double($0.y ?? "") })
        let curves = built.elements.filter { $0.kind == .curve }
        let reflected = curves.filter { $0.color == "accent" }
        let kept = curves.filter { $0.color == "white" }
        let original = curves.filter { $0.color == "muted" }
        #expect(reflected.count == 1 && kept.count == 1 && original.count == 1)
        for curve in reflected + kept {
            let points = AnimatedFigureCheck.curvePoints(curve, built, at: time)
            #expect(points.count > 10)
            for point in points { #expect(point.y >= axis - 1e-3, "|f| must not go below the axis") }
        }
        // The dashed f really does go below the axis, and the reflected piece is its mirror image: the slope changes sign.
        let below = AnimatedFigureCheck.curvePoints(original[0], built, at: time)
        #expect(below.contains { $0.y < axis - 0.1 })
        let mirrored = AnimatedFigureCheck.curvePoints(reflected[0], built, at: time)
        let first = try #require(mirrored.first), last = try #require(mirrored.last)
        let lineFirst = try #require(below.first), lineLast = try #require(below.last)
        let slopeOfF = (lineLast.y - lineFirst.y) / (lineLast.x - lineFirst.x)
        let slopeOfReflection = (last.y - first.y) / (last.x - first.x)
        #expect(abs(slopeOfReflection + slopeOfF) < 1e-3, "the reflected piece must have the opposite slope")
        // It ends on the axis, at the zero of f (x = 1).
        #expect(abs(last.y - axis) < 1e-3)
        #expect(abs(first.y - axis) > 1)
    }

    @Test func modulusSaysWhereTheLineMeetsTheGraph() throws {
        let labels = AnimatedFigureCheck.finalLabels(try scene("modulus", #"{"f": "x-1", "xMin": -4, "xMax": 6, "k": 2}"#))
        #expect(labels.contains { $0.contains("x = −1") && $0.contains("x = 3") }, "\(labels)")
        let none = AnimatedFigureCheck.finalLabels(try scene("modulus", #"{"f": "x-1", "xMin": -4, "xMax": 6, "k": -1}"#))
        #expect(none.contains { $0.contains("não tem soluções") })
        // Moving the slider recompiles with the new k and the new number of solutions.
        let base = figure("modulus", #"{"f": "x^2-4", "xMin": -4, "xMax": 4, "k": 3}"#)
        #expect(base.needsParameterRecompile)
        let wide = try #require(base.mergingParameters(["k": 5]).compile(title: "t", language: AnimatedFigureCheck.language))
        let text = AnimatedFigureCheck.finalLabels(wide).joined(separator: "|")
        #expect(text.contains("x = −3") && text.contains("x = 3") && !text.contains("x = −1"))
        #expect(wide.parameters?.first { $0.name == "k" }?.value == 5)
    }

    @Test func modulusRejectsWhatItCannotDraw() {
        for json in [#"{"f": "1/x", "xMin": -1, "xMax": 1}"#, #"{"f": "x", "xMin": 2, "xMax": 1}"#, #"{"f": "y+1"}"#, #"{"f": "0"}"#, #"{}"#] {
            #expect(figure("modulus", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}
