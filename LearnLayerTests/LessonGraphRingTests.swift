//
//  LessonGraphRingTests.swift
//  LearnLayerTests
//

import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import LearnLayer

/// A lesson ring on the app's own plotted graph, the graph's labels kept apart, the step's quotes
/// coloured without a line, and marks that start drawn in a stage snapshot. No network.
@Suite(.serialized) @MainActor
struct LessonGraphRingTests {
    private let graph = ExplanationScript.Graph(
        xLabel: "x", yLabel: "f(x)", variable: "x",
        expression: "x^3 - 3*x^2 - 9*x + 5",
        xMin: -2, xMax: 5,
        parameters: [], draggable: nil, area: nil, showsCar: false
    )

    // MARK: A ring on the plotted graph

    @Test func aGraphPointShowDecodesAndRingsOnTheGraphNotTheQuestion() throws {
        let json = #"{"beats":[{"kind":"explain","say":"The valley sits at x = 3.","show":[{"op":"circle","on":"graph","point":{"x":3,"y":-22},"note":"x = 3"}]}],"summary":null}"#
        let lesson = try MascotLesson.decode(from: json)
        let show = try #require(lesson.beats.first?.show.first)
        #expect(show.isOnGraph && show.hasTarget && !show.isOnStatement && !show.isStepOnly)
        let run = LessonRun()
        run.pose(lesson, beat: 0, geometry: LessonGeometry(size: CGSize(width: 100, height: 50), text: "q", quoteRects: { _ in [] }))
        #expect(run.graphRing == CGPoint(x: 3, y: -22))
        #expect(run.droppedMarks == 0)
        // Nothing is drawn on the question for it, and the mascot does not stand at the question's corner.
        #expect(run.pictureMarks.isEmpty && run.primary == nil && run.zoom == nil)
    }

    @Test func aGraphShowWithoutAPointOrStruckOutIsNotARing() throws {
        #expect(!MascotLesson.Show(op: "circle", on: "graph").isOnGraph)
        #expect(!MascotLesson.Show(op: "circle", on: "graph", point: .init(x: .nan, y: 1)).isOnGraph)
        #expect(!MascotLesson.Show(op: "circle", point: .init(x: 1, y: 1)).isOnGraph)
        let json = #"{"beats":[{"kind":"explain","say":"Not this one.","show":[{"op":"crossOut","on":"graph","point":{"x":3,"y":-22}}]}],"summary":null}"#
        let lesson = try MascotLesson.decode(from: json)
        let run = LessonRun()
        run.pose(lesson, beat: 0, geometry: LessonGeometry(size: CGSize(width: 100, height: 50), text: "q", quoteRects: { _ in [] }))
        #expect(run.graphRing == nil)
    }

    @Test func theRingIsCentredWhereThePlotDrawsThePoint() throws {
        let size = CGSize(width: 520, height: 320)
        let ring = try #require(CurveGraphView.ringBox(graph: graph, yRange: graph.yRange, at: CGPoint(x: 3, y: -22), size: size))
        let drawn = PlotMapping(graph: graph, yRange: graph.yRange, plot: CurveGraphView.plotRect(in: size)).point(x: 3, y: -22)
        // The loop as the pen draws it, not just its box, is centred on the point.
        let loop = CurveGraphView.ringBounds(ring)
        #expect(abs(loop.midX - drawn.x) < 0.001 && abs(loop.midY - drawn.y) < 0.001)
        #expect(abs(ring.midX - drawn.x) < 3 && abs(ring.midY - drawn.y) < 3)
        #expect(ring.width == 34 && ring.height == 34)
        // A point off the plot is not ringed at an edge it does not lie on.
        #expect(CurveGraphView.ringBox(graph: graph, yRange: graph.yRange, at: CGPoint(x: 40, y: 0), size: size) == nil)
        #expect(CurveGraphView.ringBox(graph: graph, yRange: graph.yRange, at: CGPoint(x: 3, y: 1e6), size: size) == nil)
    }

    // MARK: The y axis at x = 0

    @Test func theYAxisStandsAtZeroWhenZeroIsInTheInterval() {
        // 2x² − 8 on [−4, 4]: the y axis is at x = 0, halfway across, and the zeros ±2 sit either side of it.
        let parabola = ExplanationScript.Graph(
            xLabel: "x", yLabel: "y", variable: "x", expression: "2*x^2 - 8",
            xMin: -4, xMax: 4, parameters: [], draggable: nil, area: nil, showsCar: false
        )
        let plot = CurveGraphView.plotRect(in: CGSize(width: 520, height: 320))
        let mapping = PlotMapping(graph: parabola, yRange: parabola.yRange, plot: plot)
        #expect(abs(mapping.yAxisX - plot.midX) < 0.001)
        #expect(abs(mapping.yAxisX - mapping.point(x: 0, y: 0).x) < 0.001)
        let left = mapping.point(x: -2, y: 0).x, right = mapping.point(x: 2, y: 0).x
        #expect(left < mapping.yAxisX && mapping.yAxisX < right)
        #expect(abs((mapping.yAxisX - left) - (right - mapping.yAxisX)) < 0.001)
        // The drawn axis and its title stand there too, not at the plot's left edge.
        let axes = AxesShape(plot: plot, xAxisY: mapping.point(x: -4, y: 0).y, yAxisX: mapping.yAxisX)
            .path(in: CGRect(origin: .zero, size: CGSize(width: 520, height: 320)))
        #expect(abs(axes.boundingRect.minX - plot.minX) < 0.001)   // the x axis still starts at the left edge
        let stroke = axes.cgPath.copy(strokingWithWidth: 2, lineCap: .round, lineJoin: .round, miterLimit: 1)
        #expect(stroke.contains(CGPoint(x: mapping.yAxisX, y: plot.minY + 20)))
        #expect(!stroke.contains(CGPoint(x: plot.minX, y: plot.minY + 20)))
        #expect(abs(CurveGraphView.yTitleBox("y", plot: plot, axisX: mapping.yAxisX).midX - mapping.yAxisX) < 0.001)
    }

    @Test func theYAxisStandsAtTheLeftEdgeWhenZeroIsOutsideTheInterval() {
        let plot = CurveGraphView.plotRect(in: CGSize(width: 520, height: 320))
        for (low, high) in [(1.0, 5.0), (-5.0, -1.0)] {
            let graph = ExplanationScript.Graph(
                xLabel: "x", yLabel: "y", variable: "x", expression: "x^2",
                xMin: low, xMax: high, parameters: [], draggable: nil, area: nil, showsCar: false
            )
            #expect(PlotMapping(graph: graph, yRange: graph.yRange, plot: plot).yAxisX == plot.minX)
        }
        // At an end of the interval, 0 is still inside it: the axis stands on that edge.
        let fromZero = ExplanationScript.Graph(
            xLabel: "x", yLabel: "y", variable: "x", expression: "x^2",
            xMin: 0, xMax: 4, parameters: [], draggable: nil, area: nil, showsCar: false
        )
        #expect(PlotMapping(graph: fromZero, yRange: fromZero.yRange, plot: plot).yAxisX == plot.minX)
    }

    // MARK: Labels kept apart

    @Test func aValueLabelAtTheTopOfThePlotMovesClearOfTheAxisTitle() {
        let plot = CurveGraphView.plotRect(in: CGSize(width: 520, height: 320))
        let title = CurveGraphView.yTitleBox("f(x)", plot: plot)
        let size = CurveGraphView.markLabelSize("f(−1) = 10 > 0")
        // The maximum at the top-left of the plot: its label would sit on "f(x)".
        let proposed = CGPoint(x: plot.minX + 30, y: plot.minY - 16)
        let placed = CurveGraphView.labelCenter(proposed, size: size, clearOf: title)
        let box = CGRect(x: placed.x - size.width / 2, y: placed.y - size.height / 2, width: size.width, height: size.height)
        #expect(!box.intersects(title))
        #expect(placed.y == proposed.y && placed.x > proposed.x)
        // A label far from the title stays where it was.
        let far = CGPoint(x: plot.midX, y: plot.midY)
        #expect(CurveGraphView.labelCenter(far, size: size, clearOf: title) == far)
    }

    @Test func aRingedPointsLabelStandsClearOfTheRing() throws {
        let size = CGSize(width: 520, height: 320)
        let point = PlotMapping(graph: graph, yRange: graph.yRange, plot: CurveGraphView.plotRect(in: size)).point(x: 3, y: -22)
        let ring = CurveGraphView.ringBounds(try #require(CurveGraphView.ringBox(graph: graph, yRange: graph.yRange, at: CGPoint(x: 3, y: -22), size: size)))
        let labelSize = CurveGraphView.markLabelSize("f(3) = −22 < 0")
        func box(_ c: CGPoint) -> CGRect { CGRect(x: c.x - labelSize.width / 2, y: c.y - labelSize.height / 2, width: labelSize.width, height: labelSize.height) }
        // A value's label sits 16 above its point, inside the ring: it moves up past it, not sideways.
        let above = CGPoint(x: point.x, y: point.y - 16)
        #expect(box(above).intersects(ring))
        let placed = CurveGraphView.labelCenter(above, size: labelSize, point: point, clearOf: ring)
        #expect(!box(placed).intersects(ring) && placed.x == above.x && placed.y < above.y)
        // A label under its point moves down past the ring.
        let below = CGPoint(x: point.x, y: point.y + 18)
        let under = CurveGraphView.labelCenter(below, size: labelSize, point: point, clearOf: ring)
        #expect(!box(under).intersects(ring) && under.y > below.y)
        // With no ring, or one far away, the label stays.
        #expect(CurveGraphView.labelCenter(above, size: labelSize, point: point, clearOf: nil) == above)
        let far = ring.offsetBy(dx: 200, dy: 0)
        #expect(CurveGraphView.labelCenter(above, size: labelSize, point: point, clearOf: far) == above)
    }

    // MARK: Quotes coloured, never underlined

    @Test func aStepsQuotesAreColouredNotUnderlined() {
        #expect(StepQuotes.underlined == false)
        // In the question's own serif face.
        #expect(StepQuotes.face == "Times New Roman")
    }

    @Test func aStepListsOnlyTheQuotesShownOnTheQuestionInItsWords() {
        let statement = "1. Find the local maxima and minima of f(x) = x³ − 3x² − 9x + 5."
        let step: [(quote: String, color: Int)] = [("f(x) = x³ − 3x² − 9x + 5", 0), ("local maxima", 1)]
        // The question colours the polynomial alone, quoted loosely by the lesson: the card shows the
        // question's own words for it.
        let shown = StatementQuotes.matching(step, shown: ["x³ −− 3x² −− 9x ++ 5"], statement: statement)
        #expect(shown.map(\.quote) == ["x³ − 3x² − 9x + 5"])
        #expect(shown.map(\.color) == [0])
        // An unrelated quote on the question, or none, lists nothing.
        #expect(StatementQuotes.matching(step, shown: ["minima"], statement: statement).isEmpty)
        #expect(StatementQuotes.matching(step, shown: [], statement: statement).isEmpty)
        // Each shown quote once, in the question's order.
        let both = StatementQuotes.matching(step, shown: ["local maxima", "local  maxima", "f(x) = x³ − 3x² − 9x + 5"], statement: statement)
        #expect(both.map(\.quote) == ["local maxima", "f(x) = x³ − 3x² − 9x + 5"])
        #expect(both.map(\.color) == [1, 0])
        // A quote not in the statement still matches a step quote by its text.
        #expect(StatementQuotes.matching(step, shown: ["local maxima"], statement: "").map(\.color) == [1])
        // A page whose text gives out each sign twice is shown as it reads, each sign once.
        let doubled = "1. Find the local maxima and minima of f(x) == x³ −− 3x² −− 9x ++ 5."
        let read = StatementQuotes.matching(step, shown: ["x³ −− 3x² −− 9x ++"], statement: doubled)
        #expect(read.map(\.quote) == ["x³ − 3x² − 9x +"] && read.map(\.color) == [0])
        #expect(StatementQuotes.readable("x³ − − 3x²  ++ 5") == "x³ − 3x² + 5")
        #expect(StatementQuotes.readable("a = b - c") == "a = b - c")
    }

    @Test func theQuestionLeavesOutExactlyTheRunsATintColours() {
        let size = CGSize(width: 400, height: 100)
        let run = CGRect(x: 0.5, y: 0.2, width: 0.25, height: 0.4)
        let tint = LessonRun.Mark(op: "tint", rect: run, note: nil, pieces: [run])
        let underline = LessonRun.Mark(op: "underline", rect: CGRect(x: 0, y: 0, width: 0.2, height: 0.2), note: nil)
        var onStatement = tint
        onStatement.onStatement = true
        let cuts = LessonEvidence.tintCuts([tint, underline, onStatement], ink: nil, size: size)
        // One cut, for the tint on the question: its run's line (no ink map), in points, with a hair of air.
        #expect(cuts.count == 1)
        let line = LessonEvidence.tintAreas(tint, ink: nil)[0]
        let expected = CGRect(x: line.minX * 400, y: line.minY * 100, width: line.width * 400, height: line.height * 100).insetBy(dx: -0.5, dy: -1)
        #expect(cuts.first == expected)
        #expect(LessonEvidence.tintCuts([underline], ink: nil, size: size).isEmpty)
    }

    @Test func theQuestionsQuotesAreTheMarkedOnesOnTheQuestionNotTheGraph() throws {
        let json = #"{"beats":[{"kind":"explain","say":"Look at the polynomial.","show":[{"op":"circle","on":"graph","point":{"x":3,"y":-22}}]}],"summary":null}"#
        let run = LessonRun()
        run.pose(try MascotLesson.decode(from: json), beat: 0, geometry: LessonGeometry(size: CGSize(width: 100, height: 50), text: "q", quoteRects: { _ in [] }))
        #expect(run.questionQuotes.isEmpty)
    }

    // MARK: Marks in a snapshot

    @Test func marksStartDrawnOnlyInAStageSnapshot() {
        #expect(MarkMotion.start(drawn: true) == 1)
        #expect(MarkMotion.start(drawn: false) == 0)
        let was = StageCheck.isRunning
        defer { StageCheck.isRunning = was }
        StageCheck.isRunning = true
        #expect(MarkMotion.startsDrawn && MarkMotion.start() == 1)
        StageCheck.isRunning = false
        #expect(!MarkMotion.startsDrawn && MarkMotion.start() == 0)
    }
}
