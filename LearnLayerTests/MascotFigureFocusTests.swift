import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// The one tutor body goes to the part of the figure the current step is about, points at
/// it from above, and the figure magnifies that part in place, never past its own edges.
@Suite @MainActor
struct MascotFigureFocusTests {
    private let canvas = CGSize(width: 400, height: 240)

    // MARK: Which step

    @Test func theSpokenStepWinsThenTheOneComingInThenTheOpenOne() {
        #expect(FigureFocusGeometry.focusStep(spoken: 2, revealing: 1, open: 0) == 2)
        #expect(FigureFocusGeometry.focusStep(spoken: nil, revealing: 1, open: 0) == 1)
        #expect(FigureFocusGeometry.focusStep(spoken: nil, revealing: nil, open: 0) == 0)
        #expect(FigureFocusGeometry.focusStep(spoken: nil, revealing: nil, open: nil) == nil)
    }

    // MARK: Where it is drawn

    @Test func aWorldBoxLandsWhereTheRendererDrawsIt() throws {
        // A 10 × 6 scene fills a 400 × 240 canvas exactly: 40 points a unit, y flipped.
        let rect = try #require(FigureFocusGeometry.canvasRect(
            world: CGRect(x: 1, y: 4, width: 2, height: 1), canvas: canvas, sceneWidth: 10, sceneHeight: 6
        ))
        #expect(abs(rect.minX - 40) < 1e-9)
        #expect(abs(rect.minY - 40) < 1e-9)
        #expect(abs(rect.width - 80) < 1e-9)
        #expect(abs(rect.height - 40) < 1e-9)
    }

    @Test func aSceneOfAnotherShapeIsCentredLikeTheRenderer() throws {
        // A square scene in a wide canvas: 240 points tall, centred with 80 on each side.
        let rect = try #require(FigureFocusGeometry.canvasRect(
            world: CGRect(x: 0, y: 0, width: 10, height: 10), canvas: canvas, sceneWidth: 10, sceneHeight: 10
        ))
        #expect(abs(rect.minX - 80) < 1e-9)
        #expect(abs(rect.width - 240) < 1e-9)
    }

    @Test func aBoxOutsideTheFigureOrAnEmptyCanvasHasNoPlace() {
        #expect(FigureFocusGeometry.canvasRect(
            world: CGRect(x: 20, y: 20, width: 1, height: 1), canvas: canvas, sceneWidth: 10, sceneHeight: 6
        ) == nil)
        #expect(FigureFocusGeometry.canvasRect(
            world: CGRect(x: 1, y: 1, width: 1, height: 1), canvas: .zero, sceneWidth: 10, sceneHeight: 6
        ) == nil)
    }

    // MARK: Magnifying

    @Test func aSmallDetailIsMagnifiedButNeverPastTheMaximum() {
        let zoom = FigureFocusGeometry.zoom(on: CGRect(x: 180, y: 100, width: 20, height: 20), in: canvas)
        #expect(zoom.scale > 1)
        #expect(zoom.scale <= FigureFocusGeometry.maximumZoom + 1e-9)
    }

    @Test func aLargeDetailIsShownAsItIs() {
        let zoom = FigureFocusGeometry.zoom(on: CGRect(x: 0, y: 0, width: 300, height: 200), in: canvas)
        #expect(zoom.isIdentity)
        #expect(FigureFocusGeometry.zoom(on: .zero, in: canvas).isIdentity)
    }

    @Test func theMagnifiedDetailStaysInsideTheFigure() {
        let details = [
            CGRect(x: 0, y: 0, width: 30, height: 20),
            CGRect(x: 370, y: 220, width: 30, height: 20),
            CGRect(x: 180, y: 100, width: 40, height: 30),
            CGRect(x: 0, y: 110, width: 60, height: 20),
            CGRect(x: 390, y: 0, width: 10, height: 240),
        ]
        for detail in details {
            let zoom = FigureFocusGeometry.zoom(on: detail, in: canvas)
            let shown = FigureFocusGeometry.zoomed(detail, by: zoom, in: canvas)
            #expect(shown.minX >= -1e-6 && shown.maxX <= canvas.width + 1e-6, "\(detail) → \(shown)")
            #expect(shown.minY >= -1e-6 && shown.maxY <= canvas.height + 1e-6, "\(detail) → \(shown)")
            #expect(shown.width >= detail.width - 1e-6)
        }
    }

    @Test func aCentredDetailIsMagnifiedAboutItsOwnCentre() {
        let detail = CGRect(x: 180, y: 100, width: 40, height: 40)
        let zoom = FigureFocusGeometry.zoom(on: detail, in: canvas)
        let shown = FigureFocusGeometry.zoomed(detail, by: zoom, in: canvas)
        #expect(abs(shown.midX - detail.midX) < 1e-6)
        #expect(abs(shown.midY - detail.midY) < 1e-6)
    }

    @Test func noMagnificationLeavesTheDetailWhereItIs() {
        let detail = CGRect(x: 10, y: 20, width: 30, height: 40)
        #expect(FigureFocusGeometry.zoomed(detail, by: .identity, in: canvas) == detail)
    }

    @Test func theMagnifyingWaitsForTheBodyToSetOff() {
        #expect(FigureFocusGeometry.zoomDelay > 0)
        #expect(FigureFocusGeometry.zoomDelay < SolutionReveal.minimumGap)
    }

    // MARK: Pointing

    @Test func theArrowPointsAtTheTopOfTheDetailFromAbove() {
        let detail = CGRect(x: 100, y: 80, width: 60, height: 40)
        let tip = FigureFocusGeometry.pointerTip(at: detail, in: canvas)
        #expect(tip.x == detail.midX)
        #expect(tip.y > detail.minY && tip.y <= detail.minY + FigureFocusGeometry.tipInset)
        // The arrow's point is below its centre, so the body sits above the detail, not on it.
        let centre = MascotShapes.center(placing: .arrow, on: MascotPoint(x: Double(tip.x), y: Double(tip.y)), reach: VoiceMascot.reach)
        #expect(centre.y < Double(detail.minY))
    }

    @Test func aPointOnAScaledFigureIsPlacedInTheWindow() {
        let frame = CGRect(x: 500, y: 300, width: 200, height: 120)
        let point = FigureFocusGeometry.window(CGPoint(x: 200, y: 120), frame: frame, size: canvas)
        #expect(point == CGPoint(x: 600, y: 360))
    }

    // MARK: What a step adds

    private func scene(_ json: String) throws -> CompiledIllustration {
        CompiledIllustration(try JSONDecoder().decode(Illustration.self, from: Data(json.utf8)))
    }

    @Test func theRegionIsWhatTheStepAddsToTheFigure() throws {
        let compiled = try scene(#"""
        {"title":"t","width":10,"height":6,"elements":[
          {"kind":"line","x":"0","y":"0","x2":"10","y2":"0"},
          {"kind":"point","x":"2","y":"5","visible":"step - 1 + 0.5"},
          {"kind":"rect","x":"6","y":"1","w":"2","h":"2","visible":"step - 2 + 0.5"}
        ]}
        """#)
        let first = try #require(FigureFocusRegion.region(of: compiled, step: 0))
        #expect(first.contains(CGPoint(x: 2, y: 5)))
        #expect(!first.intersects(CGRect(x: 6, y: 1, width: 2, height: 2)))
        let second = try #require(FigureFocusRegion.region(of: compiled, step: 1))
        #expect(second.contains(CGPoint(x: 7, y: 2)))
        #expect(!second.contains(CGPoint(x: 2, y: 5)))
        // A step that adds nothing has nowhere to go.
        #expect(FigureFocusRegion.region(of: compiled, step: 2) == nil)
    }

    @Test func aDotIsGivenRoomToPointAt() throws {
        let compiled = try scene(#"""
        {"title":"t","width":10,"height":6,"elements":[{"kind":"point","x":"5","y":"3","visible":"step - 1 + 0.5"}]}
        """#)
        let region = try #require(FigureFocusRegion.region(of: compiled, step: 0))
        #expect(region.width >= 10 * FigureFocusRegion.minimumShare - 1e-9)
        #expect(region.height >= 6 * FigureFocusRegion.minimumShare - 1e-9)
    }

    @Test func withoutStepsTheLabelHoldingTheStepsValueIsTheRegion() throws {
        let compiled = try scene(#"""
        {"title":"t","width":10,"height":6,"elements":[
          {"kind":"label","x":"1","y":"5","text":"v0 = 12 m/s"},
          {"kind":"label","x":"6","y":"1","text":"v = 22 m/s"}
        ]}
        """#)
        let region = try #require(FigureFocusRegion.region(of: compiled, step: 2, stepText: "So v = 22 m/s."))
        #expect(region.contains(CGPoint(x: 6.2, y: 1)))
        #expect(!region.contains(CGPoint(x: 1.2, y: 5)))
        #expect(FigureFocusRegion.region(of: compiled, step: 2, stepText: "nothing to see") == nil)
        #expect(FigureFocusRegion.region(of: compiled, step: 2) == nil)
    }

    @Test func numbersAreReadWholeNotDigitByDigit() {
        #expect(FigureFocusRegion.numbers(in: "v = 12 + 2 · 5 = 22") == ["12", "2", "5", "22"])
        #expect(FigureFocusRegion.numbers(in: "x = 9/2 or 0,5") == ["9/2", "0,5"])
        #expect(FigureFocusRegion.numbers(in: "no numbers").isEmpty)
    }

    // MARK: One body

    @Test func theFigureFocusIsClearedWithTheStepAndNeverAddsABody() {
        let controller = MascotController()
        controller.focus(step: 1, text: "x")
        let spot = MascotPoint(x: 10, y: 20)
        controller.setFigureFocus(MascotTarget(shape: .arrow, center: spot, path: [spot], startedAt: 0, duration: 0))
        #expect(controller.focusStep == 1)
        #expect(controller.figureFocus?.shape == .arrow)
        // Pointing at the figure is a place for the one body to go, not a second one.
        #expect(controller.figureHoldsBody == false)
        controller.focus(step: nil)
        #expect(controller.figureFocus == nil)
        #expect(controller.focusText == nil)
        controller.focus(step: 0)
        controller.releaseContentAnchor()
        #expect(controller.focusStep == nil)
    }
}
