//
//  VoiceMascot.swift
//  LearnLayer
//

import Foundation

enum VoiceTutorPhase: Equatable {
    case idle
    case listening
    case thinking
    case presenting
    case failed
}

/// What the orb is doing. Idle breathes, including after the sentence has
/// finished and the marks are still on screen.
enum MascotPresence: Equatable {
    case idle
    case listening
    case thinking
    case speaking
}

/// How it moves. Reduce Motion uses `.still` and does not glide.
enum MascotMotion: Equatable {
    case breathe
    case pulse(level: Double)
    case swirl
    case speak(level: Double)
    case still
}

/// Where the orb points. `.mark` is the drawing being spoken, counting from 0.
enum MascotAim: Equatable {
    case rest
    case mark(Int)
}

struct MascotFrame: Equatable {
    var presence: MascotPresence
    var level: Double
    var motion: MascotMotion
    var aim: MascotAim
    /// False when Reduce Motion is on: the view draws one pose and does not travel.
    var animates: Bool
}

enum VoiceMascot {
    static func frame(
        phase: VoiceTutorPhase,
        speaking: Bool,
        level: Double,
        revealed: Int,
        drawingCount: Int,
        reduceMotion: Bool
    ) -> MascotFrame {
        let presence = presence(phase: phase, speaking: speaking)
        let level = min(1, max(0, level.isFinite ? level : 0))
        let motion: MascotMotion
        if reduceMotion {
            motion = .still
        } else {
            switch presence {
            case .idle: motion = .breathe
            case .listening: motion = .pulse(level: level)
            case .thinking: motion = .swirl
            case .speaking: motion = .speak(level: level)
            }
        }
        let aim = aim(phase: phase, revealed: revealed, drawingCount: drawingCount)
        return MascotFrame(presence: presence, level: level, motion: motion, aim: aim, animates: !reduceMotion)
    }

    static func presence(phase: VoiceTutorPhase, speaking: Bool) -> MascotPresence {
        switch phase {
        case .listening: return .listening
        case .thinking: return .thinking
        case .presenting: return speaking ? .speaking : .idle
        case .idle, .failed: return .idle
        }
    }

    /// The newest mark on screen, once the answer is being shown.
    static func aim(phase: VoiceTutorPhase, revealed: Int, drawingCount: Int) -> MascotAim {
        guard phase == .presenting, drawingCount > 0, revealed > 0 else { return .rest }
        return .mark(min(revealed, drawingCount) - 1)
    }
}
