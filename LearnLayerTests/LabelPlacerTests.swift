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

    @Test func aSegmentCrossesABoxOnlyWhereItPassesThrough() {
        let box = Rect(minX: 1, minY: 1, maxX: 2, maxY: 2)
        #expect(box.crosses((0, 0), (3, 3)))
        #expect(box.crosses((1.5, 1.5), (5, 5)), "an end inside")
        #expect(!box.crosses((0, 2.5), (3, 2.5)))
        #expect(!box.crosses((0, 1.2), (0.9, 5)), "near a corner, outside")
    }
}
