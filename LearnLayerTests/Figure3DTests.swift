import Foundation
import Testing
import simd
@testable import LearnLayer

/// The surface-of-revolution builder and the routing of the 3D premade id.
@Suite @MainActor
struct Figure3DTests {

    @Test func theMeshHasOneVertexPerRingAndSegmentWithTheSeamDuplicated() {
        let mesh = Figure3DSpec.sqrtSolid.mesh(rings: 40, segments: 48)
        #expect(mesh.positions.count == 41 * 49)
        #expect(mesh.normals.count == mesh.positions.count)
        #expect(mesh.indices.count == 40 * 48 * 6)
        #expect(mesh.indices.allSatisfy { $0 >= 0 && Int($0) < mesh.positions.count })
    }

    @Test func theRadiusAtFourIsTwo() {
        let mesh = Figure3DSpec.sqrtSolid.mesh(rings: 40, segments: 48)
        let lastRing = mesh.positions.suffix(49)
        for point in lastRing {
            #expect(abs(point.x - 4) < 1e-5)
            #expect(abs(hypot(point.y, point.z) - 2) < 1e-5)
        }
    }

    @Test func normalsAreUnitLength() {
        let mesh = Figure3DSpec.sqrtSolid.mesh()
        #expect(mesh.normals.allSatisfy { abs(simd_length($0) - 1) < 1e-4 })
    }

    @Test func theSolidIdRoutesToTheThreeDFigure() {
        let premade = PremadeFigure(type: Figure3DSpec.solidOfRevolutionSqrt, params: [:])
        let scene = premade.compile(title: "Volume", language: "English")
        #expect(scene != nil)
        #expect(Figure3DSpec(premade: scene?.premade) == .sqrtSolid)
        #expect(scene.map { CompiledIllustration($0).isDrawable } == true)
        #expect(Figure3DSpec(premade: PremadeFigure(type: "functionGraph", params: ["f": .string("x")])) == nil)
    }
}
