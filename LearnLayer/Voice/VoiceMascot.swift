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
    /// False when Reduce Motion is on: the view draws one pose and stays in the header.
    var animates: Bool
}

enum VoiceMascot {
    static func frame(
        phase: VoiceTutorPhase,
        speaking: Bool,
        level: Double,
        focus: Int?,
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
        let aim = aim(phase: phase, focus: focus, drawingCount: drawingCount)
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

    /// The mark whose phrase is being spoken.
    static func aim(phase: VoiceTutorPhase, focus: Int?, drawingCount: Int) -> MascotAim {
        guard phase == .presenting, drawingCount > 0, let focus, focus >= 0 else { return .rest }
        return .mark(min(focus, drawingCount - 1))
    }

    static let size = 28.0
    /// Room kept above a formula, so the orb can sit over a symbol without covering a line.
    static let perchBand = 38.0

    /// Where the orb sits over a mark: centred above its stroke, the pointer ending
    /// just above it. It stays above `ceiling` too, the top of the formula, so it never
    /// covers the stroke, the glyph beneath, or a line of the formula above that glyph.
    static func perch(over stroke: MarkRect, ceiling: Double = .infinity, gap: Double = 2) -> MarkRect {
        let bottom = min(stroke.y, ceiling) - gap
        return MarkRect(x: stroke.x + stroke.width / 2 - size / 2, y: bottom - size, width: size, height: size)
    }

    /// True when the orb leaves its place in the header to sit over the mark.
    /// With Reduce Motion it stays where it is.
    static func travels(_ frame: MascotFrame) -> Bool {
        guard frame.animates, case .mark = frame.aim else { return false }
        return true
    }
}
