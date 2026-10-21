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

enum MascotExpression: Equatable {
    case happy, curious, focused
}

/// Short-lived mascot reactions (correct, wrong, hint).
enum MascotTransient: Equatable {
    case correct, wrong, hint
}

struct MascotFrame: Equatable {
    var presence: MascotPresence
    var level: Double
    var motion: MascotMotion
    var aim: MascotAim
    var expression: MascotExpression
    var transient: MascotTransient?
    var writing: Bool
    /// False when Reduce Motion is on: the view draws one pose and stays in the header.
    var animates: Bool
    /// What the body is shaped like: always the sphere (`VoiceMascot.bodyShape`).
    var shape: MascotShape = .orb
    /// True while the sphere shows a part of the figure or a datum: it glows and nudges.
    var pointing = false
}

enum VoiceMascot {
    static func frame(
        phase: VoiceTutorPhase,
        speaking: Bool,
        level: Double,
        focus: Int?,
        drawingCount: Int,
        reduceMotion: Bool,
        transient: MascotTransient? = nil,
        writing: Bool = false,
        shape: MascotShape = .orb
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
        let expression = expression(for: presence, aim: aim, transient: transient)
        return MascotFrame(
            presence: presence, level: level, motion: motion, aim: aim, expression: expression,
            transient: transient, writing: writing, animates: !reduceMotion,
            shape: bodyShape
        )
    }

    #if DEBUG
    static func demoFrame(
        presence: MascotPresence,
        expression: MascotExpression,
        transient: MascotTransient?,
        aim: MascotAim,
        level: Double,
        writing: Bool = false,
        shape: MascotShape = .orb
    ) -> MascotFrame {
        let motion: MascotMotion = switch presence {
        case .idle: .breathe
        case .listening: .pulse(level: level)
        case .thinking: .swirl
        case .speaking: .speak(level: level)
        }
        return MascotFrame(
            presence: presence, level: level, motion: motion, aim: aim, expression: expression,
            transient: transient, writing: writing, animates: true, shape: bodyShape
        )
    }
    #endif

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

    static func expression(for presence: MascotPresence, aim: MascotAim, transient: MascotTransient?) -> MascotExpression {
        if transient == .wrong { return .curious }
        if case .mark = aim { return .focused }
        switch presence {
        case .idle: return .happy
        case .listening, .thinking: return .curious
        case .speaking: return .focused
        }
    }

    /// The one shape the body ever has. It never becomes a pen or an arrow: pointing is a
    /// soft glow and a nudge (`MascotFrame.pointing`). `shape` arguments are ignored.
    static let bodyShape = MascotShape.orb

    /// The body's side, in points. About twice the previous 42pt body, at rest and
    /// while it is a pen or an arrow. A pen or an arrow fits inside it too.
    static let size = 84.0
    /// Room kept above a formula, so the orb can sit over a symbol without covering a line.
    static let perchBand = size + 16
    /// How far from the centre the nib of a pen or the point of an arrow is.
    static let reach = size / 2 * 0.9

    /// The orb's radius as a share of the body's half-width, before it is smoothed. The
    /// level is the raw microphone or voice level, which is jumpy, and each presence has
    /// its own size, so the view eases this value instead of drawing it as it comes.
    static func radiusFactor(presence: MascotPresence, level: Double, breathe: Double) -> Double {
        let level = min(1, max(0, level.isFinite ? level : 0))
        let breathe = breathe.isFinite ? breathe : 0
        switch presence {
        case .idle: return 0.62 + 0.08 * (breathe * 0.5 + 0.5)
        case .listening: return 0.48 + 0.4 * level
        case .thinking: return 0.56 + 0.04 * sin(breathe)
        case .speaking: return 0.46 + 0.34 * level
        }
    }

    /// How big the body is drawn: smaller when it is idle and has nothing to point at.
    static func bodyScale(for frame: MascotFrame) -> Double {
        let resting = frame.presence == .idle && frame.aim == .rest && !frame.writing
            && frame.transient == nil && frame.shape == .orb
        return resting ? MascotKinematics.restScale : 1
    }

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
