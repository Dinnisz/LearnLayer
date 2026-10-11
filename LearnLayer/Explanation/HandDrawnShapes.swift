//
//  HandDrawnShapes.swift
//  LearnLayer
//

import SwiftUI

/// A loose loop around a rectangle, like a teacher circling something with a pen.
/// Animate it with `.trim(from: 0, to: progress)`.
struct HandDrawnCircle: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radiusX = rect.width / 2 + 3
        let radiusY = rect.height / 2 + 2
        let start = -0.65 * Double.pi
        let sweep = 2.18 * Double.pi
        let samples = 72
        var path = Path()
        for index in 0...samples {
            let fraction = Double(index) / Double(samples)
            let angle = start + sweep * fraction
            // Slight wobble and a loop that does not quite close on itself.
            let wobble = 1 + 0.045 * sin(angle * 3 + 0.7) + 0.05 * fraction
            let point = CGPoint(
                x: center.x + radiusX * CGFloat(wobble * cos(angle)),
                y: center.y + radiusY * CGFloat(wobble * sin(angle))
            )
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

/// A slightly uneven stroke under a rectangle.
struct HandDrawnUnderline: Shape {
    func path(in rect: CGRect) -> Path {
        let y = rect.maxY + 3
        var path = Path()
        path.move(to: CGPoint(x: rect.minX - 3, y: y + 1.5))
        path.addCurve(
            to: CGPoint(x: rect.maxX + 4, y: y - 1),
            control1: CGPoint(x: rect.minX + rect.width * 0.35, y: y - 1.5),
            control2: CGPoint(x: rect.minX + rect.width * 0.7, y: y + 2)
        )
        return path
    }
}

/// Draws one mark progressively, or fades it in when Reduce Motion is on.
struct HandDrawnMark: View {
    let style: ExplanationScript.Mark.Style
    let rect: CGRect
    var color: Color = .white
    var delay: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        shape
            .trim(from: 0, to: reduceMotion ? 1 : progress)
            .stroke(color, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            .opacity(reduceMotion ? progress : 1)
            .onAppear {
                withAnimation((reduceMotion ? Animation.easeIn(duration: 0.25) : .easeInOut(duration: 0.6)).delay(delay)) {
                    progress = 1
                }
            }
    }

    private var shape: AnyShape {
        switch style {
        case .circle: AnyShape(HandDrawnCircle().path(in: rect))
        case .underline: AnyShape(HandDrawnUnderline().path(in: rect))
        }
    }
}
