import Foundation
import Testing
@testable import LearnLayer

@Suite struct PremadeFigureTests {
    private func bounds(_ figure: PremadeFigure, language: String = "English") -> Bool {
        guard let scene = figure.compile(title: "t", language: language) else { return false }
        return PremadeFigure.withinBounds(scene)
    }

    @Test func functionGraphRendersInBounds() {
        let figure = PremadeFigure(
            type: "functionGraph",
            params: [
                "f": .string("x^2"),
                "xMin": .number(-2),
                "xMax": .number(2),
                "marks": .array([.object(["x": .string("0"), "text": .string("min")])]),
            ]
        )
        #expect(bounds(figure))
    }

    @Test func inclinedPlaneRendersInBounds() {
        let figure = PremadeFigure(
            type: "inclinedPlane",
            params: [
                "angle": .number(30),
                "motion": .string("down"),
                "components": .bool(true),
                "forces": .array([
                    .object(["kind": .string("weight"), "text": .string("P"), "direction": .string("vertical")]),
                ]),
            ]
        )
        #expect(bounds(figure))
    }

    @Test func simpleCircuitRendersInBounds() {
        let figure = PremadeFigure(
            type: "simpleCircuit",
            params: [
                "components": .array([
                    .object([
                        "kind": .string("resistor"), "x": .number(1), "y": .number(3),
                        "x2": .number(3), "y2": .number(3), "text": .string("R"),
                    ]),
                ]),
            ]
        )
        #expect(bounds(figure))
    }

    @Test func boxRendersInBounds() {
        let figure = PremadeFigure(
            type: "box",
            params: [
                "vertices": .array([
                    .object(["name": .string("A"), "x": .number(0), "y": .number(0), "z": .number(0)]),
                    .object(["name": .string("B"), "x": .number(1), "y": .number(0), "z": .number(0)]),
                    .object(["name": .string("C"), "x": .number(1), "y": .number(1), "z": .number(0)]),
                    .object(["name": .string("D"), "x": .number(0), "y": .number(1), "z": .number(0)]),
                    .object(["name": .string("E"), "x": .number(0), "y": .number(0), "z": .number(1)]),
                ]),
            ]
        )
        #expect(bounds(figure))
    }

    @Test func triangleRendersInBounds() {
        let figure = PremadeFigure(
            type: "triangle",
            params: [
                "vertices": .array([
                    .object(["name": .string("A"), "x": .number(1), "y": .number(1)]),
                    .object(["name": .string("B"), "x": .number(4), "y": .number(1)]),
                    .object(["name": .string("C"), "x": .number(2.5), "y": .number(4)]),
                ]),
            ]
        )
        #expect(bounds(figure))
    }

    @Test func motionGraphRendersInBounds() {
        let series = PremadeFigure(
            type: "motionGraph",
            params: [
                "points": .array([
                    .object(["t": .number(0), "v": .number(0)]),
                    .object(["t": .number(2), "v": .number(4)]),
                    .object(["t": .number(4), "v": .number(2)]),
                ]),
            ]
        )
        let formula = PremadeFigure(
            type: "motionGraph",
            params: ["v": .string("2*t"), "tMin": .number(0), "tMax": .number(5)]
        )
        #expect(bounds(series))
        #expect(bounds(formula))
    }

    @Test func vectorsRenderInBounds() {
        let figure = PremadeFigure(
            type: "vectors",
            params: [
                "vectors": .array([
                    .object(["x": .number(1), "y": .number(1), "x2": .number(4), "y2": .number(3), "text": .string("v")]),
                    .object(["x": .number(1), "y": .number(1), "x2": .number(2), "y2": .number(4), "text": .string("w")]),
                ]),
            ]
        )
        #expect(bounds(figure))
    }

    @Test func extendedPremadeTypesRenderInBounds() {
        let samples: [PremadeFigure] = [
            PremadeFigure(type: "sineCosine", params: ["amplitude": .number(2), "period": .number(6.28)]),
            PremadeFigure(type: "unitCircle", params: ["angle": .number(1.57)]),
            PremadeFigure(type: "electricField", params: [
                "charges": .array([
                    .object(["x": .number(3), "y": .number(3), "q": .number(1)]),
                    .object(["x": .number(7), "y": .number(3), "q": .number(-1)]),
                ]),
            ]),
            PremadeFigure(type: "statsChart", params: ["bins": .array([.number(2), .number(5), .number(3)])]),
            PremadeFigure(type: "equationSteps", params: [
                "steps": .array([
                    .object(["line": .string("2x + 3 = 11"), "highlight": .string("+ subtract 3")]),
                    .object(["line": .string("2x = 8")]),
                ]),
            ]),
        ]
        for figure in samples { #expect(bounds(figure)) }
    }

    @Test func unknownTypeOrBadParamsFallBack() {
        let unknown = PremadeFigure(type: "hypercube", params: [:])
        #expect(unknown.compile(title: "t", language: "English") == nil)
        let bad = PremadeFigure(type: "functionGraph", params: [:])
        #expect(bad.compile(title: "t", language: "English") == nil)
        let base = Illustration(title: "t", width: 10, height: 6, parameters: [], elements: [.init(kind: .point, x: "1", y: "1")])
        let withPremade = Illustration(
            title: "t", width: 10, height: 6, parameters: [], elements: [],
            premade: PremadeFigure(type: "vectors", params: ["vectors": .array([
                .object(["x": .number(1), "y": .number(1), "x2": .number(3), "y2": .number(2)]),
            ])])
        )
        let built = withPremade.applyingPremadeFigure(language: "English")
        #expect(!built.elements.isEmpty)
        #expect(base.applyingPremadeFigure(language: "English").elements.count == 1)
    }
}
