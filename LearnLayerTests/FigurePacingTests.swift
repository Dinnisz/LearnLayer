import Foundation
import Testing
@testable import LearnLayer

/// Stepped premade figures must give each step room: a recorded step is not
/// finished the instant the next one is due, and the scene holds on the end.
struct FigurePacingTests {
    static let minimumStepGap = 0.3

    private static var steppedScenes: [(name: String, scene: Illustration)] {
        let figures = PremadeFigure.animatedGallery + PremadeFigure.batch2Gallery
            + PremadeFigure.batch3Gallery + PremadeFigure.batch4Gallery
        return figures.compactMap { figure in
            guard let scene = figure.compile(title: "t", language: "Portuguese"),
                  scene.hasStepPlayback else { return nil }
            return (figure.type, scene)
        }
    }

    @Test func everyRecordedStepIsAtLeastTheMinimumGapAfterTheLast() {
        for (name, scene) in Self.steppedScenes {
            let boundaries = scene.stepPlayback?.boundaries ?? []
            // The first boundary is the empty page at t = 0.
            for (earlier, later) in zip(boundaries, boundaries.dropFirst()).dropFirst() {
                #expect(later - earlier >= Self.minimumStepGap - 1e-9, "\(name): steps at \(earlier) and \(later)")
            }
            #expect(boundaries == boundaries.sorted(), "\(name) steps out of order")
        }
    }

    @Test func theSceneHoldsOnItsFinishedPictureAfterTheLastStep() {
        for (name, scene) in Self.steppedScenes {
            let last = scene.stepPlayback?.boundaries.last ?? 0
            #expect((scene.duration ?? 0) - last >= 0.9, "\(name) ends right after its last step")
        }
    }

    @Test func teachingStepsLeaveAHoldAfterEachReveal() {
        let steps = Teach.boundaries(steps: 4)
        for index in 0..<3 {
            let nextStarts = Teach.start(index + 1)
            #expect(nextStarts - steps[index + 1] >= 0.5, "step \(index) has no hold before the next starts")
        }
    }
}
