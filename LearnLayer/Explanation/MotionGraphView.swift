//
//  MotionGraphView.swift
//  LearnLayer
//

import SwiftUI

/// Axes that draw themselves, then the position curve x(t) traced over time
/// while a car above it moves to the same position, speeding up as it goes.
/// Dragging the curve changes a; letting go drives the car again.
struct MotionGraphView: View {
    let motion: ExplanationScript.Motion
    let session: ExplanationSession

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate = Date()
    @State private var carStartDate = Date()
    @State private var isDragging = false

    private let axesDuration = 0.6
    private let curveDuration = 2.6

    private var acceleration: Double { session.acceleration }

    var body: some View {
        TimelineView(.animation(paused: isDragging)) { timeline in
            let elapsed = reduceMotion ? .infinity : timeline.date.timeIntervalSince(startDate)
            let axesProgress = min(1, max(0, elapsed / axesDuration))
            let curveProgress = min(1, max(0, (elapsed - axesDuration) / curveDuration))
            let carElapsed = reduceMotion ? .infinity : timeline.date.timeIntervalSince(carStartDate) - axesDuration
            let carProgress = isDragging ? 1 : min(1, max(0, carElapsed / curveDuration))
            let position = motion.position(at: carProgress * motion.duration, a: acceleration)

            VStack(spacing: 18) {
                road(carFraction: position / motion.maxPosition)
                    .frame(height: 34)
                graph(axesProgress: axesProgress, curveProgress: curveProgress)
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
                Text(verbatim: "a = " + acceleration.formatted(.number.precision(.fractionLength(1))))
                    .font(.system(size: 15, design: .serif).italic().monospacedDigit())
                    .foregroundStyle(Color.accentColor)
                    .position(x: plot.minX + 48, y: plot.minY + 8)
                    .opacity(curveProgress >= 1 ? 1 : 0)
            }
            .contentShape(Rectangle())
            .gesture(dragToChangeAcceleration(in: plot), including: curveProgress >= 1 ? .all : .subviews)
            .onHover { inside in
                if inside, curveProgress >= 1 { NSCursor.openHand.push() } else { NSCursor.pop() }
            }
        }
    }

    /// Moves the curve so it passes under the pointer, which sets a.
    private func dragToChangeAcceleration(in plot: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                isDragging = true
                let t = max(0.35, (value.location.x - plot.minX) / plot.width) * motion.duration
                let fraction = (plot.maxY - value.location.y) / plot.height
                let x = Double(fraction) * motion.maxPosition
                session.setAcceleration(2 * (x - motion.x0 - motion.v0 * t) / (t * t))
            }
            .onEnded { _ in
                isDragging = false
                session.replayCar()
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
