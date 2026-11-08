import Foundation
import Testing
@testable import LearnLayer

/// Audit of the 3D figures (8 Nov 2026): known volumes, how answers are read, space figures.
/// Each test states what a correct figure needs; a failure is an audit finding.
@Suite @MainActor
struct Figure3DAuditTests {
    private func solid(_ json: String) -> GenericSolid? {
        guard case .generic(let solid)? = Figure3DSpec(premade: PremadeFigure.sample(GenericSolid.premadeType, json))?.shape else { return nil }
        return solid
    }

    private func volume(_ json: String) -> Double? { solid(json).flatMap(SolidCheck.volume) }

    // MARK: Volumes against textbook answers

    @Test func textbookVolumes() throws {
        let cases: [(String, Double)] = [
            (#"{"kind":"revolution","f":"sqrt(x)","a":0,"b":4}"#, 8 * .pi),
            (#"{"kind":"revolution","f":"x","g":"x^2","a":0,"b":1}"#, 2 * .pi / 15),
            (#"{"kind":"revolution","f":"x^2","axis":"y","a":0,"b":1}"#, .pi / 2),
            (#"{"kind":"revolution","f":"x","g":"x^2","axis":"y","a":0,"b":1}"#, .pi / 6),
            (#"{"kind":"revolution","f":"x^2","axis":"x","k":-1,"a":0,"b":1}"#, .pi * (1.0 / 5 + 2.0 / 3)),
            (#"{"kind":"revolution","f":"x^2","axis":"y","k":2,"a":0,"b":1}"#, 2 * .pi * (2.0 / 3 - 1.0 / 4)),
            (#"{"kind":"revolution","f":"sqrt(4-x^2)","a":-2,"b":2}"#, 32 * .pi / 3),
            (#"{"kind":"sections","f":"sqrt(x)","g":"-sqrt(x)","a":0,"b":4,"section":"square"}"#, 32),
            (#"{"kind":"sections","f":"1-x","a":0,"b":1,"section":"semicircle"}"#, .pi / 24),
            (#"{"kind":"sections","f":"2","a":0,"b":3,"section":"triangle"}"#, 3.0.squareRoot() * 3),
            (#"{"kind":"bounded","top":"4-x^2-y^2","x":[-1,1],"y":[-1,1]}"#, 16 - 8.0 / 3),
            (#"{"kind":"bounded","top":"x+y","x":[0,1],"ylow":"0","yhigh":"x"}"#, 0.5),
        ]
        for (json, expected) in cases {
            let measured = try #require(volume(json), "\(json)")
            #expect(abs(measured - expected) <= 1e-4 * expected, "\(json): \(measured) vs \(expected)")
        }
    }

    // MARK: Reading the answer

    @Test func answersAreReadInTheWaysSolutionsWriteThem() {
        let eightPi = 8 * Double.pi
        let answers = [
            "V = 8π", "V = 8\\pi", "V = 8π ≈ 25,13", "V = 8π (unidades de volume)", "V = 8π u.v.", "V = 8\\pi\\ \\text{u.v.}",
            "V = \\frac{24\\pi}{3}", "V = \\dfrac{24\\pi}{3}", "V = 8π cm³", "$V = 8\\pi$", "V=8 \\pi \\approx 25.13",
        ]
        for answer in answers {
            #expect(SolidCheck.values(in: answer).contains { abs($0 - eightPi) < 1e-3 }, "\(answer) → \(SolidCheck.values(in: answer))")
        }
    }

    @Test func theAxisIsReadFromTheStatement() {
        #expect(SolidCheck.axis(in: "rodando a região em torno do eixo Oy") == .vertical(0))
        #expect(SolidCheck.axis(in: "em torno do eixo dos xx") == .horizontal(0))
        #expect(SolidCheck.axis(in: "em torno da reta y = −1") == .horizontal(-1))
        #expect(SolidCheck.axis(in: "about the line x = 2") == .vertical(2))
        #expect(SolidCheck.axis(in: "rotated about the y-axis") == .vertical(0))
    }

    // MARK: Fixed templates

    @Test func theSqrtTemplateNeverDrawsAnotherCurveThanItsLabel() throws {
        let spec = try #require(Figure3DSpec(premade: PremadeFigure.sample("solid_of_revolution_sqrt", #"{"f":"x^2","a":0,"b":1}"#)))
        guard case .generic(let solid) = spec.shape, case .revolution(let f, _, _, _, _) = solid.kind else {
            Issue.record("asked y = x², drew \(spec.shape)")
            return
        }
        #expect(f.text == "x^2")
        #expect(SolidCheck.agrees(spec, answer: "V = π/5") == true)
    }

    @Test func fixedSolidsAreCheckedAgainstTheAnswersVolume() throws {
        let cone = try #require(Figure3DSpec(premade: PremadeFigure.sample("solid_cone", #"{"r":3,"h":4}"#)))
        #expect(SolidCheck.agrees(cone, answer: "V = 12π") == true)
        #expect(SolidCheck.agrees(cone, answer: "V = 36π") == false)
        // Not a volume (a slant height, an area): nothing to check.
        #expect(SolidCheck.agrees(cone, answer: "g = 5") == nil)
        let sphere = try #require(Figure3DSpec(premade: PremadeFigure.sample("solid_sphere", #"{"r":3}"#)))
        #expect(SolidCheck.agrees(sphere, answer: "V_{esfera} = 36\\pi") == true)
        let cut = try #require(Figure3DSpec(premade: PremadeFigure.sample("solid_sphere_plane_cut", #"{"r":2,"h":1}"#)))
        #expect(SolidCheck.agrees(cut, answer: "V = 5π/3") == true)
        #expect(SolidCheck.agrees(cut, answer: "V = 9π") == true)  // the rest of the sphere
        #expect(SolidCheck.agrees(cut, answer: "V = 3π") == false)
        let torus = try #require(Figure3DSpec(premade: PremadeFigure.sample("solid_torus", #"{"R":2,"r":1}"#)))
        #expect(SolidCheck.agrees(torus, answer: "V = 4\\pi^2") == true)
    }

    @Test func anExactAnswerIsHeldToHalfAPercent() {
        #expect(SolidCheck.agrees(volume: 8 * .pi, answer: "V = 25.4") == false)
        #expect(SolidCheck.agrees(volume: 8 * .pi, answer: "V ≈ 25.4") == true)
    }

    @Test func squareSectionsStandOnTheBaseWhicheverSideGLies() throws {
        let sections = try #require(solid(#"{"kind":"sections","f":"0","g":"sqrt(x)","a":0,"b":4,"section":"square"}"#))
        let built = try #require(GenericSolidBuilder.build(sections))
        let surface = try #require(built.pieces.first { $0.name == "surface" }?.mesh)
        let region = try #require(built.pieces.first { $0.name == "region" }?.mesh)
        let base = region.positions.filter(\.isFinite).map(\.y).min() ?? 0
        #expect(surface.positions.filter(\.isFinite).allSatisfy { $0.y >= base - 1e-4 })
    }

    // MARK: Space

    private func space(_ json: String) throws -> SpaceFigure {
        try JSONDecoder().decode(SpaceFigure.self, from: Data(json.utf8))
    }

    @Test func aPlaneThroughTheOriginKeepsItsPlane() throws {
        let figure = try space(#"""
        {"points":[{"name":"O","x":0,"y":0,"z":0},{"name":"A","x":2,"y":0,"z":0},{"name":"B","x":0,"y":2,"z":0}],
         "plane":{"name":"α","normal":[0,0,1],"point":[0,0,0],"through":["O","A","B"]}}
        """#)
        #expect(figure.validated()?.plane != nil, "plane OAB dropped")
    }

    @Test func aLineThroughTheOriginKeepsItsLine() throws {
        let figure = try space(#"""
        {"points":[{"name":"O","x":0,"y":0,"z":0},{"name":"A","x":1,"y":1,"z":1}],
         "line":{"name":"r","point":[0,0,0],"direction":[1,1,1],"through":["O","A"]}}
        """#)
        #expect(figure.validated()?.line != nil, "line OA dropped")
    }

    @Test func edgesToTheOriginAreDrawn() throws {
        let figure = try space(#"""
        {"points":[{"name":"O","x":0,"y":0,"z":0},{"name":"A","x":2,"y":0,"z":0},{"name":"B","x":0,"y":2,"z":0},{"name":"C","x":0,"y":0,"z":2}],
         "edges":["OA","OB","OC","AB","BC","CA"]}
        """#)
        #expect(figure.validated()?.edges?.count == 6, "edges kept: \(figure.validated()?.edges ?? [])")
    }

    @Test func aPyramidNamedApexFirstHasItsEdges() throws {
        let figure = try space(#"""
        {"points":[{"name":"V","x":1,"y":1,"z":3},{"name":"A","x":2,"y":0,"z":0},{"name":"B","x":2,"y":2,"z":0},
                   {"name":"C","x":0,"y":2,"z":0},{"name":"D","x":0,"y":0,"z":0}]}
        """#)
        let edges = Set(figure.inferringEdges(statement: "Considere a pirâmide [VABCD].").edges ?? [])
        let expected: Set<String> = ["AB", "BC", "CD", "DA", "VA", "VB", "VC", "VD"]
        let normalised = Set(edges.map { String($0.sorted()) })
        #expect(normalised == Set(expected.map { String($0.sorted()) }), "edges: \(edges.sorted())")
    }

    @Test func aPointOAwayFromTheOriginIsKept() throws {
        let figure = try space(#"{"points":[{"name":"O","x":1,"y":2,"z":3},{"name":"A","x":0,"y":0,"z":0}],"edges":["OA"]}"#)
        #expect(figure.validated()?.points.map(\.name) == ["O", "A"])
        #expect(figure.validated()?.edges == ["OA"])
    }

    @Test func primedVertexEdgesAreDrawn() throws {
        let figure = try space(#"""
        {"points":[{"name":"A","x":0,"y":0,"z":0},{"name":"A'","x":0,"y":0,"z":2}], "edges":["AA'"]}
        """#)
        #expect(figure.validated()?.edges == ["AA'"])
    }

    // MARK: Cache

    @Test func aSavedAnswerIsNotReusedInTheOtherLanguage() {
        let english = SolutionProvider.cacheIdentity(groupText: "4. Calcule o volume", figureNote: nil, renderingOnly: false, language: .en)
        let portuguese = SolutionProvider.cacheIdentity(groupText: "4. Calcule o volume", figureNote: nil, renderingOnly: false, language: .pt)
        #expect(english != portuguese)
    }
}
