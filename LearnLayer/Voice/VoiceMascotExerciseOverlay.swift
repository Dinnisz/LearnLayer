//
//  VoiceMascotExerciseOverlay.swift
//  LearnLayer
//

import SwiftUI

/// The tutor on the exercise stage. It rests, small, beside the open explanation (in a
/// corner when there is none, or once dragged there) and breathes; when a mark is
/// explained it travels to it, a pen that follows the line or an arrow that points, and
/// then goes back. A solution step with a part in the figure sends it there too, as an
/// arrow over that part while the figure magnifies it. It is the only body: a figure's
/// sphere is this one on a trip, and it hides while that one is out. Tap to start or
/// stop Talk; drag to move its corner.
struct VoiceMascotExerciseOverlay: View {
    var session: VoiceTutorSession
    var orbSpace: Namespace.ID
    var isVisible: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mascotController) private var mascotController

    private let fontSize = 20.0
    @State private var dragOffset: CGSize = .zero
    @State private var chaser = MascotChaser()

    private var mascot: MascotFrame {
        if let demo = mascotController?.demoFrame { return demo }
        return VoiceMascot.frame(
            phase: session.phase,
            speaking: session.speaking,
            level: session.level,
            focus: session.focusMark,
            drawingCount: session.reply?.drawing.count ?? 0,
            reduceMotion: reduceMotion,
            transient: mascotController?.transient,
            writing: session.speaking && !session.activeMarks.isEmpty
        )
    }

    private var perched: Bool {
        session.mascotPerchesOnCanvas(fontSize: fontSize, reduceMotion: reduceMotion)
    }

    private var alignment: Alignment {
        mascotController?.corner.alignment ?? .bottomTrailing
    }

    var body: some View {
        let base = mascot
        let perched = self.perched
        GeometryReader { geometry in
            let origin = geometry.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                Color.clear
                if mascotController?.confetti == true {
                    MascotConfettiView(active: isVisible)
                }
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isVisible || !base.animates)) { timeline in
                    scene(
                        base: base, perched: perched, size: geometry.size, origin: origin,
                        now: timeline.date.timeIntervalSinceReferenceDate
                    )
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .allowsHitTesting(isVisible)
        }
    }

    // MARK: Scene

    private struct Goal {
        var point: MascotPoint
        var shape: MascotShape
        var smoothTime: Double
    }

    @ViewBuilder
    private func scene(base: MascotFrame, perched: Bool, size: CGSize, origin: CGPoint, now: Double) -> some View {
        let goal = self.goal(base: base, perched: perched, size: size, origin: origin, now: now)
        let position = chaser.advance(to: goal.point, smoothTime: goal.smoothTime, now: now, snap: !base.animates)
        // A figure's sphere is the body while it is out on its trip: this one waits unseen.
        let hidden = mascotController?.figureHoldsBody == true
        let trail = hidden ? [] : chaser.trail
        let frame = shaped(base, goal.shape)
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                drawTrail(in: &context, trail: trail, now: now)
            }
            .allowsHitTesting(false)
            VoiceMascotView(frame: frame, isVisible: isVisible && !hidden)
                .opacity(hidden ? 0 : 1)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: hidden)
                .allowsHitTesting(!hidden)
                .contentShape(Circle())
                .onTapGesture(perform: session.mascotTapped)
                .gesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .global)
                        .onChanged { dragOffset = $0.translation }
                        .onEnded { value in
                            let dropped = CGPoint(
                                x: CGFloat(position.x) + value.translation.width,
                                y: CGFloat(position.y) + value.translation.height
                            )
                            chaser.shift(byX: Double(value.translation.width), y: Double(value.translation.height))
                            dragOffset = .zero
                            mascotController?.snapCorner(in: size, at: dropped)
                        }
                )
                .accessibilityLabel(session.conversationActive ? "Parar conversa" : "Falar com o tutor")
                .accessibilityAddTraits(.isButton)
                .position(x: CGFloat(position.x) + dragOffset.width, y: CGFloat(position.y) + dragOffset.height)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func shaped(_ frame: MascotFrame, _ shape: MascotShape) -> MascotFrame {
        var copy = frame
        copy.shape = frame.animates ? shape : .orb
        return copy
    }

    /// Where the body's centre is heading. At rest: its corner. Explaining: over the mark,
    /// with the nib of the pen, or the point of the arrow, on the line.
    private func goal(base: MascotFrame, perched: Bool, size: CGSize, origin: CGPoint, now: Double) -> Goal {
        let home = homePoint(in: size, origin: origin)
        mascotController?.restingCenter = CGPoint(x: home.x + Double(origin.x), y: home.y + Double(origin.y))
        let here = chaser.position ?? home
        let holdsBody = mascotController?.figureHoldsBody == true
        guard base.animates, !holdsBody, let target = activeTarget(perched: perched, now: now) ?? figureTarget(now: now) else {
            if base.animates, !holdsBody, session.isExplaining, let waiting = dwellTarget(), !isWriting(now: now) {
                // Between two points of the same explanation: stay by the content, calmly.
                let local = waiting.moved(byX: -Double(origin.x), y: -Double(origin.y))
                let spot = local.dwellPoint(bodySize: VoiceMascot.size)
                let kept = MascotPoint(
                    x: min(max(spot.x, 20), max(20, Double(size.width) - 20)),
                    y: min(max(spot.y, 20), max(20, Double(size.height) - 20))
                )
                let distance = hypot(kept.x - here.x, kept.y - here.y)
                return Goal(
                    point: distance < MascotKinematics.dwellDeadZone ? here : kept, shape: .orb,
                    smoothTime: MascotKinematics.dwellSmoothTime(distance: distance)
                )
            }
            let distance = hypot(home.x - here.x, home.y - here.y)
            return Goal(
                point: home, shape: .orb,
                smoothTime: MascotKinematics.travelSmoothTime(distance: distance, returning: true)
            )
        }
        let local = target.moved(byX: -Double(origin.x), y: -Double(origin.y))
        let point: MascotPoint
        if target.shape == .orb {
            point = local.center
        } else {
            point = MascotShapes.center(placing: target.shape, on: local.tip(at: now), reach: VoiceMascot.reach)
        }
        let distance = hypot(point.x - here.x, point.y - here.y)
        let following = target.isDrawing(at: now) && distance < 90
        return Goal(
            point: point, shape: target.shape,
            smoothTime: following ? MascotKinematics.followSmoothTime : MascotKinematics.travelSmoothTime(distance: distance)
        )
    }

    /// The newest target that has started, or is about to. A formula being written ends by
    /// itself; a mark holds for as long as the mark is being said.
    private func activeTarget(perched: Bool, now: Double) -> MascotTarget? {
        guard let controller = mascotController else { return nil }
        for candidate in [controller.perch, controller.previousPerch] {
            guard let candidate, candidate.startedAt <= now + MascotKinematics.arrivalLead else { continue }
            if candidate.writing {
                if now <= candidate.startedAt + candidate.duration + 0.6 { return candidate }
            } else if perched {
                return candidate
            }
        }
        return nil
    }

    /// The part of the figure the current step is about: the body points at it while no
    /// voice mark calls it and no formula is being written.
    private func figureTarget(now: Double) -> MascotTarget? {
        guard let target = mascotController?.figureFocus, !isWriting(now: now),
              target.startedAt <= now + MascotKinematics.arrivalLead else { return nil }
        return target
    }

    /// The mark of this explanation the body last went to, which it waits beside until the
    /// explanation ends. A target from an earlier reply is not it.
    private func dwellTarget() -> MascotTarget? {
        guard let controller = mascotController else { return nil }
        let begun = session.explanationStartedAt - 0.5
        return [controller.perch, controller.previousPerch].compactMap { $0 }.first { $0.startedAt >= begun }
    }

    /// A formula is still being written: that target decides, not the wait.
    private func isWriting(now: Double) -> Bool {
        guard let candidate = mascotController?.perch, candidate.writing else { return false }
        return candidate.startedAt <= now + MascotKinematics.arrivalLead && now <= candidate.startedAt + candidate.duration + 0.6
    }

    /// The centre of the body at rest: beside the open explanation, else in its corner.
    private func homePoint(in size: CGSize, origin: CGPoint) -> MascotPoint {
        let anchor = mascotController?.restingAnchor.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }
        return MascotHome.point(corner: mascotController?.corner ?? .bottomTrailing, in: size, anchor: anchor)
    }

    /// A soft trail of the places the body has just been, fading away.
    private func drawTrail(in context: inout GraphicsContext, trail: [MascotChaser.Sample], now: Double) {
        guard !trail.isEmpty else { return }
        context.addFilter(.blur(radius: 5))
        for sample in trail {
            let life = 1 - (now - sample.time) / MascotChaser.trailLength
            guard life > 0 else { continue }
            let radius = CGFloat(VoiceMascot.size / 2 * (0.3 + 0.45 * life))
            let rect = CGRect(
                x: CGFloat(sample.point.x) - radius, y: CGFloat(sample.point.y) - radius,
                width: radius * 2, height: radius * 2
            )
            context.fill(Path(ellipseIn: rect), with: .color(Color.accentColor.opacity(0.2 * life * life)))
        }
    }
}
