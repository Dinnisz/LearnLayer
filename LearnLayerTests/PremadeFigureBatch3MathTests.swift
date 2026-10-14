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
