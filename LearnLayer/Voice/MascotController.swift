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

    init() {
        let raw = UserDefaults.standard.string(forKey: Self.cornerKey) ?? MascotCorner.bottomTrailing.rawValue
        corner = MascotCorner(rawValue: raw) ?? .bottomTrailing
    }

    func snapCorner(in size: CGSize, at point: CGPoint) {
        corner = MascotCorner.nearest(in: size, at: point)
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
