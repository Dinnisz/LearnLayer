//
//  VoiceMascotView.swift
//  LearnLayer
//

import SwiftUI

/// The tutor orb: eyes, glow, mic bars, trails, and short celebration cues.
struct VoiceMascotView: View {
    var frame: MascotFrame
    var isVisible = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !frame.animates || !isVisible)) { timeline in
            Canvas { context, size in
                draw(in: &context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        .frame(width: VoiceMascot.size, height: VoiceMascot.size)
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let maxRadius = min(size.width, size.height) / 2
        let breathe = frame.animates ? CGFloat(sin(time * 1.7)) : 0
        let floatY = frame.presence == .idle && frame.animates ? CGFloat(sin(time * 0.9)) * 1.5 : 0
        let shifted = CGPoint(x: center.x, y: center.y + floatY)
        let radius = maxRadius * radiusScale(breathe: breathe)

        let tint = coreTint(time: time)
        if frame.presence == .thinking {
            let glow = radius * (1.35 + 0.08 * CGFloat(sin(time * 2.4)))
            let glowRect = CGRect(x: shifted.x - glow, y: shifted.y - glow, width: glow * 2, height: glow * 2)
            context.fill(Path(ellipseIn: glowRect), with: .color(Color.accentColor.opacity(0.18)))
            for index in 0..<4 {
                let angle = time * 1.8 + Double(index) * .pi / 2
                let orbit = radius * 1.55
                let dot = CGPoint(x: shifted.x + CGFloat(cos(angle)) * orbit, y: shifted.y + CGFloat(sin(angle)) * orbit)
                context.fill(Path(ellipseIn: CGRect(x: dot.x - 2, y: dot.y - 2, width: 4, height: 4)), with: .color(Color.accentColor.opacity(0.85)))
            }
        }

        if case .mark = frame.aim, frame.animates {
            for step in 0..<3 {
                let trail = radius * (0.35 + 0.12 * CGFloat(step))
                let alpha = 0.12 - Double(step) * 0.03
                let rect = CGRect(x: shifted.x - trail, y: shifted.y - trail, width: trail * 2, height: trail * 2)
                context.fill(Path(ellipseIn: rect), with: .color(Color.accentColor.opacity(alpha)))
            }
        }

        if frame.transient == .correct {
            for spark in 0..<6 {
                let angle = time * 4 + Double(spark) * .pi / 3
                let dist = radius * (0.9 + 0.15 * CGFloat(sin(time * 6 + Double(spark))))
                let p = CGPoint(x: shifted.x + CGFloat(cos(angle)) * dist, y: shifted.y + CGFloat(sin(angle)) * dist)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(.green.opacity(0.9)))
            }
        }

        if frame.transient == .hint {
            let bulbY = shifted.y - radius - 5 + CGFloat(sin(time * 5) * 1.2)
            context.fill(Path(ellipseIn: CGRect(x: shifted.x - 3, y: bulbY - 3, width: 6, height: 6)), with: .color(.yellow.opacity(0.85)))
        }

        let hop = frame.transient == .correct && frame.animates ? CGFloat(abs(sin(time * 8))) * 2 : 0
        let shake = frame.transient == .wrong && frame.animates ? CGFloat(sin(time * 18)) * 1.2 : 0
        let coreCenter = CGPoint(x: shifted.x + shake, y: shifted.y - hop)
        let core = CGRect(x: coreCenter.x - radius, y: coreCenter.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: core), with: .color(tint))

        let ringRadius = radius + maxRadius * 0.22
        let ring = CGRect(
            x: coreCenter.x - ringRadius, y: coreCenter.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2
        )
        context.stroke(Path(ellipseIn: ring), with: .color(Color.white.opacity(0.38)), lineWidth: 1.25)

        let innerIcon = showsInnerIcon
        let face = FaceLayout(radius: radius, center: coreCenter, centered: innerIcon)
        if showsEyes {
            drawEyes(in: &context, layout: face, time: time)
        }
        if innerIcon {
            if frame.writing {
                drawWritingStroke(in: &context, layout: face, time: time)
            } else if case .mark = frame.aim {
                drawPointingIcon(in: &context, layout: face, time: time)
            } else {
                switch frame.presence {
                case .listening:
                    drawMouthBars(in: &context, layout: face, time: time, style: .equalizer)
                case .speaking:
                    drawMouthBars(in: &context, layout: face, time: time, style: .voice)
                case .idle, .thinking:
                    break
                }
            }
        }

        if case .mark = frame.aim {
            var pointer = Path()
            pointer.move(to: CGPoint(x: coreCenter.x, y: coreCenter.y + radius + 1))
            pointer.addLine(to: CGPoint(x: coreCenter.x, y: size.height - 0.5))
            context.stroke(pointer, with: .color(Color.accentColor.opacity(0.85)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
        }
    }

    private func coreTint(time: TimeInterval) -> Color {
        if frame.transient == .wrong { return Color.orange.opacity(0.92) }
        if frame.transient == .correct { return Color.green.opacity(0.88) }
        return Color.accentColor.opacity(0.92)
    }

    /// Eyes only when no equaliser, bars, pointer, or writing stroke fills the orb.
    private var showsInnerIcon: Bool {
        if frame.writing { return true }
        if case .mark = frame.aim { return true }
        switch frame.presence {
        case .listening, .speaking: return true
        case .idle, .thinking: return false
        }
    }

    private var showsEyes: Bool { !showsInnerIcon }

    /// Eyes in the upper band, or centred icons when the face is covered.
    private struct FaceLayout {
        let center: CGPoint
        let radius: CGFloat
        let eyeY: CGFloat
        let eyeSpacing: CGFloat
        let mouthBaselineY: CGFloat
        let maxBarHeight: CGFloat

        init(radius: CGFloat, center: CGPoint, centered: Bool) {
            self.center = center
            self.radius = radius
            if centered {
                eyeY = center.y
                eyeSpacing = radius * 0.34
                mouthBaselineY = center.y + radius * 0.18
                maxBarHeight = radius * 0.42
            } else {
                eyeY = center.y - radius * 0.22
                eyeSpacing = radius * 0.34
                mouthBaselineY = center.y + radius * 0.34
                maxBarHeight = radius * 0.22
            }
        }
    }

    private enum MouthBarStyle {
        case equalizer, voice
    }

    private func drawEyes(in context: inout GraphicsContext, layout: FaceLayout, time: TimeInterval) {
        let blink = frame.presence == .idle && sin(time * 0.55) > 0.96
        for side in [-1.0, 1.0] {
            let x = layout.center.x + CGFloat(side) * layout.eyeSpacing
            let height: CGFloat = blink ? 1 : (frame.expression == .focused ? 2.8 : 3.2)
            let width: CGFloat = frame.expression == .happy ? 3.4 : 2.8
            let rect = CGRect(x: x - width / 2, y: layout.eyeY - height / 2, width: width, height: height)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.95)))
        }
    }

    private func drawMouthBars(in context: inout GraphicsContext, layout: FaceLayout, time: TimeInterval, style: MouthBarStyle) {
        let level = max(frame.level, 0.12)
        let barCount = style == .equalizer ? 5 : 5
        let spread = style == .equalizer ? 2.6 : 2.8
        for index in 0..<barCount {
            let offset = CGFloat(index - barCount / 2)
            let phase = time * (style == .equalizer ? 10 : 9) + Double(index) * 0.45
            let wave = abs(sin(phase))
            let h = layout.maxBarHeight * (style == .equalizer
                ? (0.35 + CGFloat(level) * 0.65 * wave)
                : (0.3 + CGFloat(level) * 0.55 * (0.45 + 0.55 * wave)))
            let half = h / 2
            let x = layout.center.x + offset * spread
            var bar = Path()
            bar.move(to: CGPoint(x: x, y: layout.center.y - half))
            bar.addLine(to: CGPoint(x: x, y: layout.center.y + half))
            let opacity = style == .equalizer ? 0.78 : 0.9
            context.stroke(
                bar, with: .color(.white.opacity(opacity)),
                style: StrokeStyle(lineWidth: style == .equalizer ? 1.0 : 1.1, lineCap: .round)
            )
        }
    }

    private func drawWritingStroke(in context: inout GraphicsContext, layout: FaceLayout, time: TimeInterval) {
        var stroke = Path()
        stroke.move(to: CGPoint(x: layout.center.x - layout.radius * 0.4, y: layout.center.y + layout.radius * 0.05))
        stroke.addQuadCurve(
            to: CGPoint(x: layout.center.x + layout.radius * 0.42, y: layout.center.y + layout.radius * 0.08),
            control: CGPoint(x: layout.center.x, y: layout.center.y - layout.radius * 0.2)
        )
        context.stroke(
            stroke,
            with: .color(Color.white.opacity(0.82)),
            style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [2.5, 2], dashPhase: time * 12)
        )
    }

    private func drawPointingIcon(in context: inout GraphicsContext, layout: FaceLayout, time: TimeInterval) {
        let pulse = frame.animates ? CGFloat(sin(time * 3)) * 0.06 : 0
        let tip = CGPoint(x: layout.center.x, y: layout.center.y + layout.radius * (0.22 + pulse))
        var arrow = Path()
        arrow.move(to: CGPoint(x: layout.center.x, y: layout.center.y - layout.radius * 0.18))
        arrow.addLine(to: tip)
        arrow.move(to: CGPoint(x: layout.center.x - 3.2, y: layout.center.y + layout.radius * 0.08))
        arrow.addLine(to: tip)
        arrow.addLine(to: CGPoint(x: layout.center.x + 3.2, y: layout.center.y + layout.radius * 0.08))
        context.stroke(
            arrow, with: .color(.white.opacity(0.9)),
            style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)
        )
    }

    private func radiusScale(breathe: CGFloat) -> CGFloat {
        switch frame.presence {
        case .idle:
            return 0.62 + 0.08 * (breathe * 0.5 + 0.5)
        case .listening:
            return 0.48 + 0.4 * frame.level
        case .thinking:
            return 0.56 + 0.04 * CGFloat(sin(breathe))
        case .speaking:
            return 0.46 + 0.34 * frame.level
        }
    }
}

/// Light confetti over the exercise stage when an exam item is finished.
struct MascotConfettiView: View {
    var active: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !active)) { timeline in
            Canvas { context, size in
                guard active else { return }
                let time = timeline.date.timeIntervalSinceReferenceDate
                for index in 0..<28 {
                    let seed = Double(index) * 1.37
                    let x = (sin(seed + time * 0.7) * 0.5 + 0.5) * size.width
                    let y = (time * 90 + seed * 40).truncatingRemainder(dividingBy: size.height + 40) - 20
                    let color = index.isMultiple(of: 3) ? Color.accentColor : (index.isMultiple(of: 2) ? .green : .yellow)
                    let rect = CGRect(x: x, y: y, width: 4, height: 7)
                    context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(color.opacity(0.85)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
