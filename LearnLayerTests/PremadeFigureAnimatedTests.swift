import Foundation
import Testing
@testable import LearnLayer

/// What every animated premade figure must satisfy, measured the way the
/// renderer reads a scene: expressions evaluated at a moment in time.
@MainActor enum AnimatedFigureCheck {
    static let language = "Portuguese (Portugal)"

    static func scene(_ figure: PremadeFigure) -> Illustration? {
        figure.compile(title: "t", language: language)
    }

    static func times(_ scene: Illustration) -> [Double] {
        let duration = scene.duration ?? 0
        return [0, 0.2 * duration, 0.4 * duration, 0.6 * duration, 0.8 * duration, 0.95 * duration]
    }

    static func values(at time: Double) -> [String: Double] { ["t": time, "revealed": 1, "step": 1000] }

    private static func isShown(_ element: Illustration.Element, _ compiled: CompiledIllustration, _ values: [String: Double]) -> Bool {
        guard let visible = element.visible else { return true }
        guard let value = compiled.value(visible, values), value.isFinite else { return false }
        return value > 0
    }

    /// The box a label covers, nil when its position cannot be evaluated.
    static func labelBox(_ element: Illustration.Element, _ compiled: CompiledIllustration, _ values: [String: Double]) -> LabelBoard.Box? {
        guard element.kind == .label, let text = element.text,
              let x = compiled.value(element.x, values), let y = compiled.value(element.y, values),
              x.isFinite, y.isFinite else { return nil }
        return LabelBoard.box(text, x: x, y: y, anchor: element.anchor ?? "leading")
    }

    /// Everything drawn at `time` lies inside the 10 × 6 world.
    static func boundsProblems(_ scene: Illustration, at time: Double) -> [String] {
        let compiled = CompiledIllustration(scene)
        let values = values(at: time)
        var problems: [String] = []
        func inside(_ x: Double?, _ y: Double?, _ what: String) {
            guard let x, let y, x.isFinite, y.isFinite else { return }
            if x < -0.001 || x > 10.001 || y < -0.001 || y > 6.001 {
                problems.append("\(what) at (\(x), \(y)) when t = \(time)")
            }
        }
        func number(_ text: String?) -> Double? { compiled.value(text, values) }
        for (index, element) in scene.elements.enumerated() where isShown(element, compiled, values) {
            let name = "#\(index) \(element.kind.rawValue) \(element.text ?? "")"
            switch element.kind {
            case .point, .line, .arrow, .component, .state, .transition, .spring:
                inside(number(element.x), number(element.y), name)
                inside(number(element.x2), number(element.y2), name)
            case .rect:
                if let x = number(element.x), let y = number(element.y), let w = number(element.w), let h = number(element.h) {
                    inside(x, y, name)
                    inside(x + w, y + h, name)
                }
            case .circle:
                if let x = number(element.x), let y = number(element.y), let r = number(element.r) {
                    inside(x - r, y - r, name)
                    inside(x + r, y + r, name)
                }
            case .label:
                if let box = labelBox(element, compiled, values) {
                    inside(box.minX, box.minY, name)
                    inside(box.maxX, box.maxY, name)
                }
            case .shape:
                for point in compiled.shapePoints(element, values) { inside(point.x, point.y, name) }
            case .curve:
                guard let from = number(element.from), let to = number(element.to) else { break }
                for step in 0...40 {
                    var local = values
                    local["s"] = from + (to - from) * Double(step) / 40
                    inside(compiled.value(element.curveX, local), compiled.value(element.curveY, local), name)
                }
            default:
                break
            }
        }
        return problems
    }

    /// Labels shown together at `time` must not cover one another.
    static func overlapProblems(_ scene: Illustration, at time: Double) -> [String] {
        let compiled = CompiledIllustration(scene)
        let values = values(at: time)
        var boxes: [(text: String, box: LabelBoard.Box)] = []
        for element in scene.elements where isShown(element, compiled, values) {
            if let box = labelBox(element, compiled, values), let text = element.text { boxes.append((text, box)) }
        }
        var problems: [String] = []
        for first in boxes.indices {
            for second in boxes.indices where second > first {
                let a = boxes[first].box, b = boxes[second].box
                let shrunk = LabelBoard.Box(minX: b.minX + 0.02, maxX: b.maxX - 0.02, minY: b.minY + 0.02, maxY: b.maxY - 0.02)
                if a.overlaps(shrunk) { problems.append("“\(boxes[first].text)” covers “\(boxes[second].text)” when t = \(time)") }
            }
        }
        return problems
    }

    /// What is drawn, and where, at `time`: it differs between two moments if the figure moves or reveals.
    static func signature(_ scene: Illustration, at time: Double) -> [Double] {
        let compiled = CompiledIllustration(scene)
        let values = values(at: time)
        var result: [Double] = []
        for element in scene.elements {
            guard isShown(element, compiled, values) else { result.append(-1); continue }
            for text in [element.x, element.y, element.x2, element.y2, element.w, element.h, element.to] {
                let value = compiled.value(text, values) ?? -999
                result.append(value.isFinite ? value : -998)
            }
        }
        return result
    }

    static func animates(_ scene: Illustration) -> Bool {
        let duration = scene.duration ?? 0
        return duration > 0 && signature(scene, at: 0) != signature(scene, at: 0.8 * duration)
    }

    /// The text of every label shown at `time`.
    static func labels(_ scene: Illustration, at time: Double) -> [String] {
        let compiled = CompiledIllustration(scene)
        let values = values(at: time)
        return scene.elements.filter { $0.kind == .label && isShown($0, compiled, values) }.compactMap(\.text)
    }

    /// The finished picture's labels.
    static func finalLabels(_ scene: Illustration) -> [String] { labels(scene, at: 0.95 * (scene.duration ?? 0)) }

    /// Points a curve element passes through at `time`, in world coordinates.
    static func curvePoints(_ element: Illustration.Element, _ scene: Illustration, at time: Double, samples: Int = 60) -> [Point2D] {
        let compiled = CompiledIllustration(scene)
        let values = values(at: time)
        if element.kind == .shape { return compiled.shapePoints(element, values) }
        guard let from = compiled.value(element.from, values), let to = compiled.value(element.to, values) else { return [] }
        var points: [Point2D] = []
        for step in 0...samples {
            var local = values
            local["s"] = from + (to - from) * Double(step) / Double(samples)
            if let x = compiled.value(element.curveX, local), let y = compiled.value(element.curveY, local), x.isFinite, y.isFinite {
                points.append(Point2D(x: x, y: y))
            }
        }
        return points
    }

    /// A number as the figures print it in Portuguese.
    static func pt(_ value: Double) -> String { TemplateWords(language: language).number(value) }
}

@Suite @MainActor struct PremadeFigureAnimatedTests {
    @Test func galleryHasEveryAnimatedType() {
        let sampled = Set(PremadeFigure.animatedGallery.map(\.type))
        let expected = Set(PremadeFigure.offeredAnimatedKinds.map(\.rawValue))
        #expect(sampled == expected)
        #expect(PremadeFigure.animatedGallery.count >= expected.count)
    }

    @Test func everyAnimatedFigureFitsDrawsAndMoves() {
        for figure in PremadeFigure.animatedGallery {
            guard let scene = AnimatedFigureCheck.scene(figure) else {
                Issue.record("\(figure.type) did not compile")
                continue
            }
            #expect((scene.duration ?? 0) > 0, "\(figure.type) has no duration")
            #expect(CompiledIllustration(scene).isDrawable, "\(figure.type) is not drawable")
            #expect(AnimatedFigureCheck.animates(scene), "\(figure.type) does not change over its duration")
            #expect(PremadeFigure.withinBounds(scene), "\(figure.type) leaves the picture")
            for time in AnimatedFigureCheck.times(scene) {
                let outside = AnimatedFigureCheck.boundsProblems(scene, at: time)
                #expect(outside.isEmpty, "\(figure.type): \(outside.prefix(3))")
                let covered = AnimatedFigureCheck.overlapProblems(scene, at: time)
                #expect(covered.isEmpty, "\(figure.type): \(covered.prefix(3))")
            }
        }
    }

    @Test func englishFiguresKeepTheirDecimalPoint() throws {
        let figure = PremadeFigure.sample("riemannSums", #"{"f": "x^2", "a": 0, "b": 2, "n": 6}"#)
        let scene = try #require(figure.compile(title: "t", language: "English"))
        let text = AnimatedFigureCheck.finalLabels(scene).joined(separator: " ")
        #expect(text.contains("2.04"))
        #expect(!text.contains("2,04"))
    }

    @Test func unknownOrInvalidParamsFallBack() {
        #expect(PremadeFigure(type: "hypercube", params: [:]).compile(title: "t", language: "English") == nil)
        for kind in PremadeFigure.AnimatedKind.allCases where !["expLog", "complexityChart"].contains(kind.rawValue) {
            let figure = PremadeFigure(type: kind.rawValue, params: ["nonsense": .string("?")])
            #expect(figure.compile(title: "t", language: "English") == nil, "\(kind.rawValue) accepted empty params")
        }
        #expect(PremadeFigure.sample("riemannSums", #"{"f": "x +* 2", "a": 0, "b": 1}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("riemannSums", #"{"f": "x", "a": 2, "b": 1}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("expLog", #"{"base": 1}"#).compile(title: "t", language: "English") == nil)
        #expect(PremadeFigure.sample("limitApproach", #"{"f": "y", "a": 1}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func invalidAnimatedFigureFallsBackToTheModelsOwnDrawing() {
        let free = Illustration(title: "t", width: 10, height: 6, parameters: [], elements: [.init(kind: .point, x: "1", y: "1")])
        var withBadPremade = free
        withBadPremade.premade = PremadeFigure.sample("signTable", #"{"factors": []}"#)
        #expect(withBadPremade.applyingPremadeFigure(language: "English").elements.count == 1)
    }
}

// MARK: - Calculus 1

@Suite @MainActor struct PremadeFigureCalculusTests {
    private func figure(_ type: String, _ json: String) -> PremadeFigure { PremadeFigure.sample(type, json) }

    @Test func limitsFromBothSides() throws {
        let hole = try #require(PlottedFunction("(x^2-1)/(x-1)"))
        #expect(PremadeFigure.lateralLimit(of: hole, at: 1, side: -1) == 2)
        #expect(PremadeFigure.lateralLimit(of: hole, at: 1, side: 1) == 2)
        let blowUp = try #require(PlottedFunction("1/x^2"))
        #expect(PremadeFigure.lateralLimit(of: blowUp, at: 0, side: 1) == .infinity)
        let jump = try #require(PlottedFunction("abs(x)/x"))
        #expect(PremadeFigure.lateralLimit(of: jump, at: 0, side: -1) == -1)
        #expect(PremadeFigure.lateralLimit(of: jump, at: 0, side: 1) == 1)
    }

    @Test func limitFigureStatesTheLimitAndApproachesIt() throws {
        let scene = try #require(AnimatedFigureCheck.scene(figure("limitApproach", #"{"f": "(x^2-1)/(x-1)", "a": 1}"#)))
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("lim x→1 f(x) = 2"))
        // The moving points are two dots that end close to the point x = 1.
        let compiled = CompiledIllustration(scene)
        let dots = scene.elements.filter { $0.kind == .point && $0.color != "white" }
        let early = dots.compactMap { compiled.value($0.x, AnimatedFigureCheck.values(at: 0.1)) }
        let late = dots.compactMap { compiled.value($0.x, AnimatedFigureCheck.values(at: 0.95 * (scene.duration ?? 0))) }
        #expect(dots.count == 2)
        #expect(abs(late[0] - late[1]) < abs(early[0] - early[1]) * 0.1)
        let jump = try #require(AnimatedFigureCheck.scene(figure("limitApproach", #"{"f": "abs(x)/x", "a": 0}"#)))
        #expect(AnimatedFigureCheck.finalLabels(jump).contains("lim x→0⁻ f(x) = −1"))
        #expect(AnimatedFigureCheck.finalLabels(jump).contains("lim x→0⁺ f(x) = 1"))
    }

    @Test func derivativeOfASquare() throws {
        let square = try #require(PlottedFunction("x^2"))
        #expect(PremadeFigure.derivative(of: square, at: 3) == 6)
        #expect(PremadeFigure.derivative(of: square, at: -1.5) == -3)
        // A corner has no tangent: the two one-sided slopes differ.
        let corner = try #require(PlottedFunction("abs(x)"))
        #expect(PremadeFigure.derivative(of: corner, at: 0) == nil)
        #expect(PremadeFigure.derivative(of: corner, at: 2) == 1)
        #expect(PremadeFigure.sample("tangentLine", #"{"f": "abs(x)", "a": 0}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func secantTurnsIntoTheTangent() throws {
        let scene = try #require(AnimatedFigureCheck.scene(figure("tangentLine", #"{"f": "x^2/2", "a": 1, "xMin": -1, "xMax": 3}"#)))
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("declive da tangente: f′(1) = 1"))
        // The secant's second point starts away from P and ends beside it.
        let compiled = CompiledIllustration(scene)
        let chord = try #require(scene.elements.first { $0.kind == .line && $0.color == "second" })
        func length(at time: Double) -> Double {
            let values = AnimatedFigureCheck.values(at: time)
            let dx = (compiled.value(chord.x2, values) ?? 0) - (compiled.value(chord.x, values) ?? 0)
            let dy = (compiled.value(chord.y2, values) ?? 0) - (compiled.value(chord.y, values) ?? 0)
            return hypot(dx, dy)
        }
        let duration = scene.duration ?? 0
        #expect(length(at: 0) > 1)
        #expect(length(at: 0.95 * duration) < 0.15)
    }

    @Test func maclaurinCoefficientsAndApproximation() throws {
        let sine = try #require(PremadeFigure.taylorCoefficients("sin", degree: 5))
        let expectedSine: [Double] = [0, 1, 0, -1.0 / 6, 0, 1.0 / 120]
        #expect(sine == expectedSine)
        let expectedCosine: [Double] = [1, 0, -0.5, 0, 1.0 / 24]
        #expect(PremadeFigure.taylorCoefficients("cos", degree: 4) == expectedCosine)
        let expectedExp: [Double] = [1, 1, 0.5, 1.0 / 6]
        #expect(PremadeFigure.taylorCoefficients("exp", degree: 3) == expectedExp)
        let expectedLn1p: [Double] = [0, 1, -0.5, 1.0 / 3]
        #expect(PremadeFigure.taylorCoefficients("ln1p", degree: 3) == expectedLn1p)
        let expectedGeometric: [Double] = [1, 1, 1]
        #expect(PremadeFigure.taylorCoefficients("geometric", degree: 2) == expectedGeometric)
        let expectedAtan: [Double] = [0, 1, 0, -1.0 / 3]
        #expect(PremadeFigure.taylorCoefficients("atan", degree: 3) == expectedAtan)
        let value = sine.enumerated().reduce(0.0) { $0 + $1.element * pow(0.5, Double($1.offset)) }
        #expect(abs(value - sin(0.5)) < 1e-4)
        #expect(PremadeFigure.taylorCoefficients("sec", degree: 3) == nil)
        let scene = try #require(AnimatedFigureCheck.scene(figure("taylorPolynomials", #"{"function": "sin", "degrees": [1, 3, 5]}"#)))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("P₁") && labels.contains("P₃") && labels.contains("P₅"))
        #expect(scene.elements.filter { $0.kind == .curve }.count >= 4)
    }

    @Test func riemannSumsOfASquare() throws {
        let square = try #require(PlottedFunction("x^2"))
        #expect(abs((PremadeFigure.riemannSum(square, a: 0, b: 1, n: 4, rule: "left") ?? 0) - 0.21875) < 1e-12)
        #expect(abs((PremadeFigure.riemannSum(square, a: 0, b: 1, n: 4, rule: "right") ?? 0) - 0.46875) < 1e-12)
        #expect(abs((PremadeFigure.riemannSum(square, a: 0, b: 1, n: 4, rule: "midpoint") ?? 0) - 0.328125) < 1e-12)
        #expect(abs((PremadeFigure.integral(square, a: 0, b: 1) ?? 0) - 1.0 / 3) < 1e-9)
        let scene = try #require(AnimatedFigureCheck.scene(figure("riemannSums", #"{"f": "x^2", "a": 0, "b": 2, "n": 6}"#)))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("Soma (n = 6, esquerda): 2,04"))
        #expect(labels.contains("Integral: 2,67"))
        // The rectangles appear one after another, each as tall as f at its left edge.
        let boxes = scene.elements.filter { $0.kind == .rect }
        #expect(boxes.count == 6)
        let compiled = CompiledIllustration(scene)
        let shown = [0.2, 0.5, 0.8].map { fraction in
            boxes.filter { (compiled.value($0.visible, AnimatedFigureCheck.values(at: fraction * (scene.duration ?? 0))) ?? 0) > 0 }.count
        }
        #expect(shown[0] <= shown[1] && shown[1] <= shown[2] && shown[2] == 6 && shown[0] < 6)
    }

    @Test func solidsOfRevolution() throws {
        let one = try #require(PlottedFunction("1"))
        #expect(abs((PremadeFigure.revolutionVolume(one, a: 0, b: 2) ?? 0) - 2 * Double.pi) < 1e-9)
        let line = try #require(PlottedFunction("x"))
        #expect(abs((PremadeFigure.revolutionVolume(line, a: 0, b: 1) ?? 0) - Double.pi / 3) < 1e-9)
        let scene = try #require(AnimatedFigureCheck.scene(figure("revolutionVolume", #"{"f": "sqrt(x)", "a": 0, "b": 4}"#)))
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("V = π∫ f(x)² dx = \(AnimatedFigureCheck.pt(8 * Double.pi))"))
        #expect(scene.elements.filter { $0.kind == .curve && $0.color == "accent" }.count == 8)
        #expect(PremadeFigure.sample("revolutionVolume", #"{"f": "x-1", "a": 0, "b": 2}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func signTableMultipliesTheFactors() throws {
        let factors = [
            SignFactor(name: "x − 1", root: 1, rightSign: 1, denominator: false),
            SignFactor(name: "x + 2", root: -2, rightSign: 1, denominator: false),
            SignFactor(name: "x", root: 0, rightSign: 1, denominator: true),
        ]
        let table = PremadeFigure.signTable(factors)
        #expect(table.roots == [-2, 0, 1])
        #expect(table.rows[0] == ["−", "", "−", "", "−", "0", "+"])
        #expect(table.rows[1] == ["−", "0", "+", "", "+", "", "+"])
        #expect(table.result == ["−", "0", "+", "||", "−", "0", "+"])
        // A factor that decreases, 1 − x, flips the product.
        let flipped = PremadeFigure.signTable([SignFactor(name: "1 − x", root: 1, rightSign: -1, denominator: false)])
        #expect(flipped.result == ["+", "0", "−"])
        let scene = try #require(AnimatedFigureCheck.scene(figure("signTable", #"{"factors": [{"name": "x − 1", "root": 1}, {"name": "x + 2", "root": -2}, {"name": "x", "root": 0, "denominator": true}]}"#)))
        #expect(AnimatedFigureCheck.finalLabels(scene).filter { $0 == "||" }.count == 2)
        #expect(PremadeFigure.sample("signTable", #"{"factors": []}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func variationTableFollowsTheDerivative() throws {
        let cubic = try #require(PlottedFunction("x^3-3*x"))
        #expect(PremadeFigure.variationSigns(cubic, bounds: [-3, -1, 1, 3]) == [1, -1, 1])
        let scene = try #require(AnimatedFigureCheck.scene(figure("variationTable", #"{"f": "x^3-3*x", "xMin": -3, "xMax": 3, "points": [-1, 1]}"#)))
        let text = AnimatedFigureCheck.finalLabels(scene)
        #expect(text.contains("máx. f(−1) = 2 · mín. f(1) = −2"))
        #expect(text.contains("−18") && text.contains("18"))
        #expect(PremadeFigure.sample("variationTable", #"{"f": "x", "xMin": 0, "xMax": 1, "points": [5]}"#).compile(title: "t", language: "English") == nil)
        // A listed point where f′ is not zero is not a critical point.
        #expect(PremadeFigure.sample("variationTable", #"{"f": "x^3-3*x", "xMin": -3, "xMax": 3, "points": [0.5]}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func piecewiseBranchesAndOpenEnds() throws {
        let sample = figure("piecewiseFunction", #"{"pieces": [{"f": "x+2", "from": -3, "to": 0}, {"f": "x^2", "from": 0, "to": 2}]}"#)
        let pieces = try #require(sample.piecewisePieces())
        #expect(PremadeFigure.piecewiseValue(pieces, at: -3) == -1)
        #expect(PremadeFigure.piecewiseValue(pieces, at: -1) == 1)
        #expect(PremadeFigure.piecewiseValue(pieces, at: 0) == 0)
        #expect(PremadeFigure.piecewiseValue(pieces, at: 2) == 4)
        #expect(PremadeFigure.piecewiseValue(pieces, at: 3) == nil)
        // The first branch is open where the second starts: one open point at (0, 2), three closed or open ends in all.
        let scene = try #require(AnimatedFigureCheck.scene(sample))
        #expect(scene.elements.filter { $0.kind == .circle }.count == 1)
        #expect(scene.elements.filter { $0.kind == .point }.count == 3)
        #expect(PremadeFigure.sample("piecewiseFunction", #"{"pieces": [{"f": "x", "from": 0, "to": 2}, {"f": "x", "from": 1, "to": 3}]}"#).compile(title: "t", language: "English") == nil)
    }

    @Test func rationalAsymptotesAreFound() throws {
        func found(_ n: String, _ d: String, _ low: Double = -6, _ high: Double = 6) throws -> RationalAsymptotes {
            let result = PremadeFigure.rationalAsymptotes(
                numerator: try #require(PlottedFunction(n)), denominator: try #require(PlottedFunction(d)), xLow: low, xHigh: high
            )
            return try #require(result)
        }
        let slant = try found("x^2+1", "x-1")
        #expect(slant.vertical == [1] && slant.slantSlope == 1 && slant.slantIntercept == 1 && slant.horizontal == nil)
        let horizontal = try found("2*x+1", "x-3")
        #expect(horizontal.vertical == [3] && horizontal.horizontal == 2 && horizontal.slantSlope == nil)
        let hole = try found("x^2-1", "x-1")
        #expect(hole.vertical.isEmpty && hole.holes == [1] && hole.slantSlope == 1)
        let double = try found("1", "x^2", -5, 7)
        #expect(double.vertical == [0] && double.horizontal == 0)
        let twoRoots = try found("x", "x^2-4")
        #expect(twoRoots.vertical == [-2, 2] && twoRoots.horizontal == 0)
        let scene = try #require(AnimatedFigureCheck.scene(figure("rationalAsymptotes", #"{"numerator": "x^2+1", "denominator": "x-1", "xMin": -5, "xMax": 7}"#)))
        let labels = AnimatedFigureCheck.finalLabels(scene)
        #expect(labels.contains("x = 1") && labels.contains("y = x + 1"))
        #expect(PremadeFigure.lineText(slope: -2, intercept: -0.5) { AnimatedFigureCheck.pt($0) } == "y = −2x − 0,5")
    }

    @Test func exponentialAndLogarithmAreMirrorImages() throws {
        #expect(abs(PremadeFigure.logBase(2, 8) - 3) < 1e-12)
        for x in [0.3, 1.0, 2.5] { #expect(abs(pow(2, PremadeFigure.logBase(2, pow(2, x))) - pow(2, x)) < 1e-9) }
        let scene = try #require(AnimatedFigureCheck.scene(figure("expLog", #"{"base": 2}"#)))
        // Equal units on both axes: the dashed line is y = x, at 45°.
        let mirror = try #require(scene.elements.first { $0.kind == .line && $0.dashed == true && $0.color == "muted" })
        let compiled = CompiledIllustration(scene)
        let values = AnimatedFigureCheck.values(at: 0.95 * (scene.duration ?? 0))
        let dx = (compiled.value(mirror.x2, values) ?? 0) - (compiled.value(mirror.x, values) ?? 0)
        let dy = (compiled.value(mirror.y2, values) ?? 0) - (compiled.value(mirror.y, values) ?? 0)
        #expect(abs(dx - dy) < 1e-9 && dx > 1)
        // Reflecting the exponential through that line gives points of the logarithm: (x, 2ˣ) ↔ (2ˣ, x).
        let growth = try #require(scene.elements.first { $0.kind == .curve && $0.color == "white" })
        let logarithm = scene.elements.filter { $0.kind == .curve && $0.color == "accent" }
        let up = AnimatedFigureCheck.curvePoints(growth, scene, at: values["t"] ?? 0)
        let down = logarithm.flatMap { AnimatedFigureCheck.curvePoints($0, scene, at: values["t"] ?? 0, samples: 400) }
        let offset = (compiled.value(mirror.x, values) ?? 0) - (compiled.value(mirror.y, values) ?? 0)
        // World (X, Y) is (x + c1, y + c2); reflecting math (x, y) to (y, x) gives world (Y + d, X − d) with d = c1 − c2.
        var candidates = 0, matched = 0
        for point in up {
            let reflected = Point2D(x: point.y + offset, y: point.x - offset)
            guard reflected.x > 4.8, reflected.x < 7.6, reflected.y > 1.5, reflected.y < 4.8 else { continue }
            candidates += 1
            if down.contains(where: { hypot($0.x - reflected.x, $0.y - reflected.y) < 0.05 }) { matched += 1 }
        }
        #expect(candidates >= 3 && matched == candidates)
        #expect(AnimatedFigureCheck.finalLabels(scene).contains("log₂ x"))
    }
}
