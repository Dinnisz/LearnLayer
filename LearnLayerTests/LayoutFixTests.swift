import Foundation
import Testing
@testable import LearnLayer

@Suite
struct LayoutFixTests {
    @Test func selfTestFailsWhenTheExplanationStaysClosed() {
        let closed = SelfTestReport.failure(explanationOpen: false, equationText: nil, visibleSteps: -1, parameter: .nan)
        #expect(closed == "explanation did not open")
        let opened = SelfTestReport.failure(
            explanationOpen: true, equationText: "x(t) = x₀ + v₀t + ½at²", visibleSteps: 4, parameter: 4
        )
        #expect(opened == nil)
        let noSteps = SelfTestReport.failure(explanationOpen: true, equationText: "x(t) = a", visibleSteps: 0, parameter: 2)
        #expect(noSteps == "explanation did not open")
    }

    @Test func parameterPromptUsesTheEquationSymbol() {
        let equation = "x(t) = x₀ + v₀t + ½at²"
        let rewritten = ExplanationScript.aligningParameterSymbol(in: "E se duplicares α?", equation: equation, symbol: "a")
        #expect(rewritten == "E se duplicares a?")
        let kept = ExplanationScript.aligningParameterSymbol(in: "E se duplicares α?", equation: "E = α + β", symbol: "a")
        #expect(kept == "E se duplicares α?")
        let greekEquation = ExplanationScript.aligningParameterSymbol(in: "E se duplicares α?", equation: "y = αt", symbol: "α")
        #expect(greekEquation == "E se duplicares α?")
    }

    @Test func trigNotationFollowsTheLanguage() {
        let formula = #"a=g\sin\theta=g\,\frac{h}{1{,}50}"#
        let portuguese = ExamNotation.trig(inLatex: formula, language: "Portuguese (Portugal)")
        #expect(portuguese.contains(#"\sen"#))
        #expect(!portuguese.contains(#"\sin"#))
        let english = ExamNotation.trig(inLatex: #"a=g\sen\theta"#, language: "English")
        #expect(english.contains(#"\sin"#))
        #expect(ExamNotation.trig(inProse: "P sen θ, e sen θ = h/1,50.", language: "English") == "P sin θ, e sin θ = h/1,50.")
        #expect(ExamNotation.trig(inProse: "o sinal de f' e sin θ", language: "Portuguese (Portugal)") == "o sinal de f' e sen θ")
    }

    @Test func followUpMockAnswersTheQuestionItWasAsked() {
        let canned = TextHelp(
            subject: "Physics",
            asks: "It describes how position changes with time when the acceleration is constant.",
            hint: "Think about which term grows fastest as time goes on.",
            explanation: [
                "The car starts at x₀ and already moves at v₀.",
                "The term ½at² adds the extra distance from speeding up.",
                "That t² is why the graph of position against time is a parabola.",
            ],
            graph: nil,
            followUps: nil
        )
        let question = "Why does only E_z survive on the axis?"
        let context = TextHelpContext.followUp(
            studentQuestion: question,
            exercise: "The field of a charged disc.",
            partLabel: "I.2",
            partAsks: "The field E at the same point P.",
            partAnswer: "E_z(z) = (σ/2ε₀)(z/|z| − z/√(R² + z²))"
        )
        #expect(context.contains("Student's question: \(question)"))
        #expect(context.contains("Current part I.2"))
        let help = TextHelpMock.keyed(canned, context: context)
        let body = help.explanation.joined(separator: " ")
        #expect(body.contains("E_z"))
        #expect(body.contains("axis"))
        #expect(!body.contains("parabola"))
        #expect(!body.contains("½at"))
        let passage = TextHelpMock.keyed(canned, context: "Text around the equation on the page.")
        #expect(passage.explanation == canned.explanation)
    }

    @Test func noteMathIsSplitOutForTypesetting() {
        let factor = NoteMath.pieces("Para x < 3, 3 − x > 0, logo e^{3−x} > 1 e o segundo fator é positivo")
        let math = factor.filter(\.isMath).map { NoteMath.latex($0.text) }
        #expect(math.contains { $0.contains("x") && $0.contains("<") && $0.contains("3") })
        #expect(math.contains { $0.contains("e^{3-x}") && $0.contains(">") })
        #expect(factor.contains { !$0.isMath && $0.text.contains("segundo fator") })

        let monotony = NoteMath.pieces("f' < 0 em ]−∞, 0[ e f' > 0 em ]0, 3[")
        let rendered = monotony.filter(\.isMath).map { NoteMath.latex($0.text) }
        #expect(rendered.contains { $0.contains("f'") && $0.contains("<") })
        #expect(rendered.contains { $0.contains("\\infty") })
        #expect(monotony.contains { !$0.isMath && $0.text.contains("em") })
        let plain = NoteMath.pieces("A resultante é a componente do peso.")
        #expect(!plain.contains { $0.isMath })
    }

    @Test func aShortTimeAxisOpensUntilTheCurveShows() {
        let graph = ExplanationScript.Graph(
            xLabel: "t", yLabel: "x", variable: "t",
            expression: "x0 + v0*t + 0.5*a*t^2",
            xMin: 0, xMax: 0.4,
            parameters: [
                .init(name: "x0", value: 0, min: 0, max: 0),
                .init(name: "v0", value: 2, min: 0, max: 5),
                .init(name: "a", value: 2, min: -1, max: 4),
            ],
            draggable: "a", area: nil, showsCar: true
        )
        let opened = graph.withReadableCurve()
        #expect(opened.xMax >= 3)
        let start = opened.y(at: opened.xMin, parameter: 2)
        let end = opened.y(at: opened.xMax, parameter: 2)
        #expect(abs(end - start) > 2)
        let wide = ExplanationScript.Graph(
            xLabel: "t", yLabel: "x", variable: "t",
            expression: "x0 + v0*t + 0.5*a*t^2",
            xMin: 0, xMax: 4,
            parameters: graph.parameters, draggable: "a", area: nil, showsCar: true
        )
        #expect(wide.withReadableCurve().xMax == 4)
    }

    /// The exam's arcsen(x/(1+x²)) / (cosh x)^(1/x) at 0: the left branch dips under the x axis,
    /// where the tick "−2" used to sit on it. No axis number lies on a drawn branch.
    @Test func continuityTickNumbersStayOffTheBranches() throws {
        let continuity = Continuity(
            point: 0, pointText: "0",
            left: "asin(x/(1+x^2))", right: "cosh(x)^(1/x)",
            value: nil, closedSide: nil
        )
        let drawing = try #require(IllustrationTemplate.continuityIllustration(continuity, title: "f", language: "Portuguese (Portugal)"))
        let numbers = drawing.elements.compactMap { element -> LabelBox? in
            guard element.color == "muted", let text = element.text, Double(text.replacingOccurrences(of: "−", with: "-")) != nil,
                  let box = TemplateBuilder.labelBox(of: element, height: 0.58) else { return nil }
            return LabelBox(text: text, minX: box.minX, maxX: box.maxX, minY: box.minY, maxY: box.maxY)
        }
        #expect(numbers.count >= 4)
        let curves = drawing.elements.filter { $0.kind == .curve }
        #expect(curves.count == 2)
        for curve in curves {
            let x = try Expression(try #require(curve.curveX)), y = try Expression(try #require(curve.curveY))
            let from = try #require(Double(curve.from ?? "")), to = try #require(Double(curve.to ?? ""))
            for index in 0...400 {
                let s = from + (to - from) * Double(index) / 400
                let px = x.evaluate(["s": s]), py = y.evaluate(["s": s])
                guard px.isFinite, py.isFinite else { continue }
                for number in numbers {
                    #expect(!number.contains(px, py), "the tick \(number.text) sits on the curve at s = \(s)")
                }
            }
        }
    }

    @Test func continuityLabelsStayClearOfEachOtherAndTheAsymptote() {
        let continuity = Continuity(
            point: 3, pointText: "3",
            left: "4 - exp(3-x)*(x+1) - x^2/2",
            right: "(exp(x-3)-1)/(x^2-9)",
            value: -4.5, closedSide: "left"
        )
        let drawing = IllustrationTemplate.continuityIllustration(continuity, title: "f", language: "Portuguese (Portugal)")
        let elements = drawing?.elements ?? []
        #expect(!elements.isEmpty)
        let labels = elements.compactMap { element -> LabelBox? in
            guard let text = element.text, let box = TemplateBuilder.labelBox(of: element, height: 0.58) else { return nil }
            return LabelBox(text: text, minX: box.minX, maxX: box.maxX, minY: box.minY, maxY: box.maxY)
        }
        for label in labels {
            #expect(label.maxY <= 5.8, "\(label.text) is clipped at the top")
            #expect(label.minY >= 0.12, "\(label.text) is clipped at the bottom")
        }
        for pair in labels.indices {
            for other in labels.indices where other > pair {
                #expect(!labels[pair].hits(labels[other]), "\(labels[pair].text) overlaps \(labels[other].text)")
            }
        }
        let guides = elements.filter { $0.kind == .line && $0.dashed == true }
        let tick = labels.first { $0.text == "3" }
        #expect(tick != nil)
        if let tick {
            for guide in guides {
                guard let x = Double(guide.x ?? ""), let y1 = Double(guide.y ?? ""),
                      let x2 = Double(guide.x2 ?? ""), let y2 = Double(guide.y2 ?? ""),
                      abs(x - x2) < 0.02
                else { continue }
                let low = min(y1, y2), high = max(y1, y2)
                let crosses = x >= tick.minX && x <= tick.maxX && high > tick.minY && low < tick.maxY
                #expect(!crosses, "the asymptote strikes the tick 3")
            }
        }
        let limits = labels.filter { $0.text.contains("lim") }
        let dots = elements.filter { $0.kind == .point || $0.kind == .circle }
        for limit in limits {
            for dot in dots {
                guard let x = Double(dot.x ?? ""), let y = Double(dot.y ?? "") else { continue }
                #expect(!limit.contains(x, y), "\(limit.text) sits on the curve")
            }
        }
    }

    @Test func seriesLabelsClearTheFitLineAndTheAxis() {
        let template = try? JSONDecoder().decode(IllustrationTemplate.self, from: Data(#"""
        {"kind": "series", "points": [{"x": 0.10, "y": 0.47}, {"x": 0.13, "y": 0.59}, {"x": 0.18, "y": 0.77}, {"x": 0.25, "y": 1.16}, {"x": 0.31, "y": 1.40}],
         "xName": "h/1,50", "yName": "d", "yUnit": "m", "connect": false, "fit": "linear"}
        """#.utf8))
        let compiled = template?.compile(language: "Portuguese (Portugal)")
        let elements = compiled?.elements ?? []
        #expect(!elements.isEmpty)
        let name = elements.first { $0.kind == .label && $0.text == "h/1,50" }
        let axis = elements.first { element in
            guard element.kind == .arrow, let y = Double(element.y ?? ""), let y2 = Double(element.y2 ?? "") else { return false }
            return abs(y - y2) < 0.02
        }
        let axisY = Double(axis?.y ?? "") ?? 0
        let nameY = Double(name?.y ?? "") ?? 0
        #expect(nameY >= axisY + 0.5)
        let tick = elements.first { $0.kind == .label && $0.text == "0,4" }
        let vertical = elements.first { element in
            guard element.kind == .arrow, let x = Double(element.x ?? ""), let x2 = Double(element.x2 ?? "") else { return false }
            return abs(x - x2) < 0.02
        }
        let axisX = Double(vertical?.x ?? "") ?? 0
        if let tick, let box = TemplateBuilder.labelBox(of: tick) {
            #expect(tick.anchor == "trailing")
            #expect(axisX - box.maxX >= 0.4)
        } else {
            #expect(tick != nil)
        }
    }

    @Test func aMarkNamesThePointItLabelsAndNoOtherLabelNamesOne() throws {
        let template = try JSONDecoder().decode(IllustrationTemplate.self, from: Data(#"""
        {"kind": "series", "points": [{"x": 0.10, "y": 0.47}, {"x": 0.13, "y": 0.59}, {"x": 0.18, "y": 0.77}, {"x": 0.25, "y": 1.16}, {"x": 0.31, "y": 1.40, "text": "P"}],
         "xName": "h/1,50", "yName": "d", "yUnit": "m", "connect": false, "fit": "linear"}
        """#.utf8))
        let series = template.compile(language: "Portuguese (Portugal)").elements
        let continuity = try #require(IllustrationTemplate.continuityIllustration(
            Continuity(point: 3, pointText: "3", left: "4 - exp(3-x)*(x+1) - x^2/2", right: "(exp(x-3)-1)/(x^2-9)", value: -4.5, closedSide: "left"),
            title: "f", language: "Portuguese (Portugal)"
        )).elements
        for elements in [series, continuity] {
            let dots = elements.filter { $0.kind == .point || $0.kind == .circle }.compactMap { dot -> (Double, Double)? in
                guard let x = Double(dot.x ?? ""), let y = Double(dot.y ?? "") else { return nil }
                return (x, y)
            }
            for label in elements where label.kind == .label {
                let text = label.text ?? ""
                let marks = text == "P" || text.hasPrefix("lim")
                if marks {
                    let x = try #require(Double(label.x2 ?? ""), "\(text) names no point")
                    let y = try #require(Double(label.y2 ?? ""), "\(text) names no point")
                    #expect(dots.contains { abs($0.0 - x) < 1e-6 && abs($0.1 - y) < 1e-6 }, "\(text) names a point not drawn")
                } else {
                    #expect(label.x2 == nil && label.y2 == nil, "\(text) names a point it does not mark")
                }
            }
        }
        #expect(series.contains { $0.kind == .label && $0.text == "P" })
        #expect(continuity.filter { $0.kind == .label && ($0.text ?? "").hasPrefix("lim") }.count == 2)
    }
}

private struct LabelBox {
    var text: String
    var minX, maxX, minY, maxY: Double

    func hits(_ other: LabelBox) -> Bool {
        minX < other.maxX && maxX > other.minX && minY < other.maxY && maxY > other.minY
    }

    func contains(_ x: Double, _ y: Double) -> Bool {
        x >= minX && x <= maxX && y >= minY && y <= maxY
    }
}
