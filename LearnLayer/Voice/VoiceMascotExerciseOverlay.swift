//
//  VoiceMascotExerciseOverlay.swift
//  LearnLayer
//

import SwiftUI

/// The tutor on the exercise stage. It rests, small, in a corner and breathes; when a
/// mark is explained it travels to it, a pen that follows the line or an arrow that
/// points, and then goes back. Tap to start or stop Talk; drag to move its corner.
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
        var penTurn = 0.0
    }

    @ViewBuilder
    private func scene(base: MascotFrame, perched: Bool, size: CGSize, origin: CGPoint, now: Double) -> some View {
        let goal = self.goal(base: base, perched: perched, size: size, origin: origin, now: now)
        let position = chaser.advance(to: goal.point, smoothTime: goal.smoothTime, now: now, snap: !base.animates)
        let trail = chaser.trail
        let frame = shaped(base, goal.shape, turn: goal.penTurn)
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                drawTrail(in: &context, trail: trail, now: now)
            }
            .allowsHitTesting(false)
            VoiceMascotView(frame: frame, isVisible: isVisible)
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

    private func shaped(_ frame: MascotFrame, _ shape: MascotShape, turn: Double) -> MascotFrame {
        var copy = frame
        copy.shape = frame.animates ? shape : .orb
        copy.penTurn = frame.animates ? turn : 0
        return copy
    }

    /// Where the body's centre is heading. At rest: its corner. Explaining: over the mark,
    /// with the nib of the pen, or the point of the arrow, on the line.
    private func goal(base: MascotFrame, perched: Bool, size: CGSize, origin: CGPoint, now: Double) -> Goal {
        let home = homePoint(in: size)
        let here = chaser.position ?? home
        guard base.animates, let target = activeTarget(perched: perched, now: now) else {
            let distance = hypot(home.x - here.x, home.y - here.y)
            return Goal(
                point: home, shape: .orb,
                smoothTime: MascotKinematics.travelSmoothTime(distance: distance, returning: true)
            )
        }
        let local = target.moved(byX: -Double(origin.x), y: -Double(origin.y))
        let point: MascotPoint
        let turn: Double
        if target.shape == .orb {
            point = local.center
            turn = 0
        } else {
            let tip = local.tip(at: now)
            turn = target.shape == .pen ? MascotShapes.turn(along: local.path, nib: tip) : 0
            let offset = MascotShapes.tip(of: target.shape, turnedBy: turn)
            point = MascotPoint(x: tip.x - offset.x * VoiceMascot.reach, y: tip.y - offset.y * VoiceMascot.reach)
        }
        let distance = hypot(point.x - here.x, point.y - here.y)
        let following = target.isDrawing(at: now) && distance < 90
        return Goal(
            point: point, shape: target.shape,
            smoothTime: following ? MascotKinematics.followSmoothTime : MascotKinematics.travelSmoothTime(distance: distance),
            penTurn: turn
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

    /// The centre of the body in its corner.
    private func homePoint(in size: CGSize) -> MascotPoint {
        let inset = 20 + VoiceMascot.size / 2
        let left = inset, right = Double(size.width) - inset
        let top = inset, bottom = Double(size.height) - inset
        switch mascotController?.corner ?? .bottomTrailing {
        case .bottomTrailing: return MascotPoint(x: right, y: bottom)
        case .bottomLeading: return MascotPoint(x: left, y: bottom)
        case .topTrailing: return MascotPoint(x: right, y: top)
        case .topLeading: return MascotPoint(x: left, y: top)
        }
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
