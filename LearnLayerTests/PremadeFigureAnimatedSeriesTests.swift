import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor struct PremadeFigureSeriesAndCurvesTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }
    private let english = TemplateWords(language: "English")

    @Test func geometricSeriesSumsToItsLimit() throws {
        let sample = figure("seriesPartialSums", #"{"kind": "geometric", "ratio": 0.5, "count": 10}"#)
        let spec = try #require(sample.seriesSpec(count: 10, words: english))
        #expect(spec.limit == 2 && spec.converges == true)
        let sums = PremadeFigure.partialSums(spec.terms)
        #expect(abs(sums[9] - (2 - pow(2, -9))) < 1e-12)
        #expect(sums == sums.sorted())
        let scene = try #require(AnimatedFigureCheck.scene(sample))
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("L = 2"))
        // One dot per partial sum, appearing in order, all below the limit.
        let dots = scene.elements.filter { $0.kind == .point }
        #expect(dots.count == 10)
        let compiled = CompiledIllustration(scene)
        let heights = dots.compactMap { compiled.value($0.y, [:]) }
        #expect(heights == heights.sorted())
        let limitLine = try #require(scene.elements.first { $0.kind == .line && $0.color == "second" })
        #expect(heights.allSatisfy { $0 < (compiled.value(limitLine.y, [:]) ?? 0) })
    }

    @Test func otherSeries() throws {
        let harmonic = try #require(figure("seriesPartialSums", #"{"kind": "harmonic", "count": 12}"#).seriesSpec(count: 12, words: english))
        #expect(harmonic.converges == false && harmonic.limit == nil)
        let harmonicSums = PremadeFigure.partialSums(harmonic.terms)
        #expect(abs(harmonicSums[3] - (1 + 0.5 + 1.0 / 3 + 0.25)) < 1e-12)
        let alternating = try #require(figure("seriesPartialSums", #"{"kind": "alternatingHarmonic", "count": 24}"#).seriesSpec(count: 24, words: english))
        let lastSum: Double = PremadeFigure.partialSums(alternating.terms).last ?? 0
        let ln2: Double = log(2.0)
        #expect(abs(lastSum - ln2) < 0.0401)
        #expect(abs((alternating.limit ?? 0) - ln2) < 1e-12)
        let pi: Double = Double.pi
        #expect(abs(PremadeFigure.zeta(2) - pi * pi / 6) < 1e-7)
        let fourth: Double = pow(pi, 4.0) / 90
        #expect(abs(PremadeFigure.zeta(4) - fourth) < 1e-9)
        let formula = try #require(figure("seriesPartialSums", #"{"terms": "1/n^2", "count": 6}"#).seriesSpec(count: 6, words: english))
        let basel = try #require(figure("seriesPartialSums", #"{"kind": "basel", "count": 6}"#).seriesSpec(count: 6, words: english))
        #expect(formula.terms == basel.terms)
        #expect(PremadeFigure.sample("seriesPartialSums", #"{"terms": "1/(n-3)", "count": 6}"#).compile(title: "t", language: "English") == nil)
        let scene = try #require(AnimatedFigureCheck.scene(figure("seriesPartialSums", #"{"kind": "harmonic", "count": 12}"#)))
        #expect(AnimatedFigureCheck.finalLabels(scene).contains { $0.contains("diverge") })
    }

    @Test func slopeFieldSolutionsFollowTheEquation() throws {
        let growth = try #require(PlottedField("y"))
        let path = PremadeFigure.slopeFieldSolution(growth, x0: 0, y0: 1, xLow: -4, xHigh: 4, yLow: -20, yHigh: 60)
        let atOne = try #require(path.first { abs($0.x - 1) < 1e-9 })
        #expect(abs(atOne.y - M_E) < 1e-4)
        let quadratic = try #require(PlottedField("x"))
        let parabola = PremadeFigure.slopeFieldSolution(quadratic, x0: 0, y0: 1, xLow: -4, xHigh: 4, yLow: -10, yHigh: 10)
        let atTwo = try #require(parabola.first { abs($0.x - 2) < 1e-9 })
        #expect(abs(atTwo.y - 3) < 1e-9)
        // Blow-up: y′ = y² from 1 leaves the box and the path stops inside it.
        let blowUp = PremadeFigure.slopeFieldSolution(try #require(PlottedField("y^2")), x0: 0, y0: 1, xLow: -4, xHigh: 4, yLow: -2.5, yHigh: 2.5)
        #expect(blowUp.allSatisfy { $0.y <= 2.5 && $0.y >= -2.5 && $0.x < 1 })
        #expect(blowUp.count > 3)
    }

    @Test func slopeFieldStrokesHaveTheEquationsSlope() throws {
        let scene = try #require(AnimatedFigureCheck.scene(figure("slopeField", #"{"f": "x", "solutions": [{"x": 0, "y": 0}]}"#)))
        let compiled = CompiledIllustration(scene)
        func number(_ text: String?) -> Double { compiled.value(text, [:]) ?? .nan }
        // Field strokes are the 0.34-long muted lines.
        let strokes = scene.elements.filter { element in
            guard element.kind == .line, element.color == "muted" else { return false }
            return abs(hypot(number(element.x2) - number(element.x), number(element.y2) - number(element.y)) - 0.34) < 1e-3
        }
        #expect(strokes.count == 13 * 7)
        for stroke in strokes {
            let centre = (number(stroke.x) + number(stroke.x2)) / 2
            let rise = number(stroke.y2) - number(stroke.y)
            if abs(centre - 5.3) < 0.05 { #expect(abs(rise) < 1e-4) } else if centre > 5.3 { #expect(rise > 0) } else { #expect(rise < 0) }
        }
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("y′ = x"))
    }

    @Test func polarCurveReachesItsLargestRadiusOnTheAxis() throws {
        let cardioid = try #require(try? Expression("1+cos(theta)"))
        #expect(abs(PremadeFigure.polarExtent(cardioid, from: 0, to: 2 * Double.pi) - 2) < 1e-9)
        let rose = try #require(try? Expression("2*cos(3*theta)"))
        #expect(abs(PremadeFigure.polarExtent(rose, from: 0, to: Double.pi) - 2) < 1e-6)
        let scene = try #require(AnimatedFigureCheck.scene(figure("polarCurve", #"{"kind": "cardioid"}"#)))
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("r = 1+cos(θ)"))
        // r(0) = 2 is the radius that fills the picture: the curve starts at (centre + 2.1, centre).
        let curve = try #require(scene.elements.first { $0.kind == .curve })
        let points = AnimatedFigureCheck.curvePoints(curve, scene, at: 0.95 * (scene.duration ?? 0))
        let start = try #require(points.first)
        #expect(abs(start.x - 7.4) < 1e-4 && abs(start.y - 3.1) < 1e-4)
        #expect(points.allSatisfy { hypot($0.x - 5.3, $0.y - 3.1) <= 2.1 + 1e-4 })
        let end = try #require(points.last)
        #expect(hypot(end.x - start.x, end.y - start.y) < 1e-4)
        #expect(PremadeFigure.sample("polarCurve", #"{"r": "theta+x"}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func parametricCircleStaysACircle() throws {
        let scene = try #require(AnimatedFigureCheck.scene(figure("parametricCurve", #"{"x": "cos(t)", "y": "sin(t)"}"#)))
        let curve = try #require(scene.elements.first { $0.kind == .curve })
        let points = AnimatedFigureCheck.curvePoints(curve, scene, at: 0.95 * (scene.duration ?? 0), samples: 120)
        let centreX = points.dropLast().map(\.x).reduce(0, +) / Double(points.count - 1)
        let centreY = points.dropLast().map(\.y).reduce(0, +) / Double(points.count - 1)
        let radii = points.map { hypot($0.x - centreX, $0.y - centreY) }
        #expect((radii.max() ?? 0) - (radii.min() ?? 1) < 1e-4)
        #expect((radii.first ?? 0) > 1)
        // The moving dot rides on the curve.
        let dot = try #require(scene.elements.first { $0.kind == .point })
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: 0.4 * (scene.duration ?? 0))
        let x = try #require(compiled.value(dot.x, values)), y = try #require(compiled.value(dot.y, values))
        #expect(abs(hypot(x - centreX, y - centreY) - (radii.first ?? 0)) < 1e-4)
        #expect(PremadeFigure.sample("parametricCurve", #"{"x": "cos(t)", "y": "1/t"}"#).compile(title: "t", language: "English") == nil)
    }
}
