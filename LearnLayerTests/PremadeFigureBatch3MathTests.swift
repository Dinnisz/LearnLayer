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

// MARK: - Bolzano

extension PremadeFigureBatch3MathTests {
    @Test func bisectionKeepsTheSignChangeAndHalvesTheInterval() throws {
        let cubic = try #require(PlottedFunction("x^3-x-2"))
        let steps = try #require(PremadeFigure.bisection(cubic, a: 1, b: 2, count: 4))
        #expect(steps.count == 4)
        // Hand-worked: 1.5 → [1.5, 2]; 1.75 → [1.5, 1.75]; 1.625 → [1.5, 1.625]; 1.5625 → [1.5, 1.5625].
        #expect(steps.map(\.mid) == [1.5, 1.75, 1.625, 1.5625])
        #expect(steps.map(\.low) == [1.5, 1.5, 1.5, 1.5])
        #expect(steps.map(\.high) == [2, 1.75, 1.625, 1.5625])
        let root = 1.5213797068045676          // x³ − x − 2 = 0
        for step in steps {
            #expect(step.low <= root && root <= step.high)
            #expect(cubic.value(step.low) * cubic.value(step.high) <= 0)
        }
        for (index, step) in steps.enumerated() { #expect(abs((step.high - step.low) - 1 / pow(2, Double(index + 1))) < 1e-12) }
        // The theorem needs opposite signs: x² + 1 never changes sign, so there is nothing to bisect.
        let flat = try #require(PlottedFunction("x^2+1"))
        #expect(PremadeFigure.bisection(flat, a: -1, b: 2, count: 3) == nil)
        // A zero found exactly stops the halving.
        let line = try #require(PlottedFunction("x-1.5"))
        let exact = try #require(PremadeFigure.bisection(line, a: 1, b: 2, count: 5))
        #expect(exact.count == 1 && exact[0].mid == 1.5 && exact[0].low == exact[0].high)
    }

    @Test func bolzanoStatesTheTheoremAndTheEnclosure() throws {
        let built = try scene("bolzano", #"{"f": "x^3-x-2", "a": 1, "b": 2, "n": 4}"#)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("f(a) = −2"), "\(labels)")
        #expect(labels.contains("f(b) = 4"))
        #expect(labels.contains { $0.contains("f(a)·f(b) < 0") && $0.contains("∃ c") })
        #expect(labels.contains { $0.contains("4 bisseções") && $0.contains("[1,5; 1,5625]") }, "\(labels)")
        // One bracket row for [a, b] and one per halving, each half as wide as the one before.
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        var widths: [Double] = []
        for element in built.elements where element.kind == .line && element.color != "muted" && element.dashed != true {
            guard let y1 = compiled.value(element.y, values), let y2 = compiled.value(element.y2, values), abs(y1 - y2) < 1e-9,
                  y1 < 2.0, let x1 = compiled.value(element.x, values), let x2 = compiled.value(element.x2, values) else { continue }
            widths.append(abs(x2 - x1))
        }
        #expect(widths.count == 5)
        for index in 1..<widths.count { #expect(abs(widths[index] * 2 - widths[index - 1]) < 1e-3, "row \(index): \(widths)") }
        // More halvings narrow the enclosure: the slider recompiles with n.
        let base = figure("bolzano", #"{"f": "x^3-x-2", "a": 1, "b": 2, "n": 2}"#)
        let finer = try #require(base.mergingParameters(["n": 5.4]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(finer.parameters?.first { $0.name == "n" }?.value == 5)
        #expect(AnimatedFigureCheck.finalLabels(finer).contains { $0.contains("5 bisseções") })
    }

    @Test func bolzanoRefusesWhatTheTheoremDoesNotCover() {
        for json in [
            #"{"f": "x^2+1", "a": -1, "b": 2}"#,           // no sign change
            #"{"f": "1/x", "a": -1, "b": 1}"#,             // a pole between the ends: not continuous
            #"{"f": "x", "a": 2, "b": 1}"#,
            #"{"f": "x", "a": -1, "b": 1, "n": 9}"#,
            #"{"f": "x"}"#,
        ] {
            #expect(figure("bolzano", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}

// MARK: - Sequence terms

extension PremadeFigureBatch3MathTests {
    private func spec(_ json: String) throws -> SequenceSpec { try #require(figure("sequenceTerms", json).sequenceSpec()) }

    @Test func sequenceTermsFollowTheirFormulas() throws {
        let arithmetic = try spec(#"{"kind": "arithmetic", "u1": 2, "d": 3}"#)
        #expect(arithmetic.terms(5) == [2, 5, 8, 11, 14])
        let geometric = try spec(#"{"kind": "geometric", "u1": 8, "r": 0.5}"#)
        #expect(geometric.terms(5) == [8, 4, 2, 1, 0.5])
        let general = try spec(#"{"kind": "general", "u": "(2*n+1)/(n+1)"}"#)
        #expect(abs(general.term(1) - 1.5) < 1e-12 && abs(general.term(3) - 7.0 / 4.0) < 1e-12)
        // uₙ₊₁ − uₙ is constant for the arithmetic one, uₙ₊₁/uₙ for the geometric one.
        let a = arithmetic.terms(8), g = geometric.terms(8)
        for index in 1..<8 {
            #expect(abs((a[index] - a[index - 1]) - 3) < 1e-12)
            #expect(abs(g[index] / g[index - 1] - 0.5) < 1e-12)
        }
    }

    @Test func sequenceBehaviourIsClassifiedCorrectly() throws {
        func behaviour(_ json: String) throws -> SequenceSpec.Behaviour { try spec(json).behaviour }
        #expect(try behaviour(#"{"kind": "arithmetic", "u1": 2, "d": 3}"#) == .diverges(1))
        #expect(try behaviour(#"{"kind": "arithmetic", "u1": 2, "d": -3}"#) == .diverges(-1))
        #expect(try behaviour(#"{"kind": "arithmetic", "u1": 2, "d": 0}"#) == .converges(2))
        #expect(try behaviour(#"{"kind": "geometric", "u1": 8, "r": 0.5}"#) == .converges(0))
        #expect(try behaviour(#"{"kind": "geometric", "u1": 8, "r": -0.5}"#) == .converges(0))
        #expect(try behaviour(#"{"kind": "geometric", "u1": 8, "r": 2}"#) == .diverges(1))
        #expect(try behaviour(#"{"kind": "geometric", "u1": -8, "r": 2}"#) == .diverges(-1))
        #expect(try behaviour(#"{"kind": "geometric", "u1": 8, "r": -1}"#) == .oscillates)
        #expect(try behaviour(#"{"kind": "geometric", "u1": 8, "r": -2}"#) == .oscillates)
        #expect(try behaviour(#"{"kind": "geometric", "u1": 8, "r": 1}"#) == .converges(8))
        // Formulas in n: limits found numerically far out.
        for (formula, limit) in [("1/n", 0.0), ("(2*n+1)/(n+1)", 2.0), ("n/(3*n+1)", 1.0 / 3.0), ("1/sqrt(n)", 0.0), ("(-1)^n/n", 0.0), ("(1+1/n)^n", M_E)] {
            guard case .converges(let value) = try behaviour(#"{"kind": "general", "u": "\#(formula)"}"#) else {
                Issue.record("\(formula) should converge")
                continue
            }
            #expect(abs(value - limit) < 1e-3, "\(formula) → \(value)")
        }
        #expect(try behaviour(#"{"kind": "general", "u": "n^2"}"#) == .diverges(1))
        #expect(try behaviour(#"{"kind": "general", "u": "-n"}"#) == .diverges(-1))
        #expect(try behaviour(#"{"kind": "general", "u": "ln(n)"}"#) == .diverges(1))
        #expect(try behaviour(#"{"kind": "general", "u": "(-1)^n"}"#) == .oscillates)
        #expect(try behaviour(#"{"kind": "general", "u": "(-1)^n*n"}"#) == .oscillates)
        #expect(try behaviour(#"{"kind": "general", "u": "sin(n)"}"#) == .oscillates)
    }

    @Test func sequenceFigureDrawsEachTermAndTheLimit() throws {
        let built = try scene("sequenceTerms", #"{"kind": "geometric", "u1": 8, "r": 0.5, "count": 10}"#)
        let compiled = CompiledIllustration(built)
        let end = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        let early = AnimatedFigureCheck.values(at: 1.4 + 0.28 * 2.5)
        let dots = built.elements.filter { $0.kind == .point && $0.color == "white" }
        #expect(dots.count == 10)
        // The terms appear one after the other: after 3 steps of the clock only three are shown.
        let shownEarly = dots.filter { (compiled.value($0.visible, early) ?? -1) > 0 }
        #expect(shownEarly.count == 3)
        // Each dot sits above its n, and a term is half the one before: its height above the axis halves.
        let axis = try #require(built.elements.first { $0.kind == .arrow }.flatMap { Double($0.y ?? "") })
        let xs = dots.compactMap { compiled.value($0.x, end) }, ys = dots.compactMap { compiled.value($0.y, end) }
        #expect(xs == xs.sorted())
        for index in 1..<ys.count { #expect(abs((ys[index] - axis) * 2 - (ys[index - 1] - axis)) < 2e-3, "term \(index + 1)") }
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("L = 0"), "\(labels)")
        #expect(labels.contains { $0.contains("converge para 0") && $0.contains("0,5") })
        #expect(labels.contains { $0.contains("uₙ = 8·0,5ⁿ⁻¹") })
        // The dashed line of the limit is at the height of 0, the x axis.
        let limitLine = try #require(built.elements.first { $0.kind == .line && $0.color == "second" })
        #expect(abs((compiled.value(limitLine.y, end) ?? -9) - axis) < 1e-3)
        // A divergent one has none.
        let rising = AnimatedFigureCheck.finalLabels(try scene("sequenceTerms", #"{"kind": "arithmetic", "u1": 2, "d": 3, "count": 8}"#))
        #expect(!rising.contains { $0.hasPrefix("L =") })
        #expect(rising.contains { $0.contains("crescente") && $0.contains("+∞") })
        #expect(rising.contains { $0.contains("uₙ = 2 + (n − 1)·3") })
        // The slider moves the ratio: with r = 1.5 the sequence now diverges.
        let sliding = figure("sequenceTerms", #"{"kind": "geometric", "u1": 8, "r": 0.5, "count": 10}"#)
        let grown = try #require(sliding.mergingParameters(["r": 1.5, "count": 7.2]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(grown).contains { $0.contains("diverge") })
        #expect(grown.elements.filter { $0.kind == .point && $0.color == "white" }.count == 7)
    }

    @Test func sequenceRefusesWhatItCannotSayAnythingAbout() {
        for json in [
            #"{"kind": "arithmetic", "u1": 2}"#, #"{"kind": "geometric", "u1": 8}"#, #"{"kind": "general", "u": "x+1"}"#,
            #"{"kind": "general"}"#, #"{"kind": "harmonic"}"#, #"{"kind": "arithmetic", "u1": 1, "d": 1, "count": 2}"#,
            #"{"kind": "geometric", "u1": 1e8, "r": 1000, "count": 16}"#,
        ] {
            #expect(figure("sequenceTerms", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}

// MARK: - Argand plane

extension PremadeFigureBatch3MathTests {
    /// The tip of the arrow that starts at the origin of the plane, in world coordinates, at the end of the animation.
    private func arrows(_ built: Illustration) -> [(color: String, from: Point2D, to: Point2D)] {
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        return built.elements.compactMap { element in
            guard element.kind == .arrow, let x = compiled.value(element.x, values), let y = compiled.value(element.y, values),
                  let x2 = compiled.value(element.x2, values), let y2 = compiled.value(element.y2, values) else { return nil }
            return (element.color ?? "white", Point2D(x: x, y: y), Point2D(x: x2, y: y2))
        }
    }

    @Test func complexArithmeticIsRight() {
        typealias C = PremadeFigure.Complex
        let z = C(re: 3, im: 4), w = C(re: 1, im: -2)
        #expect(z.modulus == 5 && abs(z.argumentDegrees - 53.13010235415598) < 1e-9)
        #expect(z + w == C(re: 4, im: 2))
        #expect(z * w == C(re: 11, im: -2))                      // (3 + 4i)(1 − 2i) = 3 − 6i + 4i + 8
        #expect(abs((z * w).modulus - z.modulus * w.modulus) < 1e-12)
        #expect(abs((z * w).argumentDegrees - (z.argumentDegrees + w.argumentDegrees)) < 1e-9)
        #expect(z.conjugate == C(re: 3, im: -4))
        // The argument is the principal one: −2 − 2i is at −135°, not 225°.
        #expect(abs(C(re: -2, im: -2).argumentDegrees + 135) < 1e-12)
        #expect(PremadeFigure.complexText(3, 4, number: { String($0) }) == "3.0 + 4.0i")
        #expect(PremadeFigure.complexText(0, -1, number: { String($0) }) == "−i")
        #expect(PremadeFigure.complexText(2, 0, number: { String($0) }) == "2.0")
        #expect(PremadeFigure.complexText(0, 2, number: { String($0) }) == "2.0i")
        #expect(PremadeFigure.complexText(-1, -2, number: { String($0) }) == "-1.0 − 2.0i")
    }

    @Test func argandPolarFormShowsModulusArgumentAndConjugate() throws {
        let built = try scene("argandPlane", #"{"operation": "polar", "re": 3, "im": 4}"#)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("z = a + bi = 3 + 4i"), "\(labels)")
        #expect(labels.contains { $0.contains("z̄ = 3 − 4i") })
        let earlier = AnimatedFigureCheck.labels(built, at: Teach.start(2) + 0.5)
        #expect(earlier.contains("|z| = √(a² + b²) = √(3² + 4²) = 5"), "\(earlier)")
        let angle = AnimatedFigureCheck.labels(built, at: Teach.start(3) + 0.5)
        #expect(angle.contains { $0.contains("θ = 53,13°") }, "\(angle)")
        // Geometry: z and its conjugate are mirror images about the real axis; equal scale on both axes.
        let all = arrows(built)
        let axisY = try #require(all.first { $0.color == "muted" && abs($0.from.y - $0.to.y) < 1e-9 }).from.y
        let z = try #require(all.first { $0.color == "accent" }), mirror = try #require(all.first { $0.color == "second" })
        #expect(abs(z.from.x - mirror.from.x) < 1e-6 && abs(z.from.y - axisY) < 1e-6)
        #expect(abs(z.to.x - mirror.to.x) < 1e-3)
        #expect(abs((z.to.y - axisY) + (mirror.to.y - axisY)) < 1e-3)
        let scale = (z.to.y - axisY) / 4
        #expect(abs((z.to.x - z.from.x) / scale - 3) < 1e-2, "equal units on both axes")
        // The arc of θ ends at the direction of z.
        let arc = try #require(built.elements.first { $0.kind == .curve && $0.color == "second" })
        let points = AnimatedFigureCheck.curvePoints(arc, built, at: 0.95 * (built.duration ?? 0))
        let end = try #require(points.last)
        let measured = atan2(end.y - z.from.y, end.x - z.from.x) * 180 / Double.pi
        #expect(abs(measured - 53.13010235415598) < 0.5)
        // A real number has no conjugate to draw: one step fewer.
        let real = try scene("argandPlane", #"{"operation": "polar", "re": -2, "im": 0}"#)
        #expect(real.stepPlayback?.stepCount == 5 && built.stepPlayback?.stepCount == 6)
    }

    @Test func argandSumIsTheDiagonalOfTheParallelogram() throws {
        let built = try scene("argandPlane", #"{"operation": "add", "re": 3, "im": 1, "re2": -1, "im2": 2}"#)
        let all = arrows(built)
        let z = try #require(all.first { $0.color == "accent" }), w = try #require(all.first { $0.color == "second" })
        let sum = try #require(all.first { $0.color == "white" })
        // In world units the arrow of z + w is the vector sum of the arrows of z and w.
        #expect(abs((sum.to.x - sum.from.x) - ((z.to.x - z.from.x) + (w.to.x - w.from.x))) < 1e-3)
        #expect(abs((sum.to.y - sum.from.y) - ((z.to.y - z.from.y) + (w.to.y - w.from.y))) < 1e-3)
        // The dashed sides of the parallelogram end at the same corner as the sum.
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        let dashed = built.elements.filter { $0.kind == .line && $0.dashed == true && $0.color != "muted" }
        #expect(dashed.count == 2)
        for line in dashed {
            let x = try #require(compiled.value(line.x2, values)), y = try #require(compiled.value(line.y2, values))
            #expect(abs(x - sum.to.x) < 1e-3 && abs(y - sum.to.y) < 1e-3)
        }
        #expect(AnimatedFigureCheck.finalLabels(built).contains("z + w = (3 + i) + (−1 + 2i) = 2 + 3i"))
    }

    @Test func argandProductMultipliesModuliAndAddsArguments() throws {
        let built = try scene("argandPlane", #"{"operation": "multiply", "re": 1, "im": 1, "re2": 0, "im2": 2}"#)
        // (1 + i)(2i) = 2i − 2 = −2 + 2i: modulus √2 × 2 = 2√2, argument 45° + 90° = 135°.
        let all = arrows(built)
        let z = try #require(all.first { $0.color == "accent" }), w = try #require(all.first { $0.color == "second" })
        let product = try #require(all.first { $0.color == "white" })
        let unit = hypot(z.to.x - z.from.x, z.to.y - z.from.y) / 2.0.squareRoot()
        let length = hypot(product.to.x - product.from.x, product.to.y - product.from.y)
        #expect(abs(length / unit - 2 * 2.0.squareRoot()) < 1e-2)
        #expect(abs(hypot(w.to.x - w.from.x, w.to.y - w.from.y) / unit - 2) < 1e-2)
        let direction = atan2(product.to.y - product.from.y, product.to.x - product.from.x) * 180 / Double.pi
        #expect(abs(direction - 135) < 0.1)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains { $0.contains("arg(z·w) = θ₁ + θ₂ = 135°") }, "\(labels)")
        let earlier = AnimatedFigureCheck.labels(built, at: Teach.start(2) + 0.5)
        #expect(earlier.contains { $0.contains("|z·w| = |z|·|w| = 1,41 × 2 = 2,83") }, "\(earlier)")
        // Arguments that add beyond 180° are shown reduced: (−1 − i)(−1 − i) has arguments −135° + −135° = −270° ≡ 90°.
        let wrapped = try scene("argandPlane", #"{"operation": "multiply", "re": -1, "im": -1, "re2": -1, "im2": -1}"#)
        #expect(AnimatedFigureCheck.finalLabels(wrapped).contains { $0.contains("−270°") && $0.contains("≡ 90°") })
    }

    @Test func argandSlidersMoveTheNumbers() throws {
        let base = figure("argandPlane", #"{"operation": "add", "re": 3, "im": 1, "re2": -1, "im2": 2}"#)
        #expect(base.needsParameterRecompile)
        let moved = try #require(base.mergingParameters(["re": 1, "im2": -3]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(moved).contains("z + w = (1 + i) + (−1 − 3i) = −2i"))
        #expect(moved.parameters?.map(\.name) == ["re", "im", "re2", "im2"])
        for json in [#"{"operation": "polar", "re": 0, "im": 0}"#, #"{"operation": "add", "re": 1, "im": 1}"#,
                     #"{"operation": "multiply", "re": 1, "im": 1, "re2": 0, "im2": 0}"#, #"{"operation": "divide", "re": 1, "im": 1}"#] {
            #expect(figure("argandPlane", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}

// MARK: - Vectors and planes in space

extension PremadeFigureBatch3MathTests {
    private func project(_ v: Vector3) -> Point2D { CabinetProjection.project(v) }

    @Test func crossProductIsPerpendicularAndItsLengthIsTheParallelogramArea() {
        let u = Vector3(1, 2, 3), v = Vector3(4, 5, 6)
        #expect(u.cross(v) == Vector3(-3, 6, -3))
        let w = Vector3(2, 0, 0).cross(Vector3(0, 3, 1))
        #expect(w == Vector3(0, -2, 6))
        #expect(abs(w.dot(Vector3(2, 0, 0))) < 1e-12 && abs(w.dot(Vector3(0, 3, 1))) < 1e-12)
        let lengths = u.length * v.length
        #expect(abs(u.cross(v).length * u.cross(v).length - (lengths * lengths - u.dot(v) * u.dot(v))) < 1e-9)
        // Right-handed: x × y = z, and swapping the factors flips the sign.
        #expect(Vector3(1, 0, 0).cross(Vector3(0, 1, 0)) == Vector3(0, 0, 1))
        #expect(v.cross(u) == u.cross(v) * -1)
    }

    @Test func spaceVectorsAreDrawnByTheCabinetProjection() throws {
        let built = try scene("space3D", #"{"mode": "vectors", "operation": "cross", "u": [2, 0, 0], "v": [0, 3, 1]}"#)
        let all = arrows(built)
        let origin = try #require(all.first { $0.color == "muted" }).from
        let u = try #require(all.first { $0.color == "accent" }), v = try #require(all.first { $0.color == "second" })
        let product = try #require(all.first { $0.color == "white" })
        // Every arrow starts at the origin of the axes.
        for arrow in [u, v, product] { #expect(abs(arrow.from.x - origin.x) < 1e-3 && abs(arrow.from.y - origin.y) < 1e-3) }
        // On screen, each vector is the same multiple of its projection (one scale, equal units).
        let k = hypot(v.to.x - origin.x, v.to.y - origin.y) / hypot(project(Vector3(0, 3, 1)).x, project(Vector3(0, 3, 1)).y)
        for (arrow, vector) in [(u, Vector3(2, 0, 0)), (product, Vector3(0, -2, 6))] {
            let p = project(vector)
            #expect(abs(arrow.to.x - origin.x - k * p.x) < 1e-3 && abs(arrow.to.y - origin.y - k * p.y) < 1e-3)
        }
        // Ox is foreshortened and points down and to the left; Oy to the right; Oz up.
        let axes = all.filter { $0.color == "muted" }
        #expect(axes.count == 3)
        let x = axes[0], y = axes[1], z = axes[2]
        #expect(x.to.x < origin.x && x.to.y < origin.y)
        #expect(y.to.x > origin.x && abs(y.to.y - origin.y) < 1e-6)
        #expect(abs(z.to.x - origin.x) < 1e-6 && z.to.y > origin.y)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("u × v = (0; −2; 6)"), "\(labels)")
        #expect(labels.contains { $0.contains("área do paralelogramo = 6,32") }, "\(labels)")
    }

    @Test func spaceSumAndDotProductReadTheirResults() throws {
        let sum = try scene("space3D", #"{"mode": "vectors", "operation": "sum", "u": [2, 1, 0], "v": [-1, 2, 2]}"#)
        #expect(AnimatedFigureCheck.finalLabels(sum).contains("u + v = (2; 1; 0) + (−1; 2; 2) = (1; 3; 2)"))
        let all = arrows(sum)
        let origin = try #require(all.first { $0.color == "muted" }).from
        let u = try #require(all.first { $0.color == "accent" }), v = try #require(all.first { $0.color == "second" })
        let total = try #require(all.first { $0.color == "white" })
        #expect(abs((total.to.x - origin.x) - ((u.to.x - origin.x) + (v.to.x - origin.x))) < 1e-3)
        #expect(abs((total.to.y - origin.y) - ((u.to.y - origin.y) + (v.to.y - origin.y))) < 1e-3)
        let dot = try scene("space3D", #"{"mode": "vectors", "operation": "dot", "u": [2, 2, 0], "v": [0, 2, 2]}"#)
        let labels = AnimatedFigureCheck.finalLabels(dot)
        #expect(labels.contains("u · v = 2·0 + 2·2 + 0·2 = 4"), "\(labels)")
        #expect(labels.contains { $0.contains("cos θ") && $0.contains("0,5") && $0.contains("θ = 60°") }, "\(labels)")
        // The arc of θ ends on the direction of v.
        let arc = try #require(dot.elements.first { $0.kind == .curve })
        let points = AnimatedFigureCheck.curvePoints(arc, dot, at: 0.95 * (dot.duration ?? 0))
        let first = try #require(points.first), last = try #require(points.last)
        let vArrow = try #require(arrows(dot).first { $0.color == "second" })
        let origin2 = try #require(arrows(dot).first { $0.color == "muted" }).from
        let wanted = atan2(vArrow.to.y - origin2.y, vArrow.to.x - origin2.x), reached = atan2(last.y - origin2.y, last.x - origin2.x)
        #expect(abs(wanted - reached) < 0.05, "the arc must end on v")
        #expect(abs(first.x - origin2.x) + abs(first.y - origin2.y) > 0.1)
        // Parallel vectors: the cross product is the zero vector, and nothing is drawn for it.
        let parallel = try scene("space3D", #"{"mode": "vectors", "operation": "cross", "u": [1, 2, 3], "v": [2, 4, 6]}"#)
        #expect(AnimatedFigureCheck.finalLabels(parallel).contains { $0.contains("vetor nulo") })
        #expect(!arrows(parallel).contains { $0.color == "white" })
    }

    @Test func planeHasItsNormalAndItsDistanceFromTheOrigin() throws {
        let built = try scene("space3D", #"{"mode": "plane", "a": 2, "b": 1, "c": -1, "d": 6}"#)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains { $0.hasPrefix("π: 2x + y − z = 6") && $0.contains("n = (2; 1; −1)") }, "\(labels)")
        #expect(labels.contains("d(O, π) = |d|/|n| = 6/2,45 = 2,45"), "\(labels)")
        // The foot of the perpendicular d·n/|n|² = (2, 1, −1) satisfies the equation, and |foot| = d/|n|.
        let n = Vector3(2, 1, -1)
        let foot = n * (6 / (n.length * n.length))
        #expect((foot - Vector3(2, 1, -1)).length < 1e-12 && abs(n.dot(foot) - 6) < 1e-12)
        #expect(abs(foot.length - 6 / n.length) < 1e-12)
        // On screen the normal arrow runs along the projection of n, starting at the foot of the perpendicular.
        let all = arrows(built)
        let origin = try #require(all.first { $0.color == "muted" }).from
        let normal = try #require(all.first { $0.color == "second" })
        let unit = n * (1 / n.length)
        let tip = foot + unit * 1.3
        let k = hypot(normal.to.x - normal.from.x, normal.to.y - normal.from.y) / hypot(project(tip - foot).x, project(tip - foot).y)
        #expect(abs(normal.from.x - origin.x - k * project(foot).x) < 1e-3 && abs(normal.from.y - origin.y - k * project(foot).y) < 1e-3)
        #expect(abs(normal.to.x - origin.x - k * project(tip).x) < 1e-3 && abs(normal.to.y - origin.y - k * project(tip).y) < 1e-3)
        // The plane cuts Ox at d/a = 3: a dot on the axis at the projection of (3, 0, 0).
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        let dots = built.elements.filter { $0.kind == .point && $0.color == "white" }
        let spot = try #require(dots.first)
        let dotX = try #require(compiled.value(spot.x, values)), dotY = try #require(compiled.value(spot.y, values))
        #expect(abs(dotX - origin.x - k * project(Vector3(3, 0, 0)).x) < 1e-3 && abs(dotY - origin.y - k * project(Vector3(3, 0, 0)).y) < 1e-3)
        // Through the origin: no foot to mark, no cuts, one step fewer.
        let through = try scene("space3D", #"{"mode": "plane", "a": 1, "b": 1, "c": 1, "d": 0}"#)
        #expect(AnimatedFigureCheck.finalLabels(through).contains { $0.contains("d(O, π) = 0") })
        #expect(through.stepPlayback?.stepCount == 4 && built.stepPlayback?.stepCount == 5)
    }

    @Test func spaceSlidersAndRefusals() throws {
        let plane = figure("space3D", #"{"mode": "plane", "a": 2, "b": 1, "c": -1, "d": 6}"#)
        #expect(plane.needsParameterRecompile)
        let moved = try #require(plane.mergingParameters(["d": 0, "a": 1]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(moved).contains { $0.hasPrefix("π: x + y − z = 0") })
        let vectors = figure("space3D", #"{"mode": "vectors", "operation": "sum", "u": [2, 1, 0], "v": [-1, 2, 2]}"#)
        let moved2 = try #require(vectors.mergingParameters(["vz": 0]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(moved2).contains("u + v = (2; 1; 0) + (−1; 2; 0) = (1; 3; 0)"))
        for json in [#"{"mode": "plane", "a": 0, "b": 0, "c": 0, "d": 1}"#, #"{"mode": "plane", "a": 1}"#,
                     #"{"mode": "vectors", "u": [1, 2], "v": [1, 2, 3]}"#, #"{"mode": "vectors", "u": [0, 0, 0], "v": [1, 2, 3]}"#,
                     #"{"mode": "vectors", "operation": "triple", "u": [1, 0, 0], "v": [0, 1, 0]}"#, #"{"mode": "sphere"}"#] {
            #expect(figure("space3D", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}

// MARK: - Solids

extension PremadeFigureBatch3MathTests {
    /// The lines of a scene at the end of its animation: colour, dashed, and length in world units.
    private func lines(_ built: Illustration) -> [(color: String, dashed: Bool, length: Double)] {
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        return built.elements.compactMap { element in
            guard element.kind == .line, let x = compiled.value(element.x, values), let y = compiled.value(element.y, values),
                  let x2 = compiled.value(element.x2, values), let y2 = compiled.value(element.y2, values) else { return nil }
            return (element.color ?? "white", element.dashed == true, hypot(x2 - x, y2 - y))
        }
    }

    @Test func solidMeasuresAreRight() throws {
        let box = try #require(PremadeFigure.solidMeasures(kind: "prism", a: 2, b: 3, h: 4, r: nil))
        #expect(box.volume == 24 && box.total == 52 && box.lateral == 40)
        let pyramid = try #require(PremadeFigure.solidMeasures(kind: "pyramid", a: 4, b: nil, h: 3, r: nil))
        #expect(abs((pyramid.slant ?? 0) - 13.0.squareRoot()) < 1e-12)
        #expect(abs(pyramid.volume - 16) < 1e-12)
        #expect(abs((pyramid.lateral ?? 0) - 4 * (4 * 13.0.squareRoot() / 2)) < 1e-12, "four triangles of base a and height s")
        #expect(abs(pyramid.total - (16 + 8 * 13.0.squareRoot())) < 1e-12)
        let cylinder = try #require(PremadeFigure.solidMeasures(kind: "cylinder", a: nil, b: nil, h: 5, r: 2))
        #expect(abs(cylinder.volume - 20 * Double.pi) < 1e-9 && abs(cylinder.total - 28 * Double.pi) < 1e-9)
        #expect(abs((cylinder.lateral ?? 0) - 20 * Double.pi) < 1e-9)
        let cone = try #require(PremadeFigure.solidMeasures(kind: "cone", a: nil, b: nil, h: 4, r: 3))
        #expect(cone.slant == 5 && abs(cone.volume - 12 * Double.pi) < 1e-9 && abs(cone.total - 24 * Double.pi) < 1e-9)
        #expect(abs((cone.lateral ?? 0) - 15 * Double.pi) < 1e-9)
        let sphere = try #require(PremadeFigure.solidMeasures(kind: "sphere", a: nil, b: nil, h: nil, r: 3))
        #expect(abs(sphere.volume - 36 * Double.pi) < 1e-9 && abs(sphere.total - 36 * Double.pi) < 1e-9)
        // A cone is a third of the cylinder on the same base and height.
        let same = try #require(PremadeFigure.solidMeasures(kind: "cylinder", a: nil, b: nil, h: 4, r: 3))
        #expect(abs(same.volume - 3 * cone.volume) < 1e-9)
        #expect(PremadeFigure.solidMeasures(kind: "cone", a: nil, b: nil, h: 0, r: 3) == nil)
        #expect(PremadeFigure.solidMeasures(kind: "torus", a: 1, b: 1, h: 1, r: 1) == nil)
    }

    @Test func prismIsDrawnWithItsHiddenEdgesDashed() throws {
        let built = try scene("solids", #"{"kind": "prism", "a": 3, "b": 2, "h": 4}"#)
        let drawn = lines(built)
        let solid = drawn.filter { $0.color == "white" && !$0.dashed }, hidden = drawn.filter { $0.color == "muted" && $0.dashed }
        #expect(solid.count == 9 && hidden.count == 3, "a box shows 9 edges and hides 3")
        // Width : height of the front face is a : h, and the receding edge is b·√(0.45² + 0.3²) long.
        #expect(abs(solid[0].length / solid[1].length - 3.0 / 4.0) < 1e-3)
        #expect(abs(hidden[0].length / solid[0].length - 2 * (0.45 * 0.45 + 0.3 * 0.3).squareRoot() / 3) < 1e-3)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("Volume V = a·b·h = 3·2·4 = 24"), "\(labels)")
        #expect(labels.contains("Área total: Aₜ = 2(ab + ah + bh) = 52"), "\(labels)")
        for name in ["a", "b", "h"] { #expect(labels.contains(name), "\(name) missing in \(labels)") }
        // A square-based prism may give only a.
        let square = try scene("solids", #"{"kind": "prism", "a": 2, "h": 5}"#)
        #expect(AnimatedFigureCheck.finalLabels(square).contains("Volume V = a·b·h = 2·2·5 = 20"))
    }

    @Test func pyramidShowsItsHeightAndSlantHeight() throws {
        let built = try scene("solids", #"{"kind": "pyramid", "a": 4, "h": 3}"#)
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains("Volume V = a²·h/3 = 4²·3/3 = 16"), "\(labels)")
        #expect(labels.contains { $0.contains("s = √(h² + (a/2)²) = 3,606") && $0.contains("Área total: a² + 2as = 44,84") }, "\(labels)")
        for name in ["a", "h", "s"] { #expect(labels.contains(name), "\(name) missing in \(labels)") }
        // Four visible edges to the apex are drawn (three seen, one hidden), and the height and slant height are dashed.
        let drawn = lines(built)
        #expect(drawn.filter { $0.color == "white" && !$0.dashed }.count == 2 + 3)
        #expect(drawn.filter { $0.dashed && $0.color == "muted" }.count == 3, "two hidden base edges and the hidden edge to the apex")
        #expect(drawn.filter { $0.dashed && ($0.color == "second" || $0.color == "accent") }.count == 2)
    }

    @Test func cylinderAndConeKeepTheirProportions() throws {
        let cylinder = try scene("solids", #"{"kind": "cylinder", "r": 2, "h": 5}"#)
        let time = 0.95 * (cylinder.duration ?? 0)
        let ellipses = cylinder.elements.filter { $0.kind == .curve }
        #expect(ellipses.count == 3, "top, front of the base, hidden back of the base")
        // The top ellipse is the one that reaches highest.
        let top = try #require(ellipses.max { (AnimatedFigureCheck.curvePoints($0, cylinder, at: time).map(\.y).max() ?? 0) < (AnimatedFigureCheck.curvePoints($1, cylinder, at: time).map(\.y).max() ?? 0) })
        let points = AnimatedFigureCheck.curvePoints(top, cylinder, at: time)
        let width = (points.map(\.x).max() ?? 0) - (points.map(\.x).min() ?? 0)
        let heightOfEllipse = (points.map(\.y).max() ?? 0) - (points.map(\.y).min() ?? 0)
        #expect(abs(heightOfEllipse / width - 0.3) < 1e-2, "a circle seen from the side is a flattened ellipse")
        // Side lines: h = 5 against a diameter of 4.
        let sides = lines(cylinder).filter { $0.color == "white" && !$0.dashed }
        #expect(sides.count == 2 && abs(sides[0].length / width - 5.0 / 4.0) < 1e-2)
        let labels = AnimatedFigureCheck.finalLabels(cylinder)
        #expect(labels.contains { $0.contains("V = π·r²·h = π·2²·5 = 62,83") }, "\(labels)")
        #expect(labels.contains("Área total: Aₜ = 2πr(r + h) = 87,96"), "\(labels)")
        let cone = try scene("solids", #"{"kind": "cone", "r": 3, "h": 4}"#)
        let coneLabels = AnimatedFigureCheck.finalLabels(cone)
        #expect(coneLabels.contains { $0.contains("g = √(r² + h²) = 5") && $0.contains("πr(r + g) = 75,4") }, "\(coneLabels)")
        #expect(coneLabels.contains("Volume V = π·r²·h/3 = 37,7"))
        for name in ["r", "h", "g"] { #expect(coneLabels.contains(name)) }
        // The slant sides meet at the apex above the centre of the base.
        let solidSides = lines(cone).filter { $0.color == "white" && !$0.dashed }
        #expect(solidSides.count == 2 && abs(solidSides[0].length - solidSides[1].length) < 1e-6)
    }

    @Test func sphereHasRadiusAndEquator() throws {
        let built = try scene("solids", #"{"kind": "sphere", "r": 3}"#)
        let time = 0.95 * (built.duration ?? 0)
        let curves = built.elements.filter { $0.kind == .curve }
        #expect(curves.count == 3)
        let circle = AnimatedFigureCheck.curvePoints(curves[0], built, at: time, samples: 120)
        let centre = Point2D(x: ((circle.map(\.x).max() ?? 0) + (circle.map(\.x).min() ?? 0)) / 2, y: ((circle.map(\.y).max() ?? 0) + (circle.map(\.y).min() ?? 0)) / 2)
        let radius = ((circle.map(\.x).max() ?? 0) - (circle.map(\.x).min() ?? 0)) / 2
        for point in circle { #expect(abs(hypot(point.x - centre.x, point.y - centre.y) - radius) < 1e-3, "a sphere is round") }
        let labels = AnimatedFigureCheck.finalLabels(built)
        #expect(labels.contains { $0.contains("V = 4πr³/3 = 4π·3³/3 = 113,1") }, "\(labels)")
        #expect(labels.contains { $0.contains("A = 4πr² = 113,1") })
        #expect(labels.contains("r"))
    }

    @Test func solidSlidersAndRefusals() throws {
        let cone = figure("solids", #"{"kind": "cone", "r": 3, "h": 4}"#)
        #expect(cone.needsParameterRecompile)
        let moved = try #require(cone.mergingParameters(["r": 1, "h": 6]).compile(title: "t", language: AnimatedFigureCheck.language))
        #expect(AnimatedFigureCheck.finalLabels(moved).contains { $0.contains("g = √(r² + h²) = 6,083") })
        #expect(moved.parameters?.map(\.name) == ["r", "h"])
        for json in [#"{"kind": "prism", "a": 3, "b": 2}"#, #"{"kind": "cone", "r": -1, "h": 2}"#, #"{"kind": "sphere"}"#,
                     #"{"kind": "torus", "r": 1}"#, #"{"kind": "pyramid", "a": 0, "h": 2}"#] {
            #expect(figure("solids", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}

// MARK: - Probability tree

extension PremadeFigureBatch3MathTests {
    private static let treeJSON = #"{"events1": ["A", "B"], "p1": [0.3, 0.7], "events2": ["R", "V"], "p2": [[0.5, 0.5], [0.2, 0.8]], "highlight": ["A,R", "B,R"]}"#

    @Test func treeEndsMultiplyAlongTheBranchAndAddUpToOne() {
        let leaves = PremadeFigure.treeLeaves(first: [0.3, 0.7], second: [[0.5, 0.5], [0.2, 0.8]])
        #expect(leaves.count == 4)
        for (value, wanted) in zip(leaves, [0.15, 0.15, 0.14, 0.56]) { #expect(abs(value - wanted) < 1e-12) }
        #expect(abs(leaves.reduce(0, +) - 1) < 1e-12)
        // Total probability of R: P(A)P(R|A) + P(B)P(R|B).
        #expect(abs(leaves[0] + leaves[2] - 0.29) < 1e-12)
        let three = PremadeFigure.treeLeaves(first: [0.2, 0.5, 0.3], second: [[0.6, 0.4], [0.6, 0.4], [0.6, 0.4]])
        #expect(three.count == 6 && abs(three.reduce(0, +) - 1) < 1e-12)
    }

    @Test func treeWritesTheProductOnEveryEnd() throws {
        let built = try scene("probabilityTree", Self.treeJSON)
        let labels = AnimatedFigureCheck.finalLabels(built)
        for text in ["A∩R: 0,3·0,5 = 0,15", "A∩V: 0,3·0,5 = 0,15", "B∩R: 0,7·0,2 = 0,14", "B∩V: 0,7·0,8 = 0,56"] {
            #expect(labels.contains(text), "\(text) missing in \(labels)")
        }
        #expect(labels.contains("P(A∩R) + P(B∩R) = 0,15 + 0,14 = 0,29"), "\(labels)")
        for branch in ["0,3", "0,7", "0,5", "0,2", "0,8"] { #expect(labels.contains(branch)) }
        // Structure: 2 first-stage branches and 4 second-stage branches; each first node sits midway between its ends.
        let compiled = CompiledIllustration(built)
        let values = AnimatedFigureCheck.values(at: 0.95 * (built.duration ?? 0))
        let lines = built.elements.filter { $0.kind == .line }
        #expect(lines.count == 6)
        let rings = built.elements.filter { $0.kind == .circle }
        #expect(rings.count == 6)
        func y(_ text: String) -> [Double] {
            rings.filter { $0.text == text }.compactMap { compiled.value($0.y, values) }
        }
        let a = try #require(y("A").first), b = try #require(y("B").first)
        let ends = rings.filter { $0.text == "R" || $0.text == "V" }.compactMap { compiled.value($0.y, values) }
        #expect(ends.count == 4)
        #expect(abs(a - (ends[0] + ends[1]) / 2) < 1e-3 && abs(b - (ends[2] + ends[3]) / 2) < 1e-3)
        #expect(abs((ends[0] - ends[1]) - (ends[1] - ends[2])) < 1e-3, "the ends are evenly spaced")
        // The ends that are added are drawn in the accent colour.
        let accented = built.elements.filter { $0.kind == .circle && $0.color == "accent" && ($0.text == "R" || $0.text == "V") }
        #expect(accented.count == 2 && accented.allSatisfy { $0.text == "R" })
    }

    @Test func treeSliderSetsTheFirstProbabilityAndTheComplement() throws {
        let tree = figure("probabilityTree", Self.treeJSON)
        #expect(tree.needsParameterRecompile)
        let moved = try #require(tree.mergingParameters(["p": 0.4]).compile(title: "t", language: AnimatedFigureCheck.language))
        let labels = AnimatedFigureCheck.finalLabels(moved)
        #expect(labels.contains("A∩R: 0,4·0,5 = 0,2") && labels.contains("B∩V: 0,6·0,8 = 0,48"), "\(labels)")
        #expect(labels.contains("P(A∩R) + P(B∩R) = 0,2 + 0,12 = 0,32"), "\(labels)")
        #expect(moved.parameters?.first { $0.name == "p" }?.value == 0.4)
        // Three branches at the first stage: no single slider, the figure still draws.
        let three = try scene("probabilityTree", #"{"events1": ["X", "Y", "Z"], "p1": [0.2, 0.5, 0.3], "events2": ["S", "N"], "p2": [0.6, 0.4]}"#)
        #expect(three.parameters == nil || three.parameters?.isEmpty == true)
        #expect(AnimatedFigureCheck.finalLabels(three).contains("Y∩N: 0,5·0,4 = 0,2"))
        #expect(AnimatedFigureCheck.finalLabels(three).contains("A soma dos ramos finais é 1"))
    }

    @Test func treeRefusesProbabilitiesThatAreNotOnes() {
        let base = #""events1": ["A", "B"], "events2": ["R", "V"]"#
        for json in [
            "{\(base), \"p1\": [0.3, 0.6], \"p2\": [0.5, 0.5]}",                           // first stage adds to 0.9
            "{\(base), \"p1\": [0.3, 0.7], \"p2\": [[0.5, 0.5], [0.2, 0.7]]}",              // second row adds to 0.9
            "{\(base), \"p1\": [1.3, -0.3], \"p2\": [0.5, 0.5]}",                           // not probabilities
            "{\(base), \"p1\": [0.3, 0.7], \"p2\": [[0.5, 0.5]]}",                          // a row missing
            #"{"events1": ["A", "A"], "p1": [0.5, 0.5], "events2": ["R", "V"], "p2": [0.5, 0.5]}"#,
            #"{"events1": ["Alpha", "B"], "p1": [0.5, 0.5], "events2": ["R", "V"], "p2": [0.5, 0.5]}"#,
            #"{"events1": ["A"], "p1": [1], "events2": ["R", "V"], "p2": [0.5, 0.5]}"#,
            "{\(base), \"p1\": [0.3, 0.7], \"p2\": [0.5, 0.5], \"highlight\": [\"A,Q\"]}",
            "{\(base), \"p1\": [0.3, 0.7], \"p2\": [0.5, 0.5], \"highlight\": \"A,R\"}",
        ] {
            #expect(figure("probabilityTree", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}

// MARK: - Venn diagram

extension PremadeFigureBatch3MathTests {
    @Test func vennRegionsFollowInclusionExclusion() throws {
        let two = try #require(PremadeFigure.vennRegions(sets: 2, a: 12, b: 8, ab: 3, universe: 20))
        #expect(two == [1: 9, 2: 5, 3: 3, 0: 3])
        #expect(two[1]! + two[2]! + two[3]! == 12 + 8 - 3, "|A ∪ B| = |A| + |B| − |A ∩ B|")
        #expect(two.values.reduce(0, +) == 20, "the regions add up to the universe")
        let three = try #require(PremadeFigure.vennRegions(sets: 3, a: 10, b: 8, c: 6, ab: 4, ac: 3, bc: 2, abc: 1, universe: 20))
        #expect(three == [1: 4, 2: 3, 4: 2, 3: 3, 5: 2, 6: 1, 7: 1, 0: 4])
        let union = three.filter { $0.key != 0 }.values.reduce(0, +)
        #expect(union == 10 + 8 + 6 - 4 - 3 - 2 + 1, "three-set inclusion–exclusion")
        // Each set is the sum of the regions inside it.
        #expect(three[1]! + three[3]! + three[5]! + three[7]! == 10)
        #expect(three[2]! + three[3]! + three[6]! + three[7]! == 8)
        #expect(three[4]! + three[5]! + three[6]! + three[7]! == 6)
        // Impossible numbers: an intersection bigger than a set, or a union bigger than the universe.
        #expect(PremadeFigure.vennRegions(sets: 2, a: 5, b: 8, ab: 6, universe: nil) == nil)
        #expect(PremadeFigure.vennRegions(sets: 2, a: 12, b: 8, ab: 3, universe: 15) == nil)
        #expect(PremadeFigure.vennRegions(sets: 3, a: 10, b: 8, c: 6, ab: 1, ac: 3, bc: 2, abc: 2, universe: nil) == nil)
        let probabilities = try #require(PremadeFigure.vennRegions(sets: 2, a: 0.5, b: 0.4, ab: 0.2, universe: 1))
        #expect(abs(probabilities[0]! - 0.3) < 1e-12)
    }

    @Test func vennLabelsSitInsideTheirOwnRegions() {
        for sets in [2, 3] {
            let circles = PremadeFigure.vennCircles(sets: sets)
            let spots = PremadeFigure.vennLabelSpots(circles, universe: (0.6, 9.4, 0.95, 5.05))
            #expect(spots.count == 1 << sets, "every region of \(sets) sets has a spot")
            for (mask, spot) in spots { #expect(PremadeFigure.vennMask(circles, spot.x, spot.y) == mask, "mask \(mask)") }
        }
    }

    @Test func vennDiagramWritesEveryRegionAndTheCount() throws {
        let two = try scene("vennDiagram", #"{"sets": 2, "A": 12, "B": 8, "AB": 3, "U": 20}"#)
        let labels = AnimatedFigureCheck.finalLabels(two)
        #expect(labels.contains("|A∪B| = |A| + |B| − |A∩B|"), "\(labels)")
        #expect(labels.contains("= 12 + 8 − 3 = 17  ·  fora: 20 − 17 = 3"), "\(labels)")
        for text in ["9", "5", "3", "fora: 3"] { #expect(labels.contains(text), "\(text) missing in \(labels)") }
        // The numbers stand where they belong: 9 in A only, 5 in B only, 3 in the lens.
        let compiled = CompiledIllustration(two)
        let values = AnimatedFigureCheck.values(at: 0.95 * (two.duration ?? 0))
        let circles = PremadeFigure.vennCircles(sets: 2)
        for label in two.elements where label.kind == .label {
            guard let text = label.text, ["9", "5", "3"].contains(text), let x = compiled.value(label.x, values), let y = compiled.value(label.y, values) else { continue }
            let mask = PremadeFigure.vennMask(circles, x, y)
            #expect(mask == (text == "9" ? 1 : text == "5" ? 2 : 3), "\(text) is in region \(mask)")
        }
        let three = try scene("vennDiagram", #"{"sets": 3, "A": 10, "B": 8, "C": 6, "AB": 4, "AC": 3, "BC": 2, "ABC": 1, "U": 20}"#)
        let threeLabels = AnimatedFigureCheck.finalLabels(three)
        #expect(threeLabels.contains("= 10 + 8 + 6 − 4 − 3 − 2 + 1 = 16  ·  fora: 20 − 16 = 4"), "\(threeLabels)")
        #expect(three.elements.filter { $0.kind == .curve }.count == 3)
        // Probabilities: P(A∪B) and the rest of the sample space.
        let probability = try scene("vennDiagram", #"{"sets": 2, "A": 0.5, "B": 0.4, "AB": 0.2, "measure": "probability"}"#)
        let chances = AnimatedFigureCheck.finalLabels(probability)
        #expect(chances.contains("P(A∪B) = P(A) + P(B) − P(A∩B)"), "\(chances)")
        #expect(chances.contains("= 0,5 + 0,4 − 0,2 = 0,7  ·  fora: 1 − 0,7 = 0,3"), "\(chances)")
        #expect(chances.contains("0,3") && chances.contains("0,2") && chances.contains("fora: 0,3"))
    }

    @Test func vennSliderMovesTheOverlapAndKeepsCountsWhole() throws {
        let base = figure("vennDiagram", #"{"sets": 2, "A": 12, "B": 8, "AB": 3, "U": 20}"#)
        #expect(base.needsParameterRecompile)
        let moved = try #require(base.mergingParameters(["AB": 5.4]).compile(title: "t", language: AnimatedFigureCheck.language))
        let labels = AnimatedFigureCheck.finalLabels(moved)
        #expect(labels.contains("= 12 + 8 − 5 = 15  ·  fora: 20 − 15 = 5"), "\(labels)")
        #expect(moved.parameters?.first { $0.name == "AB" }?.value == 5)
        // Every setting of the slider is a possible diagram.
        let slider = try #require(moved.parameters?.first)
        #expect(slider.min == 0 && slider.max == 8)
        for json in [#"{"sets": 2, "A": 5, "B": 8, "AB": 6}"#, #"{"sets": 3, "A": 5, "B": 8, "AB": 2}"#, #"{"sets": 4, "A": 5, "B": 8, "AB": 2}"#,
                     #"{"sets": 2, "A": 5, "B": 8, "AB": 2, "U": 9}"#, #"{"sets": 2, "A": 0.5, "B": 0.4, "AB": 0.2, "U": 2, "measure": "probability"}"#,
                     #"{"sets": 2, "A": 5, "B": 8, "AB": 2, "measure": "odds"}"#] {
            #expect(figure("vennDiagram", json).compile(title: "t", language: "English") == nil, "\(json)")
        }
    }
}
