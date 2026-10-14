import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct LabelPlacerTests {
    private typealias Rect = LabelPlacer.Rect
    private let picture = Rect(minX: 0, minY: 0, maxX: 10, maxY: 6)

    @Test func theNearestClearSpotIsAboveRight() {
        var placer = LabelPlacer(bounds: picture)
        let box = placer.place(LabelPlacer.beside((x: 5, y: 3), width: 1, height: 0.5, gap: 0.2, step: 0.2, reach: 2, yUp: true))
        let corner = 0.2 * cos(Double.pi / 4)
        #expect(abs(box.minX - (5 + corner)) < 1e-9)
        #expect(abs(box.minY - (3 + corner)) < 1e-9)
        #expect(placer.labels == [box])
    }

    @Test func aboveIsUpInViewPoints() {
        var placer = LabelPlacer(bounds: picture)
        let box = placer.place(LabelPlacer.beside((x: 5, y: 3), width: 1, height: 0.5, gap: 0.2, step: 0.2, reach: 2, yUp: false))
        #expect(box.maxY < 3)
        #expect(box.minX > 5)
    }

    @Test func aLabelOrADotPushesTheNextLabelToAnotherSide() {
        var placer = LabelPlacer(bounds: picture, padding: 0.04)
        let candidates = LabelPlacer.beside((x: 5, y: 3), width: 1, height: 0.5, gap: 0.2, step: 0.2, reach: 2, yUp: true)
        let first = placer.place(candidates)
        placer.dots = [Rect(centreX: 4.4, centreY: 3.4, width: 0.2, height: 0.2)]
        let second = placer.place(candidates)
        #expect(!second.intersects(first.padded(0.04)))
        #expect(!second.intersects(placer.dots[0]))
        #expect(second.maxY <= 3, "above left holds a dot, so it goes below")
    }

    @Test func aLabelSidesWithAStrokeWhenThereIsRoom() {
        var placer = LabelPlacer(bounds: picture, padding: 0.04)
        placer.addStroke([(x: 0, y: 3.4), (x: 10, y: 3.4)])
        let before = placer
        let box = placer.place(LabelPlacer.beside((x: 5, y: 3), width: 1, height: 0.5, gap: 0.2, step: 0.2, reach: 2, yUp: true))
        #expect(before.cost(of: box) == 0)
        #expect(box.maxY < 3.4)
    }

    @Test func withNoClearSpotTheLeastCoveredWins() {
        var placer = LabelPlacer(bounds: picture)
        placer.labels = [Rect(minX: 0, minY: 0, maxX: 1, maxY: 1)]
        placer.addStroke([(x: 4.5, y: 0), (x: 4.5, y: 6)])
        let onLabel = Rect(minX: 0.5, minY: 0.5, maxX: 1.5, maxY: 1)
        let onStroke = Rect(minX: 4, minY: 2, maxX: 5, maxY: 2.5)
        let alsoOnStroke = Rect(minX: 4.2, minY: 3, maxX: 5.2, maxY: 3.5)
        #expect(placer.place([onLabel, onStroke, alsoOnStroke]) == onStroke)
    }

    @Test func aLabelStaysInsideThePicture() {
        var placer = LabelPlacer(bounds: picture)
        let box = placer.place(LabelPlacer.beside((x: 9.9, y: 5.9), width: 2, height: 0.5, gap: 0.2, step: 0.2, reach: 2, yUp: true))
        #expect(box.minX >= picture.minX && box.maxX <= picture.maxX)
        #expect(box.minY >= picture.minY && box.maxY <= picture.maxY)
        let wide = Rect(minX: -3, minY: 1, maxX: 13, maxY: 2).kept(inside: picture)
        #expect(wide.minX == picture.minX, "wider than the picture, it starts at its left edge")
    }

    @Test func aPreferredSideComesFirst() {
        let left = LabelPlacer.beside((x: 5, y: 3), width: 1, height: 0.5, gap: 0.2, step: 0.2, reach: 2, towards: 180, yUp: true)
        #expect(abs(left[0].maxX - 4.8) < 1e-9)
        #expect(abs(left[0].midY - 3) < 1e-9)
        let right = LabelPlacer.beside((x: 5, y: 3), width: 1, height: 0.5, gap: 0.2, step: 0.2, reach: 2, towards: 0, yUp: true)
        #expect(abs(right[0].minX - 5.2) < 1e-9)
    }

    @Test func aPointsNameStaysNearerItsOwnDotThanAnyOther() {
        var placer = LabelPlacer(bounds: picture)
        let own = (x: 5.0, y: 3.0)
        // Just above the first spot, where a name would read as this dot's.
        placer.dots = [Rect(centreX: 5.9, centreY: 3.7, width: 0.2, height: 0.2)]
        let candidates = LabelPlacer.beside(own, width: 1.2, height: 0.4, gap: 0.2, step: 0.2, reach: 2, yUp: true)
        let box = placer.place(candidates, for: own)
        #expect(box.maxX < 5, "it goes to the free side")
        #expect(box.distance(to: (x: 5.9, y: 3.7)) > box.distance(to: own))
    }

    @Test func aNameCrossesAFaintLineRatherThanStrayButNeverAStroke() {
        let own = (x: 5.0, y: 3.0)
        let near = Rect(minX: 5.2, minY: 2.8, maxX: 5.6, maxY: 3.2)
        let far = Rect(minX: 7, minY: 2.8, maxX: 7.4, maxY: 3.2)
        var faint = LabelPlacer(bounds: picture)
        faint.faintStrokes = [((x: 5.4, y: 0), (x: 5.4, y: 6))]
        #expect(faint.place([near, far], for: own) == near)
        var solid = LabelPlacer(bounds: picture)
        solid.strokes = [((x: 5.4, y: 0), (x: 5.4, y: 6))]
        #expect(solid.place([near, far], for: own) == far)
    }

    @Test func aSegmentCrossesABoxOnlyWhereItPassesThrough() {
        let box = Rect(minX: 1, minY: 1, maxX: 2, maxY: 2)
        #expect(abs((box.entry((0, 1.5), (3, 1.5)) ?? 0) - 1.0 / 3) < 1e-9)
        #expect(box.crosses((0, 0), (3, 3)))
        #expect(box.crosses((1.5, 1.5), (5, 5)), "an end inside")
        #expect(!box.crosses((0, 2.5), (3, 2.5)))
        #expect(!box.crosses((0, 1.2), (0.9, 5)), "near a corner, outside")
    }

    @Test func aPinnedLabelStaysWhereWrittenUnlessThatSpotTouchesSomething() {
        let written = Rect(minX: 2, minY: 2, maxX: 3, maxY: 2.5)
        var clear = LabelPlacer(bounds: picture)
        #expect(clear.nudge(written, step: 0.1, reach: 0.5) == written)
        #expect(clear.labels == [written])
        var struck = LabelPlacer(bounds: picture)
        struck.strokes = [((x: 2.95, y: 0), (x: 2.95, y: 6))]
        let before = struck
        let moved = struck.nudge(written, step: 0.1, reach: 0.5)
        #expect(before.cost(of: moved) == 0)
        #expect(moved.maxX < 2.95, "it steps off the line, to the near side")
        #expect(hypot(moved.midX - written.midX, moved.midY - written.midY) <= 0.1 + 1e-9, "one step away")
        var blocked = LabelPlacer(bounds: picture)
        blocked.strokes = [((x: 2.5, y: 0), (x: 2.5, y: 6))]
        #expect(blocked.nudge(written, step: 0.1, reach: 0.3) == written, "too far to clear: it stays where written")
    }

    @Test func aLongLabelBreaksBeforeItsCoordinatesOrNearItsMiddle() {
        func lines(_ text: String) -> [String]? { LabelPlacer.twoLines(text).map { [$0.0, $0.1] } }
        #expect(lines("g(0) = 4−e³ < 0 (0; −16,1)") == ["g(0) = 4−e³ < 0", "(0; −16,1)"])
        #expect(lines("g(−1) = 5/2 > 0 (−1; 2,5)") == ["g(−1) = 5/2 > 0", "(−1; 2,5)"])
        #expect(lines("lim x→3⁺ = 1/6") == ["lim x→3⁺", "= 1/6"])
        #expect(lines("mínimo") == nil)
    }

    @Test func aPictureFitsItsLabelsUntouchedWhenTheyFit() {
        let canvas = Rect(minX: 0, minY: 0, maxX: 100, maxY: 60)
        let inside = [(point: (x: 30.0, y: 30.0), box: Rect(minX: 20, minY: 25, maxX: 28, maxY: 35))]
        let fit = LabelPlacer.fit(inside, picture: canvas, canvas: canvas, bounds: canvas.padded(-4))
        #expect(fit == .identity)
    }

    /// A tick's number left of an axis near the edge, drawn larger than the
    /// picture's proportion: the picture shrinks just enough and moves right.
    @Test func aPictureShrinksJustEnoughForALabelThatSpillsOverItsEdge() {
        let canvas = Rect(minX: 0, minY: 0, maxX: 100, maxY: 60)
        let bounds = canvas.padded(-4)
        let tick = (point: (x: 10.0, y: 30.0), box: Rect(minX: -2, minY: 26, maxX: 8, maxY: 34))
        let fit = LabelPlacer.fit([tick], picture: canvas, canvas: canvas, bounds: bounds)
        #expect(abs(fit.scale - 14.0 / 15) < 1e-6)
        let centre = (x: canvas.midX, y: canvas.midY)
        let moved = fit.apply(tick.point, centre: centre)
        #expect(abs(moved.x - 12 - bounds.minX) < 1e-6, "its number ends at the margin, its gap to the axis kept")
        let left = fit.apply((x: 0, y: 0), centre: centre), right = fit.apply((x: 100, y: 60), centre: centre)
        #expect(left.x >= -1e-6 && right.x <= 100 + 1e-6 && left.y >= -1e-6 && right.y <= 60 + 1e-6, "the picture stays in view")
    }

    // MARK: The template scenes of the stage check

    @Test func revealedMarksNeverOverlapTickNumberRects() throws {
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(Self.bolzano.utf8))
        let question = "2.3. Mostre que existe, pelo menos, um ponto do gráfico da função f, de abcissa pertencente ao intervalo ]−1, 0[, cuja ordenada é simétrica da abcissa."
        let scene = try #require(FunctionGraph.illustration(
            question: question, part: solution.parts[0], model: nil, language: "Portuguese (Portugal)"
        ))
        let ticks = scene.elements.filter { $0.kind == .label && $0.color == "muted" && $0.anchor != nil }
        let marks = scene.elements.filter { $0.kind == .label && $0.visible == "revealed" }
        for mark in marks {
            guard let markBox = TemplateBuilder.labelBox(of: mark) else { continue }
            let rect = LabelPlacer.Rect(minX: markBox.minX, minY: markBox.minY, maxX: markBox.maxX, maxY: markBox.maxY)
            for tick in ticks {
                guard let tickBox = TemplateBuilder.labelBox(of: tick) else { continue }
                let other = LabelPlacer.Rect(minX: tickBox.minX, minY: tickBox.minY, maxX: tickBox.maxX, maxY: tickBox.maxY)
                #expect(!rect.intersects(other.padded(0.02)), "\(mark.text ?? "") overlaps tick \(tick.text ?? "")")
            }
        }
    }

    @Test func eachBolzanoMarkSitsBesideItsPointClearOfEverything() throws {
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(Self.bolzano.utf8))
        let question = "2.3. Mostre que existe, pelo menos, um ponto do gráfico da função f, de abcissa pertencente ao intervalo ]−1, 0[, cuja ordenada é simétrica da abcissa."
        let scene = try #require(FunctionGraph.illustration(
            question: question, part: solution.parts[0], model: nil, language: "Portuguese (Portugal)"
        ))
        let marks = Self.labels(scene.elements).filter { $0.element.visible == "revealed" }
        #expect(marks.count == 2)
        #expect(marks.contains { $0.text.contains("5/2") })
        #expect(marks.contains { $0.text.contains("4−e³") })
        for mark in marks {
            #expect(!mark.text.contains("^"), "\(mark.text) shows TeX")
            let nearest = Self.dots(scene.elements).map { mark.box.distance(to: $0) }.min() ?? .infinity
            #expect(nearest <= 0.6, "\(mark.text) is \(nearest) from its point")
        }
        Self.expectClear(scene, placed: marks)
    }

    @Test func theFitEquationSitsBesideItsLineClearOfTheAxisNames() throws {
        let template = try JSONDecoder().decode(IllustrationTemplate.self, from: Data(Self.fit.utf8))
        let built = template.compile(language: "Portuguese (Portugal)")
        let scene = Illustration(title: "d", width: 10, height: 6, parameters: built.parameters, elements: built.elements)
        let labels = Self.labels(scene.elements)
        let equation = try #require(labels.first { $0.text.hasPrefix("d = ") })
        #expect(equation.text.contains("4,53 · h/1,50"))
        let fit = try #require(scene.elements.first { $0.kind == .line && $0.color == "accent" && $0.dashed == true })
        let ends = try #require(Self.ends(of: fit))
        #expect(equation.box.distance(to: ends.0, ends.1) <= 0.6, "the equation is far from its line")
        Self.expectClear(scene, placed: [equation])
    }

    @Test func eachLimitSitsBesideItsEndClearOfEverything() throws {
        let continuity = Continuity(
            point: 3, pointText: "3",
            left: "4 - exp(3-x)*(x+1) - x^2/2",
            right: "(exp(x-3)-1)/(x^2-9)",
            value: -4.5, closedSide: "left"
        )
        let scene = try #require(IllustrationTemplate.continuityIllustration(continuity, title: "f", language: "Portuguese (Portugal)"))
        let limits = Self.labels(scene.elements).filter { $0.text.contains("lim") }
        #expect(limits.count == 2)
        let ends = scene.elements.filter { $0.kind == .point || $0.kind == .circle }
        for limit in limits {
            // Each end is drawn in its limit's colour.
            let own = ends.filter { $0.color == limit.element.color }.compactMap { end -> (Double, Double)? in
                guard let x = Double(end.x ?? ""), let y = Double(end.y ?? "") else { return nil }
                return (x, y)
            }
            let nearest = own.map { limit.box.distance(to: $0) }.min() ?? .infinity
            #expect(nearest <= 0.6, "\(limit.text) is \(nearest) from its end")
        }
        Self.expectClear(scene, placed: limits)
    }

    // MARK: Helpers

    private struct Placed {
        var text: String
        var box: LabelPlacer.Rect
        var element: Illustration.Element
    }

    /// Every label with the box the templates give it.
    private static func labels(_ elements: [Illustration.Element]) -> [Placed] {
        elements.compactMap { element in
            guard let text = element.text, let box = TemplateBuilder.labelBox(of: element) else { return nil }
            return Placed(text: text, box: .init(minX: box.minX, minY: box.minY, maxX: box.maxX, maxY: box.maxY), element: element)
        }
    }

    private static func dots(_ elements: [Illustration.Element]) -> [(Double, Double)] {
        elements.compactMap { element in
            guard element.kind == .point || element.kind == .circle,
                  let x = Double(element.x ?? ""), let y = Double(element.y ?? "") else { return nil }
            return (x, y)
        }
    }

    private static func ends(of element: Illustration.Element) -> ((Double, Double), (Double, Double))? {
        guard let x = Double(element.x ?? ""), let y = Double(element.y ?? ""),
              let x2 = Double(element.x2 ?? ""), let y2 = Double(element.y2 ?? "") else { return nil }
        return ((x, y), (x2, y2))
    }

    /// The lines, arrows and sampled curves of a scene, as segments.
    private static func strokes(_ scene: Illustration) -> [((Double, Double), (Double, Double))] {
        let compiled = CompiledIllustration(scene)
        var values = ["revealed": 1.0, "step": 100.0, "t": 0.0]
        for parameter in scene.parameters ?? [] { values[parameter.name] = parameter.value }
        var segments: [((Double, Double), (Double, Double))] = []
        for element in scene.elements {
            switch element.kind {
            case .line, .arrow:
                if let ends = ends(of: element) { segments.append(ends) }
            case .curve:
                guard let from = compiled.value(element.from, values), let to = compiled.value(element.to, values) else { continue }
                var previous: (Double, Double)?
                for index in 0...200 {
                    var local = values
                    local["s"] = from + (to - from) * Double(index) / 200
                    guard let x = compiled.value(element.curveX, local), let y = compiled.value(element.curveY, local),
                          x.isFinite, y.isFinite, y >= -0.5, y <= 6.5 else { previous = nil; continue }
                    if let previous { segments.append((previous, (x, y))) }
                    previous = (x, y)
                }
            default:
                break
            }
        }
        return segments
    }

    /// The placed labels lie inside the picture, cover no other label, no
    /// dot and no stroke.
    private static func expectClear(_ scene: Illustration, placed: [Placed]) {
        let all = labels(scene.elements)
        let segments = strokes(scene)
        for label in placed {
            let bounds = TemplateBuilder.labelBounds
            #expect(label.box.minX >= bounds.minX - 1e-6 && label.box.maxX <= bounds.maxX + 1e-6, "\(label.text) is cut at a side")
            #expect(label.box.minY >= bounds.minY - 1e-6 && label.box.maxY <= bounds.maxY + 1e-6, "\(label.text) is cut at the top or bottom")
            for other in all where other.text != label.text {
                #expect(!label.box.intersects(other.box), "\(label.text) overlaps \(other.text)")
            }
            for dot in dots(scene.elements) {
                #expect(!label.box.intersects(Rect(centreX: dot.0, centreY: dot.1, width: 0.2, height: 0.2)), "\(label.text) covers a point")
            }
            let crossed = segments.filter { label.box.crosses($0.0, $0.1) }.count
            #expect(crossed == 0, "\(label.text) is struck by \(crossed) strokes")
        }
    }

    private static let bolzano = #"""
    {"subject": "Matemática A", "drawing": false, "needsFigure": false, "checks": [], "parts": [{
      "label": "2.3", "topic": "Teorema de Bolzano", "asks": "Mostrar que existe um ponto do gráfico de f, com abcissa em ]−1, 0[, cuja ordenada é simétrica da abcissa.",
      "hint": "Escreva a condição como um zero de uma função.", "steps": [], "uses": [],
      "answer": {"text": "Pelo teorema de Bolzano, g(x) = f(x) + x tem um zero em ]−1, 0[, logo f(x) = −x para algum x desse intervalo.", "expression": null},
      "answerLatex": "\\exists\\, c\\in\\,]-1,0[:\\ f(c)=-c",
      "cards": [
        {"title": "A condição", "note": "A ordenada ser simétrica da abcissa significa f(x) = −x. Define-se g(x) = f(x) + x e procura-se um zero de g em ]−1, 0[.", "latex": "g(x)=4-e^{3-x}(x+1)-\\frac{x^2}{2}+x"},
        {"title": "Continuidade", "note": "g é contínua em [−1, 0], por ser a soma de funções contínuas.", "latex": "g(-1)=\\frac{5}{2}>0"},
        {"title": "Sinal em 0", "note": "Usa-se e³ > 4 (e³ ≈ 20,09), pois e > 2.", "latex": "g(0)=4-e^{3}<0"},
        {"title": "Conclusão", "note": "Como g(0) < 0 < g(−1), o teorema de Bolzano garante um zero de g em ]−1, 0[.", "latex": "g(c)=0"}
      ]}]}
    """#

    private static let fit = #"""
    {"kind": "series", "points": [{"x": 0.10, "y": 0.47}, {"x": 0.13, "y": 0.59}, {"x": 0.18, "y": 0.77}, {"x": 0.25, "y": 1.16}, {"x": 0.31, "y": 1.40}],
     "xName": "h/1,50", "yName": "d", "yUnit": "m", "connect": false, "fit": "linear"}
    """#
}

@MainActor
private extension LabelPlacer.Rect {
    /// How far the box is from a segment, by its samples.
    func distance(to a: (Double, Double), _ b: (Double, Double)) -> Double {
        (0...100).map { index in
            let t = Double(index) / 100
            return distance(to: (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t))
        }.min() ?? .infinity
    }
}
