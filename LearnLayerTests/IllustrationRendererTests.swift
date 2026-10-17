//
//  IllustrationRendererTests.swift
//  LearnLayerTests
//

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import LearnLayer

/// The stage check's template graphs drawn by the renderer itself, at the
/// size of a small window and of a large one: every label it places lies
/// inside the picture and covers no other label, no dot and no line,
/// arrowheads included.
@Suite @MainActor struct IllustrationRendererTests {
    private static let sizes = [CGSize(width: 170, height: 102), CGSize(width: 400, height: 240)]

    private func drawn(_ scene: Illustration, size: CGSize) -> IllustrationRenderer.LabelRoom {
        renderer(drawing: scene, size: size).room
    }

    private func renderer(drawing scene: Illustration, size: CGSize) -> IllustrationRenderer {
        rendered(scene, size: size).renderer
    }

    private func rendered(_ scene: Illustration, size: CGSize) -> (renderer: IllustrationRenderer, image: CGImage?) {
        let compiled = CompiledIllustration(scene)
        var values = ["t": 0.0, "revealed": 1.0, "step": 1000.0]
        for parameter in scene.parameters ?? [] { values[parameter.name] = parameter.value }
        let renderer = IllustrationRenderer(compiled: compiled, values: values, size: size, time: 0)
        let view = Canvas { context, _ in renderer.draw(in: &context) }
            .frame(width: size.width, height: size.height)
        let image = ImageRenderer(content: view).cgImage
        return (renderer, image)
    }

    private func expectClear(_ scene: Illustration, _ name: String) {
        for size in Self.sizes {
            let room = drawn(scene, size: size)
            let placer = room.placer
            #expect(!placer.labels.isEmpty, "\(name) at \(size.width): nothing drawn")
            for (index, box) in placer.labels.enumerated() {
                let context = "\(name) at \(Int(size.width)): label \(index) \(box)"
                #expect(box.minX >= placer.bounds.minX - 1e-6 && box.maxX <= placer.bounds.maxX + 1e-6, "\(context) is cut at a side")
                #expect(box.minY >= placer.bounds.minY - 1e-6 && box.maxY <= placer.bounds.maxY + 1e-6, "\(context) is cut at the top or bottom")
                var others = placer
                others.labels.remove(at: index)
                others.padding = 0
                #expect(others.cost(of: box) == 0, "\(context) covers something (cost \(others.cost(of: box)))")
            }
        }
    }

    @Test func theBolzanoGraphIsDrawnClear() throws {
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(Self.bolzano.utf8))
        let question = "2.3. Mostre que existe, pelo menos, um ponto do gráfico da função f, de abcissa pertencente ao intervalo ]−1, 0[, cuja ordenada é simétrica da abcissa."
        let scene = try #require(FunctionGraph.illustration(
            question: question, part: solution.parts[0], model: nil, language: "Portuguese (Portugal)"
        ))
        expectClear(scene, "2.3")
        expectMarksBesideTheirPoints(scene, "2.3")
    }

    @Test func theFittedSeriesIsDrawnClear() throws {
        let template = try JSONDecoder().decode(IllustrationTemplate.self, from: Data(Self.fit.utf8))
        let built = template.compile(language: "Portuguese (Portugal)")
        expectClear(Illustration(title: "d", width: 10, height: 6, parameters: built.parameters, elements: built.elements), "8.1")
    }

    /// The fit's equation names no point, so no data point draws it away
    /// from the line it is written beside.
    @Test func theFitEquationStaysBesideItsLine() throws {
        let template = try JSONDecoder().decode(IllustrationTemplate.self, from: Data(Self.fit.utf8))
        let built = template.compile(language: "Portuguese (Portugal)")
        let scene = Illustration(title: "d", width: 10, height: 6, parameters: built.parameters, elements: built.elements)
        let line = try #require(built.elements.first { $0.kind == .line && $0.dashed == true })
        let fromX = try #require(Double(line.x ?? "")), fromY = try #require(Double(line.y ?? ""))
        let toX = try #require(Double(line.x2 ?? "")), toY = try #require(Double(line.y2 ?? ""))
        for size in Self.sizes {
            let drawing = renderer(drawing: scene, size: size)
            let a = drawing.point(fromX, fromY), b = drawing.point(toX, toY)
            let equation = try #require(drawing.room.placer.labels.max { $0.width < $1.width })
            let gap = (0...100).map { step -> Double in
                let t = CGFloat(step) / 100
                return equation.distance(to: (x: Double(a.x + (b.x - a.x) * t), y: Double(a.y + (b.y - a.y) * t)))
            }.min() ?? .infinity
            #expect(gap <= equation.height * 1.5, "8.1 at \(Int(size.width)): the equation is \(gap) from its line")
        }
    }

    @Test func theContinuityGraphIsDrawnClear() throws {
        let continuity = Continuity(
            point: 3, pointText: "3",
            left: "4 - exp(3-x)*(x+1) - x^2/2",
            right: "(exp(x-3)-1)/(x^2-9)",
            value: -4.5, closedSide: "left"
        )
        let scene = try #require(IllustrationTemplate.continuityIllustration(continuity, title: "f", language: "Portuguese (Portugal)"))
        expectClear(scene, "2.1")
        expectMarksBesideTheirPoints(scene, "2.1")
    }

    /// The right limit's open end reads as open in a small picture too: its
    /// middle is empty, though the branch ends in it and the axis runs by it.
    @Test func anOpenEndIsHollowAtEverySize() throws {
        let continuity = Continuity(
            point: 3, pointText: "3",
            left: "4 - exp(3-x)*(x+1) - x^2/2",
            right: "(exp(x-3)-1)/(x^2-9)",
            value: -4.5, closedSide: "left"
        )
        let scene = try #require(IllustrationTemplate.continuityIllustration(continuity, title: "f", language: "Portuguese (Portugal)"))
        let end = try #require(scene.elements.first { $0.kind == .circle })
        let x = try #require(Double(end.x ?? "")), y = try #require(Double(end.y ?? ""))
        for size in Self.sizes {
            let drawing = rendered(scene, size: size)
            let image = try #require(drawing.image)
            let bitmap = NSBitmapImageRep(cgImage: image)
            let pixels = Double(bitmap.pixelsWide) / Double(size.width)
            func alpha(_ point: CGPoint) -> Double {
                Double(bitmap.colorAt(x: Int(point.x * pixels), y: Int(point.y * pixels))?.alphaComponent ?? 0)
            }
            let centre = drawing.renderer.point(x, y)
            #expect(alpha(centre) < 0.1, "2.1 at \(Int(size.width)): the open end is filled (alpha \(alpha(centre)))")
            let scale = drawing.renderer.point(x + 1, y).x - centre.x
            let radius = max(CGFloat(Double(end.r ?? "") ?? 0) * scale, 3.2)
            let rim = (0..<16).map { step -> Double in
                let angle = CGFloat(step) * .pi / 8
                return alpha(CGPoint(x: centre.x + radius * cos(angle), y: centre.y + radius * sin(angle)))
            }
            #expect(rim.filter { $0 > 0.5 }.count >= 12, "2.1 at \(Int(size.width)): the open end has no outline (\(rim))")
        }
    }

    /// The two marks (the widest labels) each beside a point of its own,
    /// whichever way they had to go round it: an open end is a point too.
    private func expectMarksBesideTheirPoints(_ scene: Illustration, _ name: String) {
        for size in Self.sizes {
            let placer = drawn(scene, size: size).placer
            func distance(_ mark: LabelPlacer.Rect, _ dot: Int) -> Double {
                mark.distance(to: (x: placer.dots[dot].midX, y: placer.dots[dot].midY))
            }
            let marks = Array(placer.labels.sorted { $0.width > $1.width }.prefix(2))
            let owners = marks.compactMap { mark in placer.dots.indices.min { distance(mark, $0) < distance(mark, $1) } }
            #expect(owners.count == 2 && Set(owners).count == 2, "\(name) at \(Int(size.width)): both marks sit by one point")
            for (mark, owner) in zip(marks, owners) {
                #expect(distance(mark, owner) <= 16, "\(name) at \(Int(size.width)): a mark is \(distance(mark, owner)) from its point")
            }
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
