//
//  CurveGraphView.swift
//  LearnLayer
//

import SwiftUI

/// Axes that draw themselves, then the curve traced from left to right. For
/// motion graphs a car above it moves to the same position, speeding up as
/// it goes. Dragging the curve changes the parameter; letting go replays it.
struct CurveGraphView: View {
    let graph: ExplanationScript.Graph
    let session: ExplanationSession

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate = Date()
    @State private var carStartDate = Date()
    @State private var isDragging = false

    private let axesDuration = 0.6
    private let curveDuration = 2.6

    private var parameterValue: Double { session.parameterValue }

    var body: some View {
        TimelineView(.animation(paused: isDragging)) { timeline in
            let elapsed = reduceMotion ? .infinity : timeline.date.timeIntervalSince(startDate)
            let axesProgress = min(1, max(0, elapsed / axesDuration))
            let curveProgress = min(1, max(0, (elapsed - axesDuration) / curveDuration))
            let carElapsed = reduceMotion ? .infinity : timeline.date.timeIntervalSince(carStartDate) - axesDuration
            let carProgress = isDragging ? 1 : min(1, max(0, carElapsed / curveDuration))

            VStack(spacing: 22) {
                plot(axesProgress: axesProgress, curveProgress: curveProgress)
                if graph.showsCar {
                    road(carFraction: fraction(ofY: y(atProgress: carProgress)), moving: carProgress > 0 && carProgress < 1)
                        .frame(height: 34)
                        .opacity(axesProgress)
                }
            }
        }
        .padding(24)
        .onAppear {
            startDate = Date()
            carStartDate = startDate
        }
        .onChange(of: session.runID) {
            carStartDate = Date().addingTimeInterval(-axesDuration)
        }
    }

    private func y(atProgress progress: Double) -> Double {
        graph.y(at: graph.xMin + (graph.xMax - graph.xMin) * progress, parameter: parameterValue)
    }

    private func fraction(ofY y: Double) -> Double {
        let range = graph.yRange
        return (y - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    private func road(carFraction: Double, moving: Bool) -> some View {
        GeometryReader { geometry in
            let carWidth: CGFloat = 40
            let travel = geometry.size.width - carWidth
            ZStack(alignment: .bottomLeading) {
                Rectangle()
                    .fill(Color.white.opacity(0.85))
                    .frame(height: 1.5)
                HStack(spacing: 4) {
                    // Speed lines behind the car while it moves.
                    VStack(alignment: .trailing, spacing: 3) {
                        Capsule().frame(width: 14, height: 1.5)
                        Capsule().frame(width: 20, height: 1.5)
                        Capsule().frame(width: 10, height: 1.5)
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .opacity(moving ? 1 : 0)
                    Image(systemName: "car.side")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(.white)
                        .scaleEffect(x: -1)
                        .frame(width: carWidth)
                }
                .offset(x: travel * min(1, max(0, carFraction)) - 24, y: -3)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private func plot(axesProgress: Double, curveProgress: Double) -> some View {
        GeometryReader { geometry in
            // Room above for the y label and arrow, to the right for the x label.
            let plot = CGRect(x: 14, y: 32, width: geometry.size.width - 52, height: geometry.size.height - 42)
            let mapping = PlotMapping(graph: graph, plot: plot)
            ZStack(alignment: .topLeading) {
                AxesShape(plot: plot, xAxisY: mapping.point(x: graph.xMin, y: 0).y)
                    .trim(from: 0, to: axesProgress)
                    .stroke(.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                CurveShape(graph: graph, parameterValue: parameterValue, mapping: mapping, upTo: curveProgress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                Text(verbatim: graph.yLabel)
                    .font(.system(size: 20, design: .serif).italic())
                    .foregroundStyle(.white)
                    .position(x: plot.minX, y: plot.minY - 18)
                    .opacity(axesProgress)
                Text(verbatim: graph.xLabel)
                    .font(.system(size: 20, design: .serif).italic())
                    .foregroundStyle(.white)
                    .position(x: plot.maxX + 22, y: mapping.point(x: graph.xMax, y: 0).y)
                    .opacity(axesProgress)
                if let parameter = graph.parameter {
                    Text(verbatim: parameter.name + " = " + parameterValue.formatted(.number.precision(.fractionLength(1))))
                        .font(.system(size: 17, design: .serif).italic().monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                        .position(x: plot.minX + 56, y: plot.minY + 8)
                        .opacity(curveProgress >= 1 ? 1 : 0)
                }
            }
            .contentShape(Rectangle())
            .gesture(dragToChangeParameter(with: mapping), including: canDrag(curveProgress) ? .all : .subviews)
            .onHover { inside in
                if inside, canDrag(curveProgress) { NSCursor.openHand.push() } else { NSCursor.pop() }
            }
        }
    }

    private func canDrag(_ curveProgress: Double) -> Bool {
        graph.parameter != nil && curveProgress >= 1
    }

    /// Moves the curve so it passes under the pointer, which sets the parameter.
    private func dragToChangeParameter(with mapping: PlotMapping) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                isDragging = true
                let point = mapping.value(at: value.location)
                // Near the start every curve passes through the same point, so
                // read the drag a little way along the x axis.
                let x = max(point.x, graph.xMin + (graph.xMax - graph.xMin) * 0.35)
                if let newValue = graph.parameterValue(through: x, y: point.y) {
                    session.setParameterValue(newValue)
                }
            }
            .onEnded { _ in
                isDragging = false
                session.replayCar()
            }
    }
}

/// Converts between graph values and points in the plot.
struct PlotMapping {
    let graph: ExplanationScript.Graph
    let plot: CGRect

    func point(x: Double, y: Double) -> CGPoint {
        let range = graph.yRange
        let fx = (x - graph.xMin) / (graph.xMax - graph.xMin)
        let fy = (y - range.lowerBound) / (range.upperBound - range.lowerBound)
        return CGPoint(x: plot.minX + plot.width * fx, y: plot.maxY - plot.height * min(1, max(0, fy)))
    }

    func value(at point: CGPoint) -> (x: Double, y: Double) {
        let range = graph.yRange
        let fx = Double((point.x - plot.minX) / plot.width)
        let fy = Double((plot.maxY - point.y) / plot.height)
        return (graph.xMin + (graph.xMax - graph.xMin) * fx, range.lowerBound + (range.upperBound - range.lowerBound) * fy)
    }
}

/// Both axes with arrowheads, as one path so `trim` draws them in order:
/// up the y axis, then along the x axis.
struct AxesShape: Shape {
    let plot: CGRect
    let xAxisY: CGFloat

    func path(in rect: CGRect) -> Path {
        let head: CGFloat = 7
        var path = Path()
        path.move(to: CGPoint(x: plot.minX, y: plot.maxY))
        path.addLine(to: CGPoint(x: plot.minX, y: plot.minY - 6))
        path.move(to: CGPoint(x: plot.minX - head * 0.7, y: plot.minY - 6 + head))
        path.addLine(to: CGPoint(x: plot.minX, y: plot.minY - 6))
        path.addLine(to: CGPoint(x: plot.minX + head * 0.7, y: plot.minY - 6 + head))
        path.move(to: CGPoint(x: plot.minX, y: xAxisY))
        path.addLine(to: CGPoint(x: plot.maxX + 14, y: xAxisY))
        path.move(to: CGPoint(x: plot.maxX + 14 - head, y: xAxisY - head * 0.7))
        path.addLine(to: CGPoint(x: plot.maxX + 14, y: xAxisY))
        path.addLine(to: CGPoint(x: plot.maxX + 14 - head, y: xAxisY + head * 0.7))
        return path
    }
}

/// The curve from xMin up to `upTo` of the domain.
struct CurveShape: Shape {
    let graph: ExplanationScript.Graph
    let parameterValue: Double
    let mapping: PlotMapping
    let upTo: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard upTo > 0 else { return path }
        let samples = 80
        for index in 0...samples {
            let x = graph.xMin + (graph.xMax - graph.xMin) * upTo * Double(index) / Double(samples)
            let point = mapping.point(x: x, y: graph.y(at: x, parameter: parameterValue))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}
