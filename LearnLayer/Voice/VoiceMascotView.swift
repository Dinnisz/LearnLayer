//
//  VoiceMascotView.swift
//  LearnLayer
//

import SwiftUI

/// What the body looks like right now, eased between poses.
struct MascotLook: Equatable {
    var morph: MascotMorph
    var scale: Double
    /// The orb's radius as a share of the body's half-width, eased.
    var radiusFactor: Double
    /// 0...1 how much the body is idle (floating) and how much it is thinking (glowing).
    var idle: Double
    var thinking: Double
    /// 0...1 how green and how orange the body is.
    var good: Double
    var bad: Double
    /// Seconds since the feedback cue started, or nil when there is none.
    var cueAge: Double?
}

/// The smoothing behind `MascotLook`: the shape, size and colour ease to their targets
/// instead of snapping, and the age of a feedback cue is counted from when it first shows.
/// A `blend` is a morph the caller already eased (the demo pass); it is drawn as given.
final class MascotBodyState {
    private var shape = SmoothMorph(.settled(on: .orb))
    private var scale = SmoothValue(1)
    private var radiusFactor = SmoothValue(0.7)
    private var idle = SmoothValue(0)
    private var thinking = SmoothValue(0)
    private var good = SmoothValue(0)
    private var bad = SmoothValue(0)
    private var lastTime: Double?
    private var primed = false
    private var cue: MascotTransient?
    private var cueStart = 0.0

    func advance(frame: MascotFrame, time: Double, blend: MascotMorph? = nil) -> MascotLook {
        let morphGoal = (blend ?? MascotMorph.settled(on: frame.shape)).normalized
        let scaleGoal = VoiceMascot.bodyScale(for: frame)
        let breathe = frame.animates ? sin(time * 1.7) : 0
        let radiusGoal = VoiceMascot.radiusFactor(presence: frame.presence, level: frame.level, breathe: breathe)
        let idleGoal = frame.presence == .idle ? 1.0 : 0.0
        let thinkingGoal = frame.presence == .thinking ? 1.0 : 0.0
        let goodGoal = frame.transient == .correct ? 1.0 : 0.0
        let badGoal = frame.transient == .wrong ? 1.0 : 0.0
        if frame.transient != cue {
            cue = frame.transient
            cueStart = time
        }
        let dt = lastTime.map { min(max(time - $0, 0), 0.05) } ?? 0
        lastTime = time
        if !primed || !frame.animates {
            primed = true
            shape = SmoothMorph(morphGoal)
            scale = SmoothValue(scaleGoal)
            radiusFactor = SmoothValue(radiusGoal)
            idle = SmoothValue(idleGoal)
            thinking = SmoothValue(thinkingGoal)
            good = SmoothValue(goodGoal)
            bad = SmoothValue(badGoal)
        } else if dt > 0 {
            if blend != nil {
                shape = SmoothMorph(morphGoal)
            } else {
                shape.advance(toward: morphGoal, dt: dt)
            }
            scale.advance(toward: scaleGoal, smoothTime: 0.4, dt: dt)
            // The voice level jitters and each presence has its own size: ease both.
            radiusFactor.advance(toward: radiusGoal, smoothTime: 0.14, dt: dt)
            idle.advance(toward: idleGoal, smoothTime: 0.3, dt: dt)
            thinking.advance(toward: thinkingGoal, smoothTime: 0.25, dt: dt)
            good.advance(toward: goodGoal, smoothTime: 0.08, dt: dt)
            bad.advance(toward: badGoal, smoothTime: 0.08, dt: dt)
        }
        return MascotLook(
            morph: shape.value,
            scale: scale.value,
            radiusFactor: radiusFactor.value,
            idle: min(1, max(0, idle.value)),
            thinking: min(1, max(0, thinking.value)),
            good: min(1, max(0, good.value)),
            bad: min(1, max(0, bad.value)),
            cueAge: frame.transient != nil && frame.animates ? max(0, time - cueStart) : nil
        )
    }
}

/// The tutor: an orb with eyes and a voice that morphs into a pen to write and underline,
/// and into an arrow to point, and back. Feedback is a colour and a small movement.
struct VoiceMascotView: View {
    var frame: MascotFrame
    var isVisible = true
    /// An outline blend the caller already eased. Nil morphs toward `frame.shape`.
    var blend: MascotMorph? = nil

    @State private var bodyState = MascotBodyState()

    /// Room round the body for confetti and the bulb. The layout size stays `VoiceMascot.size`.
    private static let canvasSide = VoiceMascot.size * 5

    var body: some View {
        Color.clear
            .frame(width: VoiceMascot.size, height: VoiceMascot.size)
            .overlay {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !frame.animates || !isVisible)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    let look = bodyState.advance(frame: frame, time: time, blend: blend)
                    Canvas { context, size in
                        draw(in: &context, size: size, time: time, look: look)
                    }
                    .frame(width: Self.canvasSide, height: Self.canvasSide)
                    .allowsHitTesting(false)
                }
            }
            .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, look: MascotLook) {
        let unit = CGFloat(VoiceMascot.size / 28)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let maxRadius = CGFloat(VoiceMascot.size / 2)
        let animates = frame.animates
        let floatY = animates ? CGFloat(sin(time * 0.9) * look.idle) * 1.5 * unit : 0
        let shifted = CGPoint(x: center.x, y: center.y + floatY)
        let scale = CGFloat(look.scale)
        let orbRadius = maxRadius * CGFloat(look.radiusFactor) * scale
        let shapeRadius = maxRadius * 0.9 * scale
        let orbWeight = CGFloat(look.morph.orb)
        let halo = maxRadius * 0.22 * scale
        // The outline keeps a full radius, and the fill eases out to the white ring
        // instead of sitting small inside it.
        let radius = CGFloat(MascotShapes.bodyRadius(
            orbRadius: Double(orbRadius), shapeRadius: Double(shapeRadius), halo: Double(halo), morph: look.morph
        ))

        let age = look.cueAge
        let hop = age.map { CGFloat(MascotKinematics.hop(age: $0)) * unit } ?? 0
        let shake = age.map { CGFloat(MascotKinematics.shake(age: $0)) * unit } ?? 0
        let coreCenter = CGPoint(x: shifted.x + shake, y: shifted.y - hop)

        let glowMix = CGFloat(look.thinking) * orbWeight
        if glowMix > 0.01 {
            let glow = radius * (1.35 + 0.08 * CGFloat(sin(time * 2.4)))
            let glowRect = CGRect(x: coreCenter.x - glow, y: coreCenter.y - glow, width: glow * 2, height: glow * 2)
            context.fill(Path(ellipseIn: glowRect), with: .color(Color.accentColor.opacity(0.18 * Double(glowMix))))
            for index in 0..<4 {
                let angle = time * 1.8 + Double(index) * .pi / 2
                let orbit = radius * 1.55
                let dot = CGPoint(x: coreCenter.x + CGFloat(cos(angle)) * orbit, y: coreCenter.y + CGFloat(sin(angle)) * orbit)
                let side = 4 * unit
                context.fill(
                    Path(ellipseIn: CGRect(x: dot.x - side / 2, y: dot.y - side / 2, width: side, height: side)),
                    with: .color(Color.accentColor.opacity(0.85 * Double(glowMix)))
                )
            }
        }

        if frame.transient == .correct, let age {
            drawConfetti(in: &context, origin: coreCenter, age: age, unit: unit)
        }

        drawBody(in: &context, center: coreCenter, radius: radius, look: look, time: time, unit: unit)

        if orbWeight > 0.01 {
            var faceContext = context
            faceContext.opacity = Double(orbWeight)
            let bare = orbRadius * orbWeight + shapeRadius * (1 - orbWeight)
            let ringRadius = bare + halo * orbWeight
            let ring = CGRect(
                x: coreCenter.x - ringRadius, y: coreCenter.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2
            )
            faceContext.stroke(Path(ellipseIn: ring), with: .color(Color.white.opacity(0.38)), lineWidth: 1.25 * unit)

            let innerIcon = showsInnerIcon
            let face = FaceLayout(radius: radius, center: coreCenter, centered: innerIcon)
            if !innerIcon {
                drawEyes(in: &faceContext, layout: face, time: time, unit: unit)
            } else if frame.writing {
                drawWritingStroke(in: &faceContext, layout: face, time: time, unit: unit)
            } else if case .mark = frame.aim {
                drawPointingIcon(in: &faceContext, layout: face, time: time, unit: unit)
            } else {
                switch frame.presence {
                case .listening:
                    drawMouthBars(in: &faceContext, layout: face, time: time, style: .equalizer, unit: unit)
                case .speaking:
                    drawMouthBars(in: &faceContext, layout: face, time: time, style: .voice, unit: unit)
                case .idle, .thinking:
                    break
                }
            }
        }

        if frame.transient == .hint, let age {
            drawBulb(in: &context, above: coreCenter, radius: radius, age: age, time: time, unit: unit)
        }
    }

    /// The orb as a circle, or the morphed outline while it is part pen or part arrow.
    private func drawBody(
        in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, look: MascotLook, time: TimeInterval, unit: CGFloat
    ) {
        let body: Path
        if look.morph.isShaped {
            // A pen in the hand wobbles a little, about its nib so the nib stays on the ink.
            let jiggle = frame.animates ? sin(time * 13) * 0.05 * look.morph.pen : 0
            let nib = MascotShapes.tip(of: .pen)
            let outline = MascotShapes.covering(look.morph).map { point in
                let turned = MascotShapes.rotated(MascotPoint(x: point.x - nib.x, y: point.y - nib.y), by: jiggle)
                return MascotPoint(x: turned.x + nib.x, y: turned.y + nib.y)
            }
            var path = Path()
            for (index, point) in outline.enumerated() {
                let location = CGPoint(x: center.x + CGFloat(point.x) * radius, y: center.y + CGFloat(point.y) * radius)
                if index == 0 { path.move(to: location) } else { path.addLine(to: location) }
            }
            path.closeSubpath()
            body = path
        } else {
            body = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        context.fill(body, with: .color(Color.accentColor.opacity(0.92)))
        if look.good > 0.001 { context.fill(body, with: .color(Color.green.opacity(0.88 * look.good))) }
        if look.bad > 0.001 { context.fill(body, with: .color(Color.orange.opacity(0.92 * look.bad))) }

        if look.morph.pen > 0.05 {
            // A light band across the barrel, leaning with the pen, away from the nib.
            let wobble = frame.animates ? sin(time * 13) * 0.05 * look.morph.pen : 0
            let nib = MascotShapes.tip(of: .pen)
            func onBarrel(_ x: Double) -> MascotPoint {
                let leaned = MascotShapes.rotated(MascotPoint(x: x, y: -0.50), by: MascotShapes.penTilt)
                let turned = MascotShapes.rotated(MascotPoint(x: leaned.x - nib.x, y: leaned.y - nib.y), by: wobble)
                return MascotPoint(x: turned.x + nib.x, y: turned.y + nib.y)
            }
            let left = onBarrel(-0.22)
            let right = onBarrel(0.22)
            var cut = Path()
            cut.move(to: CGPoint(x: center.x + CGFloat(left.x) * radius, y: center.y + CGFloat(left.y) * radius))
            cut.addLine(to: CGPoint(x: center.x + CGFloat(right.x) * radius, y: center.y + CGFloat(right.y) * radius))
            var penContext = context
            penContext.opacity = look.morph.pen
            penContext.stroke(cut, with: .color(Color.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1.2 * unit, lineCap: .round))
        }
    }

    private func drawConfetti(in context: inout GraphicsContext, origin: CGPoint, age: Double, unit: CGFloat) {
        let tones: [Color] = [.accentColor, .green, .yellow, .white]
        for piece in MascotConfetti.particles(age: age) {
            var layer = context
            layer.opacity = piece.alpha
            layer.translateBy(x: origin.x + CGFloat(piece.x) * unit, y: origin.y + CGFloat(piece.y) * unit)
            layer.rotate(by: .radians(piece.rotation))
            let rect = CGRect(x: -2 * unit, y: -3.5 * unit, width: 4 * unit, height: 7 * unit)
            layer.fill(Path(roundedRect: rect, cornerRadius: unit), with: .color(tones[piece.tone % tones.count]))
        }
    }

    private func drawBulb(
        in context: inout GraphicsContext, above center: CGPoint, radius: CGFloat, age: Double, time: TimeInterval, unit: CGFloat
    ) {
        let pop = CGFloat(MascotKinematics.bulb(age: age))
        guard pop > 0.01 else { return }
        let glow = frame.animates ? 0.8 + 0.2 * sin(time * 5) : 1
        let bulbCenter = CGPoint(x: center.x, y: center.y - radius - 9 * unit * pop)
        let glass = 4.6 * unit * pop
        var layer = context
        layer.opacity = Double(pop)
        let halo = glass * 2.1
        layer.fill(
            Path(ellipseIn: CGRect(x: bulbCenter.x - halo, y: bulbCenter.y - halo, width: halo * 2, height: halo * 2)),
            with: .color(Color.yellow.opacity(0.22 * glow))
        )
        layer.fill(
            Path(ellipseIn: CGRect(x: bulbCenter.x - glass, y: bulbCenter.y - glass, width: glass * 2, height: glass * 2)),
            with: .color(Color.yellow.opacity(0.95))
        )
        let base = CGRect(x: bulbCenter.x - glass * 0.55, y: bulbCenter.y + glass * 0.85, width: glass * 1.1, height: glass * 0.6)
        layer.fill(Path(roundedRect: base, cornerRadius: unit * 0.6), with: .color(Color.white.opacity(0.85)))
        for step in 0..<5 {
            let angle = (-150.0 + Double(step) * 30) * .pi / 180
            var ray = Path()
            ray.move(to: CGPoint(x: bulbCenter.x + CGFloat(cos(angle)) * glass * 1.5, y: bulbCenter.y + CGFloat(sin(angle)) * glass * 1.5))
            ray.addLine(to: CGPoint(x: bulbCenter.x + CGFloat(cos(angle)) * glass * 2.0, y: bulbCenter.y + CGFloat(sin(angle)) * glass * 2.0))
            layer.stroke(ray, with: .color(Color.yellow.opacity(0.8 * glow)), style: StrokeStyle(lineWidth: 1.1 * unit, lineCap: .round))
        }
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

    private func drawEyes(in context: inout GraphicsContext, layout: FaceLayout, time: TimeInterval, unit: CGFloat) {
        // Blinks every few seconds. While thinking the eyes glance up and about.
        let shut = frame.animates ? CGFloat(MascotKinematics.blink(at: time)) : 0
        let thinking = frame.presence == .thinking
        let glanceX = thinking && frame.animates ? CGFloat(sin(time * 1.1)) * 1.2 * unit : 0
        let glanceY = thinking ? -1.4 * unit : 0
        for side in [-1.0, 1.0] {
            let x = layout.center.x + CGFloat(side) * layout.eyeSpacing + glanceX
            let open: CGFloat = (frame.expression == .focused ? 2.8 : 3.2) * unit
            let height = max(1 * unit, open * (1 - 0.92 * shut))
            let width: CGFloat = (frame.expression == .happy ? 3.4 : 2.8) * unit
            let rect = CGRect(x: x - width / 2, y: layout.eyeY + glanceY - height / 2, width: width, height: height)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.95)))
        }
    }

    private func drawMouthBars(
        in context: inout GraphicsContext, layout: FaceLayout, time: TimeInterval, style: MouthBarStyle, unit: CGFloat
    ) {
        let level = max(frame.level, 0.12)
        let barCount = 5
        let spread = (style == .equalizer ? 2.6 : 2.8) * unit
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
                style: StrokeStyle(lineWidth: (style == .equalizer ? 1.0 : 1.1) * unit, lineCap: .round)
            )
        }
    }

    private func drawWritingStroke(in context: inout GraphicsContext, layout: FaceLayout, time: TimeInterval, unit: CGFloat) {
        var stroke = Path()
        stroke.move(to: CGPoint(x: layout.center.x - layout.radius * 0.4, y: layout.center.y + layout.radius * 0.05))
        stroke.addQuadCurve(
            to: CGPoint(x: layout.center.x + layout.radius * 0.42, y: layout.center.y + layout.radius * 0.08),
            control: CGPoint(x: layout.center.x, y: layout.center.y - layout.radius * 0.2)
        )
        context.stroke(
            stroke,
            with: .color(Color.white.opacity(0.82)),
            style: StrokeStyle(lineWidth: 1.4 * unit, lineCap: .round, dash: [2.5 * unit, 2 * unit], dashPhase: time * 12)
        )
    }

    private func drawPointingIcon(in context: inout GraphicsContext, layout: FaceLayout, time: TimeInterval, unit: CGFloat) {
        let pulse = frame.animates ? CGFloat(sin(time * 3)) * 0.06 : 0
        let tip = CGPoint(x: layout.center.x, y: layout.center.y + layout.radius * (0.22 + pulse))
        var arrow = Path()
        arrow.move(to: CGPoint(x: layout.center.x, y: layout.center.y - layout.radius * 0.18))
        arrow.addLine(to: tip)
        arrow.move(to: CGPoint(x: layout.center.x - 3.2 * unit, y: layout.center.y + layout.radius * 0.08))
        arrow.addLine(to: tip)
        arrow.addLine(to: CGPoint(x: layout.center.x + 3.2 * unit, y: layout.center.y + layout.radius * 0.08))
        context.stroke(
            arrow, with: .color(.white.opacity(0.9)),
            style: StrokeStyle(lineWidth: 1.3 * unit, lineCap: .round, lineJoin: .round)
        )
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
