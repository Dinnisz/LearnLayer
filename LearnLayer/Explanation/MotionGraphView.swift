//
//  MotionGraphView.swift
//  LearnLayer
//

import SwiftUI

/// Axes that draw themselves, then the position curve x(t) traced over time
/// while a car above it moves to the same position, speeding up as it goes.
struct MotionGraphView: View {
    let motion: ExplanationScript.Motion
    let acceleration: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate = Date()

    private let axesDuration = 0.6
    private let curveDuration = 2.6

    var body: some View {
        TimelineView(.animation) { timeline in
            let elapsed = reduceMotion ? .infinity : timeline.date.timeIntervalSince(startDate)
            let axesProgress = min(1, max(0, elapsed / axesDuration))
            let curveProgress = min(1, max(0, (elapsed - axesDuration) / curveDuration))
            let time = curveProgress * motion.duration
            let position = motion.position(at: time, a: acceleration)

            VStack(spacing: 18) {
                road(carFraction: position / motion.maxPosition)
                    .frame(height: 34)
                graph(axesProgress: axesProgress, curveProgress: curveProgress)
            }
        }
        .padding(24)
        .onAppear { startDate = Date() }
    }

    private func road(carFraction: Double) -> some View {
        GeometryReader { geometry in
            let carWidth: CGFloat = 34
            let travel = geometry.size.width - carWidth
            ZStack(alignment: .bottomLeading) {
                Rectangle()
                    .fill(Color.black.opacity(0.25))
                    .frame(height: 1)
                Image(systemName: "car.side.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.black)
                    .scaleEffect(x: -1)
                    .frame(width: carWidth)
                    .offset(x: travel * min(1, max(0, carFraction)), y: -2)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private func graph(axesProgress: Double, curveProgress: Double) -> some View {
        GeometryReader { geometry in
            let plot = CGRect(origin: .zero, size: geometry.size).insetBy(dx: 14, dy: 10)
            ZStack(alignment: .topLeading) {
                AxesShape(plot: plot)
                    .trim(from: 0, to: axesProgress)
                    .stroke(.black, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                PositionCurve(motion: motion, acceleration: acceleration, plot: plot, upTo: curveProgress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                Text(verbatim: "x")
                    .font(.system(size: 15, design: .serif).italic())
                    .foregroundStyle(.black)
                    .position(x: plot.minX - 4, y: plot.minY - 2)
                    .opacity(axesProgress)
                Text(verbatim: "t")
                    .font(.system(size: 15, design: .serif).italic())
                    .foregroundStyle(.black)
                    .position(x: plot.maxX + 4, y: plot.maxY + 12)
                    .opacity(axesProgress)
            }
        }
    }
}

/// Vertical then horizontal axis, drawn as one stroke so `trim` draws both.
struct AxesShape: Shape {
    let plot: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: plot.minX, y: plot.minY + 8))
        path.addLine(to: CGPoint(x: plot.minX, y: plot.maxY))
        path.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY))
        return path
    }
}

/// x(t) from t = 0 up to `upTo` of the duration, in the plot's coordinates.
struct PositionCurve: Shape {
    let motion: ExplanationScript.Motion
    let acceleration: Double
    let plot: CGRect
    let upTo: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard upTo > 0 else { return path }
        let samples = 80
        for index in 0...samples {
            let t = motion.duration * upTo * Double(index) / Double(samples)
            let point = self.point(at: t)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    func point(at t: Double) -> CGPoint {
        let x = plot.minX + plot.width * t / motion.duration
        let fraction = motion.position(at: t, a: acceleration) / motion.maxPosition
        return CGPoint(x: x, y: plot.maxY - plot.height * min(1, max(0, fraction)))
    }
}
