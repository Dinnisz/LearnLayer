//
//  MascotController.swift
//  LearnLayer
//

import Foundation
import Observation
import SwiftUI

/// Which corner the draggable tutor orb rests in.
enum MascotCorner: String, CaseIterable, Codable, Equatable {
    case bottomTrailing, bottomLeading, topTrailing, topLeading

    var alignment: Alignment {
        switch self {
        case .bottomTrailing: return .bottomTrailing
        case .bottomLeading: return .bottomLeading
        case .topTrailing: return .topTrailing
        case .topLeading: return .topLeading
        }
    }

    static func nearest(in size: CGSize, at point: CGPoint) -> MascotCorner {
        let horizontal = point.x > size.width / 2
        let vertical = point.y > size.height / 2
        switch (horizontal, vertical) {
        case (true, true): return .bottomTrailing
        case (false, true): return .bottomLeading
        case (true, false): return .topTrailing
        case (false, false): return .topLeading
        }
    }
}

extension EnvironmentValues {
    @Entry var mascotController: MascotController? = nil
}

/// Corner position, celebrations, and transient cues for the tutor orb.
@MainActor
@Observable
final class MascotController {
    private static let cornerKey = "mascotCorner"

    var corner: MascotCorner {
        didSet { UserDefaults.standard.set(corner.rawValue, forKey: Self.cornerKey) }
    }
    private(set) var transient: MascotTransient?
    /// True while a solution is still being worked out: the orb takes its thinking pose, and rests when it is done.
    var isThinking = false
    private(set) var confetti = false
    /// Debug demo overrides the frame from the voice session.
    var demoFrame: MascotFrame?
    /// Where the explanation wants the body: set by the canvas as a mark starts, read by
    /// the orb every frame, so changing it redraws nothing by itself.
    @ObservationIgnored private(set) var perch: MascotTarget?
    /// The one before, which the body stays on until a stroke that starts a moment later does.
    @ObservationIgnored private(set) var previousPerch: MascotTarget?

    /// Where the corner body rests, in window coordinates; the stage keeps it current, and a
    /// figure whose sphere is the tutor's body on a trip starts that sphere from here.
    @ObservationIgnored var restingCenter: CGPoint?
    /// True while a figure's sphere stands in for the tutor's body: the stage hides its own
    /// body so there is only ever one, and shows it again when the trip is over.
    @ObservationIgnored var figureHoldsBody = false
    /// Where the body rests beside the open explanation, in window coordinates; the stage
    /// keeps it current. Nil leaves the body in its corner.
    @ObservationIgnored var contentAnchor: CGPoint?
    /// False once the student drags the body to a corner: it stays where they put it until
    /// the stage closes, instead of going back beside the content.
    @ObservationIgnored var followsContent = true

    /// The solution step the explanation is on (from 0): the one being said, coming in or
    /// open. The figure beside the steps points the body at what that step adds to it.
    private(set) var focusStep: Int?
    /// What that step writes, for a figure that ties nothing to steps: its labels holding
    /// a value the step writes are what the step is about.
    @ObservationIgnored private(set) var focusText: String?
    /// Where in the figure the body goes for `focusStep`, in window coordinates, set by
    /// the figure and read by the orb every frame. There is still one body, and it stays the
    /// sphere: this only says where it waits, glowing, when no voice mark is calling it.
    @ObservationIgnored private(set) var figureFocus: MascotTarget?
    /// True while the figure has a part for `focusStep`: the statement then underlines the
    /// step's data without magnifying it, so only one thing is magnified at a time.
    private(set) var figureHasFocus = false
    /// Where beside the statement the body waits for `focusStep`'s data, in window
    /// coordinates, when the figure has no part for that step.
    @ObservationIgnored private(set) var dataFocus: MascotTarget?

    /// True when the plan wants a visual explanation (`ExplanationPlan.pointer`): a step with
    /// no part of its own in the figure then points at the figure as a whole instead of at
    /// the data in the statement.
    @ObservationIgnored var prefersFigure = false

    /// The spot beside the content the body rests on, unless the student moved it away.
    var restingAnchor: CGPoint? { followsContent ? contentAnchor : nil }

    /// The stage closed: the next one starts beside its own content again.
    func releaseContentAnchor() {
        contentAnchor = nil
        followsContent = true
        prefersFigure = false
        focus(step: nil)
    }

    /// The turn the step asks of a 3D figure, in degrees about the vertical (`Card.yaw`);
    /// nil lets it spin slowly by itself.
    private(set) var focusYaw: Double?
    /// The 3D figure beside the steps while the stage draws it enlarged (or on its way back);
    /// its own slot in the panel stays empty meanwhile.
    var stagedFigure3D: Figure3DStageRequest?

    /// What `focusStep` asks of a 3D figure beside the steps.
    var figure3DFocus: Figure3DFocus {
        // A lesson beat about the figure raises it whatever step the body is on.
        if let lessonFigure3D {
            return Figure3DFocus(step: focusStep ?? 0, yawDegrees: lessonFigure3D.yaw, highlight: lessonFigure3D.highlight,
                                 assembleStep: lessonFigure3D.assemble, join: lessonFigure3D.join)
        }
        return Figure3DFocus(step: focusStep, yawDegrees: focusYaw, highlight: focusHighlight, assembleStep: focusAssembleStep)
    }
    /// The lesson beat being said shows the 3D figure (`LessonRun.figure3D`); nil when it does not.
    var lessonFigure3D: LessonFigure3D?
    /// For a 3D figure built in parts (a circuit): the part the step is about (`Card.figureHighlight`).
    private(set) var focusHighlight: String?
    /// For a 3D figure built in parts: how many are on the board for the step (`Card.assembleStep`).
    private(set) var focusAssembleStep: Int?

    /// The explanation moved to `step` (or to none): the figure works out where that is.
    func focus(step: Int?, text: String? = nil, yaw: Double? = nil, highlight: String? = nil, assembleStep: Int? = nil) {
        focusText = step == nil ? nil : text
        let yaw = step == nil ? nil : yaw
        if yaw != focusYaw { focusYaw = yaw }
        let highlight = step == nil ? nil : highlight
        if highlight != focusHighlight { focusHighlight = highlight }
        let assembleStep = step == nil ? nil : assembleStep
        if assembleStep != focusAssembleStep { focusAssembleStep = assembleStep }
        guard step != focusStep else { return }
        focusStep = step
        if step == nil {
            figureFocus = nil
            figureHasFocus = false
            dataFocus = nil
        }
    }

    func setFigureFocus(_ target: MascotTarget?) {
        if figureHasFocus != (target != nil) { figureHasFocus = target != nil }
        guard target != figureFocus else { return }
        figureFocus = target
    }

    func setDataFocus(_ target: MascotTarget?) {
        guard target != dataFocus else { return }
        dataFocus = target
    }

    /// Where the body goes for the step it explains: the figure's part, else the data.
    var stepTarget: MascotTarget? { figureFocus ?? dataFocus }

    init() {
        let raw = UserDefaults.standard.string(forKey: Self.cornerKey) ?? MascotCorner.bottomTrailing.rawValue
        corner = MascotCorner(rawValue: raw) ?? .bottomTrailing
    }

    func snapCorner(in size: CGSize, at point: CGPoint) {
        corner = MascotCorner.nearest(in: size, at: point)
        followsContent = false
    }

    func setPerch(_ target: MascotTarget?) {
        guard target != perch else { return }
        if let perch, perch.startedAt <= (target?.startedAt ?? .infinity) { previousPerch = perch }
        perch = target
        if target == nil { previousPerch = nil }
    }

    func flash(_ cue: MascotTransient, duration: TimeInterval = 1.35) {
        transient = cue
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            if transient == cue { transient = nil }
        }
    }

    func celebrateExam() {
        confetti = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            confetti = false
        }
    }
}
