import Foundation
import Testing
@testable import LearnLayer

/// Analytic geometry in 3D: the app's own meeting point and plane cut, and the parts a step of
/// the written solution names (read by the app, not scripted).
@Suite
struct Space3DTests {
    /// A pyramid [ABCDV] (D at the origin), the plane ABV: 3x + z = 6, the line through C along its normal.
    static let json = #"""
    {"points": [{"name": "A", "x": 2, "y": 0, "z": 0}, {"name": "B", "x": 2, "y": 2, "z": 0}, {"name": "C", "x": 0, "y": 2, "z": 0},
                {"name": "D", "x": 0, "y": 0, "z": 0}, {"name": "V", "x": 1, "y": 1, "z": 3}],
     "edges": ["AB", "BC", "CD", "DA", "VA", "VB", "VC", "VD"],
     "line": {"name": "r", "point": [0, 2, 0], "direction": [3, 0, 1], "through": ["C"], "step": null},
     "plane": {"name": "α", "normal": [3, 0, 1], "point": [2, 0, 0], "through": ["A", "B", "V"], "step": null}}
    """#

    private func model() throws -> Space3DScene {
        let figure = try JSONDecoder().decode(SpaceFigure.self, from: Data(Self.json.utf8))
        return try #require(Space3DScene(figure))
    }

    @Test func theLineMeetsThePlaneWhereTheAppWorksItOut() throws {
        let meet = try #require(try model().intersection)
        #expect(abs(meet.x - 1.8) < 1e-9 && abs(meet.y - 2) < 1e-9 && abs(meet.z - 0.6) < 1e-9)
        #expect(abs(3 * meet.x + meet.z - 6) < 1e-9)
    }

    @Test func thePlaneIsCutToTheBoxAndTheLineAcrossIt() throws {
        let m = try model()
        let polygon = try #require(m.planePolygon())
        #expect(polygon.count >= 3 && polygon.count <= 6)
        #expect(polygon.allSatisfy { abs(3 * $0.x + $0.z - 6) < 1e-6 })
        let (a, b) = try #require(m.lineSegment())
        #expect((b - a).cross(Vector3(3, 0, 1)).length < 1e-6)
    }

    @Test func eachStepLightsWhatItNames() throws {
        let m = try model()
        func plan(_ formula: String, _ words: String = "") -> Set<String> {
            Set((Figure3DSteps.spaceParts(formula: formula, words: words, in: m) ?? "").split(separator: ",").map(String.init))
        }
        #expect(plan(#"\vec{n} = \overrightarrow{AB} \times \overrightarrow{AV} = (6, 0, 2)"#, "Vetor normal ao plano ABV")
                == ["AB", "VA", "normal", "plane"])
        #expect(plan(#"3x + z - 6 = 0"#, "Equação do plano") == ["plane"])
        #expect(plan(#"(x, y, z) = (0, 2, 0) + k(3, 0, 1)"#, "Reta r que passa em C") == ["line"])
        #expect(plan(#"3(3k) + k = 6 \Rightarrow k = 0{,}6"#, "Interseção da reta com o plano") == ["line", "plane", "intersection"])
        #expect(plan(#"V(1, 1, 3)"#, "A altura da pirâmide") == ["V"])
        #expect(Figure3DSteps.spaceParts(formula: "2 + 2 = 4", words: "Conta", in: m) == nil)
    }

    @Test func theSpaceFigureTravelsAsAPremade() throws {
        // Premade params carry no nulls.
        let json = Self.json.replacingOccurrences(of: #", "step": null"#, with: "")
        let params = try JSONDecoder().decode([String: PremadeFigure.PremadeValue].self, from: Data(json.utf8))
        let spec = try #require(Figure3DSpec(premade: PremadeFigure(type: Figure3DSpec.spaceType, params: params)))
        guard case .space = spec.shape else { Issue.record("not a space figure"); return }
        #expect(spec.lessonDescription.contains("intersection"))
    }

    @Test func aSolidsEdgesComeFromItsName() throws {
        var figure = try JSONDecoder().decode(SpaceFigure.self, from: Data(Self.json.utf8))
        figure.edges = nil
        let pyramid = figure.inferringEdges(statement: "Considere a pirâmide quadrangular [ABCDV], com A(2, 0, 0)")
        #expect(pyramid.edges == ["AB", "BC", "CD", "DA", "VA", "VB", "VC", "VD"])
        let corners = [("A", 2.0, 0.0, 0.0), ("B", 2, 2, 0), ("C", 0, 2, 0), ("D", 0, 0, 0), ("E", 2, 0, 2), ("F", 2, 2, 2), ("G", 0, 2, 2), ("H", 0, 0, 2)]
        let cube = SpaceFigure(points: corners.map { .init(name: $0.0, x: $0.1, y: $0.2, z: $0.3) }, edges: nil, line: nil, plane: nil)
        #expect(cube.inferringEdges(statement: "Considere o cubo [ABCDEFGH]").edges?.count == 12)
        #expect(figure.inferringEdges(statement: "Os pontos A, B e V").edges == nil)
    }
}
