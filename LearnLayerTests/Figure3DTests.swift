import Foundation
import Testing
import simd
@testable import LearnLayer

/// The solids built from templates, the routing of their premade ids, and the mascot's
/// focus that enlarges a 3D figure and turns it.
@Suite @MainActor
struct Figure3DTests {

    private func spec(_ id: String) throws -> Figure3DSpec {
        try #require(Figure3DSpec(premade: PremadeFigure(type: id, params: [:])))
    }

    private func part(_ role: Figure3DPart.Role, of spec: Figure3DSpec) throws -> Figure3DPart {
        try #require(spec.parts.first { $0.role == role })
    }

    /// The vertices of ring `index` (of `rings`) in a mesh with `segments` segments.
    private func ring(_ mesh: RevolutionMesh, _ index: Int) -> ArraySlice<SIMD3<Float>> {
        let row = mesh.segments + 1
        return mesh.positions[(index * row)..<((index + 1) * row)]
    }

    @Test func theMeshHasOneVertexPerRingAndSegmentWithTheSeamDuplicated() {
        let mesh = Figure3DSpec.sqrtSolid.mesh(rings: 40, segments: 48)
        #expect(mesh.positions.count == 41 * 49)
        #expect(mesh.normals.count == mesh.positions.count)
        #expect(mesh.indices.count == 40 * 48 * 6)
        #expect(mesh.indices.allSatisfy { $0 >= 0 && Int($0) < mesh.positions.count })
    }

    @Test func theRadiusAtFourIsTwo() {
        let mesh = Figure3DSpec.sqrtSolid.mesh(rings: 40, segments: 48)
        for point in ring(mesh, 40) {
            #expect(abs(point.x - 4) < 1e-5)
            #expect(abs(hypot(point.y, point.z) - 2) < 1e-5)
        }
    }

    @Test func normalsAreUnitLength() throws {
        for id in Figure3DSpec.ids {
            for part in try spec(id).parts {
                #expect(part.mesh(rings: 16, segments: 12).normals.allSatisfy { abs(simd_length($0) - 1) < 1e-4 }, "\(id)")
            }
        }
    }

    @Test func everySolidIdRoutesToTheThreeDFigure() throws {
        #expect(Figure3DSpec.ids.count == 9)
        for id in Figure3DSpec.ids {
            let scene = PremadeFigure(type: id, params: [:]).compile(title: "Volume", language: "English")
            #expect(scene != nil, "\(id)")
            #expect(Figure3DSpec(premade: scene?.premade)?.id == id)
            #expect(scene.map { CompiledIllustration($0).isDrawable } == true, "\(id)")
        }
        #expect(try spec(Figure3DSpec.solidOfRevolutionSqrt) == .sqrtSolid)
        #expect(Figure3DSpec(premade: PremadeFigure(type: "functionGraph", params: ["f": .string("x")])) == nil)
    }

    @Test func theGenericSolidTakesItsFunctionAndInterval() throws {
        let premade = PremadeFigure(type: Figure3DSpec.solidOfRevolution, params: ["f": .string("x^2"), "a": .number(1), "b": .number(2)])
        let spec = try #require(Figure3DSpec(premade: premade))
        // Drawn by the generic figure, so its axis and second curve are honoured and its volume checked.
        guard case .generic(let solid) = spec.shape, case .revolution(let f, nil, .horizontal(0), 1, 2) = solid.kind else {
            Issue.record("not a generic revolution: \(spec.shape)")
            return
        }
        #expect(f.text == "x^2")
        // A formula that does not parse is not drawn at all (the 2D figure stays).
        #expect(Figure3DSpec(premade: PremadeFigure(type: Figure3DSpec.solidOfRevolution, params: ["f": .string("((x")])) == nil)
        // Its axis is the one the params give.
        let aboutOy = Figure3DSpec(premade: PremadeFigure(type: Figure3DSpec.solidOfRevolution, params: ["f": .string("x^2"), "axis": .string("y"), "a": .number(0), "b": .number(2)]))
        guard case .generic(let turned)? = aboutOy?.shape, case .revolution(_, _, .vertical(0), _, _) = turned.kind else {
            Issue.record("axis y not honoured")
            return
        }
    }

    @Test func theWasherHasAnInnerSurfaceAndAHoleInItsSection() throws {
        let washer = try spec("solid_washer_x_x2")
        let inner = try part(.inner, of: washer).mesh(rings: 10, segments: 8)
        for point in ring(inner, 5) {
            #expect(abs(point.x - 0.5) < 1e-5)
            #expect(abs(hypot(point.y, point.z) - 0.25) < 1e-5)
        }
        let outer = washer.mesh(rings: 10, segments: 8)
        #expect(ring(outer, 5).allSatisfy { abs(hypot($0.y, $0.z) - 0.5) < 1e-5 })
        // The section runs from the inner radius out: there is a hole in the middle.
        let section = try part(.section, of: washer).mesh(rings: 4, segments: 8)
        #expect(ring(section, 0).allSatisfy { abs(hypot($0.y, $0.z) - 0.25) < 1e-5 })
        #expect(ring(section, 4).allSatisfy { abs(hypot($0.y, $0.z) - 0.5) < 1e-5 })
    }

    @Test func theTorusHasOneVertexPerRingAndSegmentAllOnTheTube() throws {
        let torus = try spec("solid_torus")
        #expect(torus.shape == .torus(major: 2, minor: 0.7))
        #expect(torus.isUpright)
        let mesh = torus.mesh(rings: 48, segments: 64)
        #expect(mesh.positions.count == 49 * 65)
        #expect(mesh.indices.count == 48 * 64 * 6)
        for point in mesh.positions {
            let fromAxis = Double(hypot(point.y, point.z))
            #expect(abs(hypot(fromAxis - 2, Double(point.x)) - 0.7) < 1e-4)
        }
    }

    @Test func theSphereHasItsRadiusEverywhere() throws {
        let mesh = try spec("solid_sphere").mesh(rings: 24, segments: 32)
        #expect(mesh.positions.allSatisfy { abs(simd_length($0) - 2) < 1e-4 })
        let bigger = Figure3DSpec(premade: PremadeFigure(type: "solid_sphere", params: ["r": .number(3)]))
        #expect(bigger?.mesh(rings: 8, segments: 8).positions.allSatisfy { abs(simd_length($0) - 3) < 1e-4 } == true)
    }

    @Test func thePlaneCutsACapAndACircle() throws {
        let cut = try spec("solid_sphere_plane_cut")
        let cap = try part(.cap, of: cut).mesh(rings: 12, segments: 16)
        #expect(ring(cap, 0).allSatisfy { abs($0.x - 1) < 1e-5 && abs(hypot($0.y, $0.z) - sqrt(3)) < 1e-4 })
        #expect(cap.positions.allSatisfy { $0.x >= 1 - 1e-4 && abs(simd_length($0) - 2) < 1e-4 })
        let body = cut.mesh(rings: 12, segments: 16)
        #expect(body.positions.allSatisfy { $0.x <= 1 + 1e-4 })
        let section = try part(.section, of: cut).mesh(rings: 4, segments: 16)
        #expect(section.positions.allSatisfy { abs($0.x - 1) < 1e-5 })
        #expect(ring(section, 4).allSatisfy { abs(hypot($0.y, $0.z) - sqrt(3)) < 1e-4 })
    }

    @Test func theFocusEnlargesTheFigureForAStepAndTurnsItToTheStepsYaw() {
        let resting = Figure3DFocus(step: nil, yawDegrees: 90)
        #expect(!resting.isExplaining && resting.targetYaw == nil)
        // A step that asks nothing of the figure leaves it in its place (the explanation goes on in the steps).
        let plain = Figure3DFocus(step: 1, yawDegrees: nil)
        #expect(!plain.isExplaining && plain.targetYaw == nil)
        let lit = Figure3DFocus(step: 1, yawDegrees: nil, highlight: "R1")
        #expect(lit.isExplaining && lit.targetYaw == nil)
        let turned = Figure3DFocus(step: 0, yawDegrees: 90)
        #expect(turned.isExplaining && abs((turned.targetYaw ?? 0) - .pi / 2) < 1e-12)
        #expect(Figure3DFocus(step: 0, yawDegrees: .nan).targetYaw == nil)

        let controller = MascotController()
        controller.focus(step: 0, text: "slice", yaw: 180)
        #expect(controller.figure3DFocus.isExplaining)
        #expect(abs((controller.figure3DFocus.targetYaw ?? 0) - .pi) < 1e-12)
        controller.focus(step: 1, text: "spin")
        #expect(controller.figure3DFocus == Figure3DFocus(step: 1, yawDegrees: nil))
        controller.focus(step: nil, yaw: 45)
        #expect(!controller.figure3DFocus.isExplaining && controller.focusYaw == nil)
    }

    @Test func aCardsYawIsParsedWhenPresent() throws {
        func card(_ json: String) throws -> ProblemSolution.Card {
            try JSONDecoder().decode(ProblemSolution.Card.self, from: Data(json.utf8))
        }
        #expect(try card(#"{"title":"Slice","latex":"","yaw":90}"#).yaw == 90)
        #expect(try card(#"{"title":"Slice","latex":"","yaw":"45"}"#).yaw == 45)
        #expect(try card(#"{"title":"Slice","latex":"","yaw":"front"}"#).yaw == nil)
        #expect(try card(#"{"title":"Slice","latex":""}"#).yaw == nil)
        let encoded = try JSONEncoder().encode(ProblemSolution.Card(title: "Slice", yaw: 30))
        #expect(try JSONDecoder().decode(ProblemSolution.Card.self, from: encoded).yaw == 30)
    }
}
