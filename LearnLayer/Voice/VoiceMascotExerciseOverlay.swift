//
//  VoiceMascotExerciseOverlay.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The tutor on the exercise stage: a layer over everything, taking no room in the
/// layout, that only the sphere itself answers clicks on. It rests, small, beside the
/// open explanation (in a corner when there is none, or once dragged there) and
/// breathes. It never sets off by itself: opening the solution leaves it at rest. A
/// click makes it listen to the student's question (a second click cancels). Only the
/// "Explain It to Me" action makes it explain the steps (`MascotGuide`): it travels to the part of
/// the figure each step is about while the figure magnifies it, else beside the step's
/// data in the statement, with the data underlined as it gets there. When the voice
/// explains a mark it goes beside that mark. It is always the same sphere, never a pen
/// or an arrow: pointing is a soft glow and a nudge. It is the only body: a figure's
/// sphere is this one on a trip, and it hides while that one is out. Drag to move its corner.
struct VoiceMascotExerciseOverlay: View {
    var session: VoiceTutorSession
    var orbSpace: Namespace.ID
    var isVisible: Bool
    /// A click on the sphere. Returns true when it was used (an explanation under way
    /// stops); false hands it to the voice tutor, which starts or stops listening.
    var onTap: (() -> Bool)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mascotController) private var mascotController

    private let fontSize = 20.0
    @State private var dragOffset: CGSize = .zero
    @State private var chaser = MascotChaser()
    /// The strip of this stage the Dock or menu bar covers. Zero while the stage sits inside
    /// `NSScreen.visibleFrame`, including when the Dock auto-hides.
    @State private var screenClearance = MascotScreenClearance.none

    private var mascot: MascotFrame {
        if let demo = mascotController?.demoFrame { return demo }
        var phase = session.phase
        if mascotController?.isThinking == true, phase == .idle, !session.speaking { phase = .thinking }
        return VoiceMascot.frame(
            phase: phase,
            speaking: session.speaking,
            level: session.level,
            focus: session.focusMark,
            drawingCount: session.reply?.drawing.count ?? 0,
            reduceMotion: reduceMotion,
            transient: mascotController?.transient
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
        let clearance = screenClearance
        GeometryReader { geometry in
            let origin = geometry.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                // Takes no clicks: only the sphere does, so nothing under the layer is blocked.
                Color.clear.allowsHitTesting(false)
                if mascotController?.confetti == true {
                    MascotConfettiView(active: isVisible)
                }
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isVisible || !base.animates)) { timeline in
                    scene(
                        base: base, perched: perched, size: geometry.size, origin: origin,
                        clearance: clearance, now: timeline.date.timeIntervalSinceReferenceDate
                    )
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .allowsHitTesting(isVisible)
            .background {
                MascotClearanceProbe { next in
                    if next != screenClearance { screenClearance = next }
                }
                .allowsHitTesting(false)
            }
        }
    }

    // MARK: Scene

    private struct Goal {
        var point: MascotPoint
        /// True when it waits beside something it shows: it glows and nudges.
        var pointing = false
        var smoothTime: Double
    }

    @ViewBuilder
    private func scene(
        base: MascotFrame, perched: Bool, size: CGSize, origin: CGPoint,
        clearance: MascotScreenClearance, now: Double
    ) -> some View {
        let goal = self.goal(base: base, perched: perched, size: size, origin: origin, clearance: clearance, now: now)
        let position = chaser.advance(to: goal.point, smoothTime: goal.smoothTime, now: now, snap: !base.animates)
        // A figure's sphere is the body while it is out on its trip: this one waits unseen.
        let hidden = mascotController?.figureHoldsBody == true
        let trail = hidden ? [] : chaser.trail
        let frame = shaped(base, pointing: goal.pointing)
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
                .onTapGesture {
                    if onTap?() != true { session.mascotTapped() }
                }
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
            // Listening for the student's question: a brief word until they start to speak.
            if session.phase == .listening, session.partial.isEmpty, !hidden {
                Text("Tell me")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
                    .allowsHitTesting(false)
                    .position(x: CGFloat(position.x) + dragOffset.width, y: CGFloat(position.y) + dragOffset.height - VoiceMascot.size * 0.9)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// Always the sphere; glowing while it shows something.
    private func shaped(_ frame: MascotFrame, pointing: Bool) -> MascotFrame {
        var copy = frame
        copy.shape = VoiceMascot.bodyShape
        copy.pointing = frame.animates && pointing
        return copy
    }

    /// Where the body's centre is heading. At rest: beside the content, or its corner.
    /// Explaining: just above the mark, the part of the figure or beside the datum.
    private func goal(
        base: MascotFrame, perched: Bool, size: CGSize, origin: CGPoint,
        clearance: MascotScreenClearance, now: Double
    ) -> Goal {
        let home = homePoint(in: size, origin: origin, clearance: clearance)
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
                    point: distance < MascotKinematics.dwellDeadZone ? here : kept,
                    smoothTime: MascotKinematics.dwellSmoothTime(distance: distance)
                )
            }
            let distance = hypot(home.x - here.x, home.y - here.y)
            return Goal(
                point: home,
                smoothTime: MascotKinematics.travelSmoothTime(distance: distance, returning: true)
            )
        }
        // The sphere waits at the target's centre, beside what it shows; it never traces it.
        let point = target.moved(byX: -Double(origin.x), y: -Double(origin.y)).center
        let distance = hypot(point.x - here.x, point.y - here.y)
        return Goal(
            point: point, pointing: true,
            smoothTime: MascotKinematics.travelSmoothTime(distance: distance)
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

    /// The part of the figure the step being explained is about (else its data in the
    /// statement): set only after a click on the mascot. The body shows it while no voice
    /// mark calls it.
    private func figureTarget(now: Double) -> MascotTarget? {
        guard let target = mascotController?.stepTarget, !isWriting(now: now),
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

    /// The centre of the body at rest: beside the open explanation, else in its corner,
    /// kept inside the screen's visible frame so the Dock does not cover it.
    private func homePoint(in size: CGSize, origin: CGPoint, clearance: MascotScreenClearance) -> MascotPoint {
        let anchor = mascotController?.restingAnchor.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }
        return MascotHome.point(
            corner: mascotController?.corner ?? .bottomTrailing, in: size, anchor: anchor, clearance: clearance
        )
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

/// Reports how much of the stage the Dock and menu bar cover, and again whenever the
/// screen or the Dock changes (`NSApplication.didChangeScreenParametersNotification`:
/// Dock side, show and auto-hide) or the window moves onto that area.
private struct MascotClearanceProbe: NSViewRepresentable {
    var onChange: (MascotScreenClearance) -> Void

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
    }

    final class ProbeView: NSView {
        var onChange: ((MascotScreenClearance) -> Void)?
        private var applied = MascotScreenClearance.none
        private var tokens: [NSObjectProtocol] = []

        override var isFlipped: Bool { true }

        /// The stage under this probe keeps its own clicks; the probe only measures.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard let window else { return }
            observe(NSApplication.didChangeScreenParametersNotification, object: nil)
            observe(NSWindow.didMoveNotification, object: window)
            observe(NSWindow.didResizeNotification, object: window)
            publish()
        }

        override func layout() {
            super.layout()
            publish()
        }

        deinit { stopObserving() }

        private func observe(_ name: Notification.Name, object: Any?) {
            tokens.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.publish() }
            })
        }

        private func stopObserving() {
            for token in tokens { NotificationCenter.default.removeObserver(token) }
            tokens.removeAll()
        }

        /// The part of this view that falls outside `visibleFrame` (the Dock and menu bar).
        private func publish() {
            guard bounds.width > 1, bounds.height > 1, let window else { return }
            guard let screen = window.screen ?? NSScreen.main else { return }
            let onScreen = window.convertToScreen(convert(bounds, to: nil))
            let next = MascotScreenClearance.overlap(viewOnScreen: onScreen, visibleFrame: screen.visibleFrame)
            guard next != applied else { return }
            applied = next
            // After the current layout pass: setting state from inside `layout` is dropped.
            DispatchQueue.main.async { [weak self] in
                self?.onChange?(next)
            }
        }
    }
}
