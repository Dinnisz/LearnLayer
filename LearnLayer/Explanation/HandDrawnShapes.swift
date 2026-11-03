//
//  HandDrawnShapes.swift
//  LearnLayer
//

import SwiftUI

/// A loose loop around a rectangle, like a teacher circling something with a pen.
/// Animate it with `.trim(from: 0, to: progress)`.
struct HandDrawnCircle: Shape {
    /// 2 draws an ellipse; higher fills out the corners (see `PenRing.points`).
    var roundness: Double = 2

    func path(in rect: CGRect) -> Path {
        let box = MarkRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
        var path = Path()
        for (index, point) in PenRing.points(in: box, roundness: roundness).enumerated() {
            let location = CGPoint(x: point.x, y: point.y)
            if index == 0 { path.move(to: location) } else { path.addLine(to: location) }
        }
        return path
    }
}

/// A steady pen stroke just under a rectangle, from a little before its start to a little past its end:
/// the faint rise and sag keep it hand-drawn without sloping away from the words.
struct HandDrawnUnderline: Shape {
    static let lineWidth: CGFloat = 2.5
    /// How far the stroke runs past each end of the rectangle.
    static let overshoot: CGFloat = 2
    /// The gap between the rectangle's bottom and the stroke's middle.
    static let drop: CGFloat = 2

    func path(in rect: CGRect) -> Path {
        let y = rect.maxY + Self.drop
        let start = rect.minX - Self.overshoot, end = rect.maxX + Self.overshoot
        var path = Path()
        path.move(to: CGPoint(x: start, y: y + 0.4))
        path.addCurve(
            to: CGPoint(x: end, y: y - 0.3),
            control1: CGPoint(x: start + (end - start) * 0.35, y: y - 0.6),
            control2: CGPoint(x: start + (end - start) * 0.7, y: y + 0.6)
        )
        return path
    }
}

/// Where a mark's appearing animation starts. A stage snapshot taken through a window
/// (`StageCheck`, `-viaWindow`) blocks the main thread between its layout passes, so an animation
/// begun in `onAppear` never advances and the mark would be captured at nothing: snapshots start drawn.
enum MarkMotion {
    static var startsDrawn: Bool {
        #if DEBUG
        StageCheck.isRunning
        #else
        false
        #endif
    }

    /// The first value of an appearing mark's progress or opacity.
    static func start(drawn: Bool = startsDrawn) -> CGFloat { drawn ? 1 : 0 }
}

/// Draws one mark progressively, or fades it in when Reduce Motion is on.
struct HandDrawnMark: View {
    let style: ExplanationScript.Mark.Style
    let rect: CGRect
    var color: Color = .white
    var delay: Double = 0
    /// For `.circle`: 2 is an ellipse, higher fills out its corners.
    var roundness: Double = 2

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = MarkMotion.start()

    var body: some View {
        shape
            .trim(from: 0, to: reduceMotion ? 1 : progress)
            .stroke(color, style: StrokeStyle(lineWidth: style == .underline ? HandDrawnUnderline.lineWidth : CGFloat(PenRing.lineWidth), lineCap: .round, lineJoin: .round))
            .opacity(reduceMotion ? progress : 1)
            .onAppear {
                withAnimation((reduceMotion ? Animation.easeIn(duration: 0.25) : .easeInOut(duration: 0.6)).delay(delay)) {
                    progress = 1
                }
            }
    }

    private var shape: AnyShape {
        switch style {
        case .circle: AnyShape(HandDrawnCircle(roundness: roundness).path(in: rect))
        case .underline: AnyShape(HandDrawnUnderline().path(in: rect))
        }
    }
}
