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
    /// Where in the figure the body points for `focusStep`, in window coordinates, set by
    /// the figure and read by the orb every frame. There is still one body: this only says
    /// where it goes, as an arrow, when no voice mark is calling it.
    @ObservationIgnored private(set) var figureFocus: MascotTarget?

    /// The spot beside the content the body rests on, unless the student moved it away.
    var restingAnchor: CGPoint? { followsContent ? contentAnchor : nil }

    /// The stage closed: the next one starts beside its own content again.
    func releaseContentAnchor() {
        contentAnchor = nil
        followsContent = true
        focus(step: nil)
    }

    /// The explanation moved to `step` (or to none): the figure works out where that is.
    func focus(step: Int?, text: String? = nil) {
        focusText = step == nil ? nil : text
        guard step != focusStep else { return }
        focusStep = step
        if step == nil { figureFocus = nil }
    }

    func setFigureFocus(_ target: MascotTarget?) {
        guard target != figureFocus else { return }
        figureFocus = target
    }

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
