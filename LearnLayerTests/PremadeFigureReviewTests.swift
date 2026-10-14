import Foundation
import Testing
@testable import LearnLayer

/// Layout fixes found reviewing the premade figures: nothing may run off the 10 × 6 scene or be dropped silently.
@Suite struct PremadeFigureReviewTests {
    private let portuguese = "Portuguese (Portugal)"

    private func labels(_ scene: Illustration) -> [Illustration.Element] { scene.elements.filter { $0.kind == .label } }

    // MARK: Orbital diagram

    @Test func fSubshellHasSevenBoxesWithHundArrows() {
        #expect(PremadeFigure.orbitalBoxCount("f") == 7)
        let half = PremadeFigure.Subshell(n: 4, kind: "f", electrons: 7)
        #expect((0..<7).allSatisfy { PremadeFigure.orbitalArrows(in: half, box: $0) == "↑" })
        let full = PremadeFigure.Subshell(n: 4, kind: "f", electrons: 14)
        #expect((0..<7).allSatisfy { PremadeFigure.orbitalArrows(in: full, box: $0) == "↑↓" })
        let eight = PremadeFigure.Subshell(n: 4, kind: "f", electrons: 8)
        #expect(PremadeFigure.orbitalArrows(in: eight, box: 0) == "↑↓")
        #expect(PremadeFigure.orbitalArrows(in: eight, box: 1) == "↑")
    }

    @Test func longConfigurationWrapsInsideTheScene() throws {
        let iron = PremadeFigure.sample("orbitalDiagram", #"{"config": "1s2 2s2 2p6 3s2 3p6 4s2 3d6"}"#)
        let scene = try #require(iron.compile(title: "t", language: portuguese))
        for box in scene.elements where box.kind == .rect {
            let x = try #require(Double(box.x ?? "")), width = try #require(Double(box.w ?? ""))
            #expect(x >= 0.1 && x + width <= 9.9)
        }
        let rows = Set(scene.elements.filter { $0.kind == .rect }.compactMap { $0.y })
        #expect(rows.count >= 2)
        // 15 orbital boxes, all drawn, each with its arrows or an empty label dropped only when it has none.
        #expect(scene.elements.filter { $0.kind == .rect }.count == 15)
        #expect(PremadeFigure.withinBounds(scene, margin: 0))
    }

    @Test func subshellNameSitsUnderTheMiddleOfItsBoxes() throws {
        let layout = PremadeFigure.orbitalLayout(boxCounts: [1, 3])
        let s = layout.center(group: 0, boxes: 1)
        #expect(abs(s - (layout.boxLeft(group: 0, box: 0) + layout.boxWidth / 2)) < 1e-9)
        let p = layout.center(group: 1, boxes: 3)
        #expect(abs(p - (layout.boxLeft(group: 1, box: 1) + layout.boxWidth / 2)) < 1e-9)

        let scene = try #require(PremadeFigure.sample("orbitalDiagram", #"{"config": "1s2 2p3"}"#).compile(title: "t", language: "English"))
        let name = try #require(scene.elements.first { $0.text == "1s" }.flatMap { Double($0.x ?? "") })
        let box = try #require(scene.elements.first { $0.kind == .rect }.flatMap { Double($0.x ?? "") })
        #expect(abs(name - (box + layout.boxWidth / 2)) < 1e-9)
    }

    // MARK: Ruffini

    @Test func longRuffiniKeepsEveryNumberInsideTheScene() throws {
        let coefficients = (1...12).map { String($0 * 7 - 40) }.joined(separator: ", ")
        let figure = PremadeFigure.sample("ruffini", #"{"coefficients": [\#(coefficients)], "root": 1}"#)
        let scene = try #require(figure.compile(title: "t", language: portuguese))
        let first = try #require(labels(scene).first { $0.text == "−33" })
        #expect(first.x != nil)
        for label in labels(scene) {
            let x = try #require(Double(label.x ?? ""))
            #expect(x <= 9.5, "\(label.text ?? "") at \(x)")
        }
        // The last coefficient is on the page, not silently dropped.
        #expect(labels(scene).contains { $0.text == "44" })
    }

    @Test func ruffiniStatesTheRemainder() throws {
        let figure = PremadeFigure.sample("ruffini", #"{"coefficients": [1, -6, 11, -6], "root": 2}"#)
        let scene = try #require(figure.compile(title: "t", language: portuguese))
        let caption = try #require(labels(scene).first { ($0.text ?? "").hasPrefix("Resto") })
        #expect(caption.text == "Resto = 0: P(2) = 0")
        #expect(caption.visible != nil)
    }

    // MARK: Equation build-up

    private func equationSteps(count: Int) -> PremadeFigure {
        let steps = (0..<count).map { #"{"line": "linha \#($0)"}"# }.joined(separator: ",")
        return PremadeFigure.sample("equationSteps", #"{"steps": [\#(steps)]}"#)
    }

    @Test func tenStepsAllAppearAndNeverOverlap() throws {
        let scene = try #require(equationSteps(count: 10).compile(title: "t", language: portuguese))
        let lines = labels(scene).filter { ($0.text ?? "").hasPrefix("linha") }
        #expect(lines.count == 10)
        let ys = try lines.map { try #require(Double($0.y ?? "")) }
        for (upper, lower) in zip(ys, ys.dropFirst()) { #expect(upper - lower >= LabelBoard.labelHeight) }
        #expect((ys.min() ?? 0) - LabelBoard.labelHeight / 2 >= LabelBoard.room.minY)
        #expect((scene.stepPlayback?.stepCount ?? 0) > 5)
    }

    @Test func tooManyStepsFallBackInsteadOfLosingTheEnd() {
        #expect(equationSteps(count: 14).compile(title: "t", language: portuguese) == nil)
    }

    @Test func longLineKeepsItsNoteInsteadOfDroppingIt() throws {
        let line = String(repeating: "x+", count: 20)
        let figure = PremadeFigure.sample("equationSteps", #"{"steps": [{"line": "\#(line)", "highlight": "passo importante"}]}"#)
        let scene = try #require(figure.compile(title: "t", language: portuguese))
        let all = labels(scene).compactMap(\.text).joined(separator: "|")
        #expect(all.contains("passo importante"))
    }

    // MARK: Tangent slider

    @Test func movingTheTangentPointKeepsTheWindow() throws {
        let figure = PremadeFigure.sample("tangentLine", #"{"f": "x^2/2", "a": 1}"#)
        let moved = figure.mergingParameters(["a": 2])
        #expect(moved.numberParam("xMin") == -1)
        #expect(moved.numberParam("xMax") == 3)
        #expect(moved.numberParam("a") == 2)
        // A window the model gave is kept as it was.
        let fixed = PremadeFigure.sample("tangentLine", #"{"f": "x^2/2", "a": 1, "xMin": -4, "xMax": 5}"#).mergingParameters(["a": 2])
        #expect(fixed.numberParam("xMin") == -4)
        #expect(fixed.numberParam("xMax") == 5)
        // The extremes of the slider still compile.
        for a in [-0.95, 2.95] {
            #expect(figure.mergingParameters(["a": a]).compile(title: "t", language: portuguese) != nil)
        }
    }

    @Test func tangentPointLabelKeepsClearOfAxisTickNumbers() throws {
        for json in [#"{"f": "x^2/2", "a": 1}"#, #"{"f": "x^2/2", "a": 1, "xMin": -1, "xMax": 3}"#] {
            let scene = try #require(PremadeFigure.sample("tangentLine", json).compile(title: "t", language: "English"))
            let point = try #require(labels(scene).first { $0.text == "P" })
            let pointBox = LabelBoard.box("P", x: try #require(Double(point.x ?? "")), y: try #require(Double(point.y ?? "")),
                                          anchor: point.anchor ?? "leading")
            let ticks = labels(scene).filter { $0.color == "muted" && $0.text != "P" && $0.anchor != nil }
            #expect(!ticks.isEmpty)
            for tick in ticks {
                let box = LabelBoard.box(tick.text ?? "", x: try #require(Double(tick.x ?? "")), y: try #require(Double(tick.y ?? "")),
                                         anchor: tick.anchor ?? "leading")
                let apart = LabelBoard.Box(minX: box.minX - 0.1, maxX: box.maxX + 0.1, minY: box.minY - 0.1, maxY: box.maxY + 0.1)
                #expect(!pointBox.overlaps(apart), "P crowds tick “\(tick.text ?? "")” in \(json)")
            }
        }
    }

    // MARK: Integral area

    @Test func integralStripsTouchAndCoverTheCurveSpan() throws {
        let figure = PremadeFigure.sample("integralArea", #"{"f": "x^2", "a": 0, "b": 2}"#)
        let scene = try #require(figure.compile(title: "t", language: "English"))
        let strips = try scene.elements.filter { $0.kind == .rect }.map {
            (x: try #require(Double($0.x ?? "")), w: try #require(Double($0.w ?? "")), h: try #require(Double($0.h ?? "")))
        }
        #expect(strips.count >= 30)
        for (strip, next) in zip(strips, strips.dropFirst()) {
            #expect(strip.w > 0 && strip.h > 0)
            #expect(abs(strip.x + strip.w - next.x) < 1e-6)
        }
        // The strips are as wide as the plotted interval, whatever the window's scale.
        let span = (strips.last.map { $0.x + $0.w } ?? 0) - (strips.first?.x ?? 0)
        #expect(span > 2)
        #expect(PremadeFigure.withinBounds(scene, margin: 0))
    }

    @Test func integralBelowTheAxisHangsBelowIt() throws {
        let figure = PremadeFigure.sample("integralArea", #"{"f": "sin(x)", "a": 0, "b": 6.2}"#)
        let scene = try #require(figure.compile(title: "t", language: "English"))
        let heights = scene.elements.filter { $0.kind == .rect }.compactMap { Double($0.h ?? "") }
        #expect(heights.contains { $0 > 0 })
        #expect(heights.contains { $0 < 0 })
    }
    @Test func integralEndpointLabelsStayOffTheCurve() throws {
        for json in [#"{"f": "x^2", "a": 0, "b": 2}"#] {
            let scene = try #require(PremadeFigure.sample("integralArea", json).compile(title: "t", language: "English"))
            let compiled = CompiledIllustration(scene)
            let curve = try #require(scene.elements.first { $0.kind == .curve && $0.color == "white" })
            let from = try #require(compiled.value(curve.from, ["revealed": 1, "t": 0]))
            let to = try #require(compiled.value(curve.to, ["revealed": 1, "t": 0]))
            let samples: [(Double, Double)] = (0...400).compactMap { step in
                let values = ["s": from + (to - from) * Double(step) / 400, "revealed": 1, "t": 0]
                guard let x = compiled.value(curve.curveX, values), let y = compiled.value(curve.curveY, values),
                      x.isFinite, y.isFinite else { return nil }
                return (x, y)
            }
            let endpoints = labels(scene).filter { ($0.text ?? "").hasPrefix("a (") || ($0.text ?? "").hasPrefix("b (") }
            #expect(!endpoints.isEmpty)
            for label in endpoints {
                let box = try #require(TemplateBuilder.labelBox(of: label))
                let hit = samples.first { $0.0 > box.minX - 0.03 && $0.0 < box.maxX + 0.03 && $0.1 > box.minY - 0.03 && $0.1 < box.maxY + 0.03 }
                #expect(hit == nil, "“\(label.text ?? "")” touches the curve at \(String(describing: hit)) in \(json)")
            }
        }
    }
}
