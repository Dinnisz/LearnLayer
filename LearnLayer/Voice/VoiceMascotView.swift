//
//  VoiceMascotView.swift
//  LearnLayer
//

import SwiftUI

/// A small light on the dark voice panel. It breathes, pulses, swirls, or
/// follows the voice, and a line points at the mark it is explaining.
struct VoiceMascotView: View {
    var frame: MascotFrame

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !frame.animates)) { timeline in
            Canvas { context, size in
                draw(in: &context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let maxRadius = min(size.width, size.height) / 2
        let breathe = frame.animates ? CGFloat(sin(time * 1.7)) : 0
        let radius = maxRadius * radiusScale(breathe: breathe)
        let core = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: core), with: .color(Color.accentColor.opacity(0.92)))

        let ringRadius = radius + maxRadius * 0.22
        let ring = CGRect(
            x: center.x - ringRadius, y: center.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2
        )
        context.stroke(Path(ellipseIn: ring), with: .color(Color.white.opacity(0.38)), lineWidth: 1.25)

        if frame.presence == .thinking {
            var arc = Path()
            let start = frame.animates ? time * 2.2 : -0.6
            arc.addArc(
                center: center, radius: ringRadius,
                startAngle: .radians(start), endAngle: .radians(start + 1.7), clockwise: false
            )
            context.stroke(arc, with: .color(Color.accentColor), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }

        if frame.presence == .speaking {
            let height = maxRadius * (0.25 + 0.85 * frame.level)
            for index in -1...1 {
                let x = center.x + CGFloat(index) * 4.5
                var bar = Path()
                bar.move(to: CGPoint(x: x, y: center.y - height / 2))
                bar.addLine(to: CGPoint(x: x, y: center.y + height / 2))
                context.stroke(bar, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        }

        if case .mark = frame.aim {
            var pointer = Path()
            pointer.move(to: CGPoint(x: center.x, y: center.y + radius + 1))
            pointer.addLine(to: CGPoint(x: center.x, y: size.height - 0.5))
            context.stroke(pointer, with: .color(Color.accentColor.opacity(0.85)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
        }
    }

    private func radiusScale(breathe: CGFloat) -> CGFloat {
        switch frame.presence {
        case .idle:
            return 0.62 + 0.08 * (breathe * 0.5 + 0.5)
        case .listening:
            return 0.48 + 0.4 * frame.level
        case .thinking:
            return 0.56
        case .speaking:
            return 0.46 + 0.34 * frame.level
        }
    }
}
