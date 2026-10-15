//
//  HighlightPlan.swift
//  LearnLayer
//

import Foundation

/// The two ways the tutor marks something, and never both at once:
/// a single letter or symbol is tinted blue and circled; a whole formula is underlined.
nonisolated enum HighlightStyle: Equatable, Sendable {
    case circleSymbol
    case underlineFormula
}

enum HighlightRules {
    /// The style a stroke has. Nil for the arrow, which belongs to pointing, and for a
    /// stroke that is neither a ring round a symbol nor a line under a whole formula.
    static func style(of stroke: SpeechMarkLayout.Stroke) -> HighlightStyle? {
        switch stroke.kind {
        case .circle: return stroke.atoms.isEmpty ? nil : .circleSymbol
        case .underline: return stroke.atoms.isEmpty ? .underlineFormula : nil
        case .arrow: return nil
        }
    }

    /// True when the strokes of one mark use a single style.
    static func isConsistent(_ strokes: [SpeechMarkLayout.Stroke]) -> Bool {
        Set(strokes.compactMap { style(of: $0) }.map { $0 == .circleSymbol }).count <= 1
    }

    /// What is drawn when marks overlap in time: a ringed symbol wins, and a whole-formula
    /// underline waits, so the two styles are never on screen together.
    static func exclusive(_ marks: [VoiceCanvasPlan.Mark]) -> [VoiceCanvasPlan.Mark] {
        let ringed = marks.contains { style(of: $0.stroke) == .circleSymbol }
        guard ringed else { return marks }
        return marks.filter { style(of: $0.stroke) != .underlineFormula }
    }
}

/// How long a stroke takes to draw, from how long the words it is said with take.
nonisolated enum HighlightTiming {
    /// Seconds a spoken character takes when there is no clock, only the characters said so far.
    static let secondsPerCharacter = 0.065
    /// The pen sets off a moment after the word starts, so the body has reached the symbol.
    static let lead = 0.2

    /// The seconds a stroke takes to draw: the time its words take, but long enough to see
    /// and short enough to keep up. A ring is quick; a line under a formula runs with the phrase.
    static func drawSeconds(style: HighlightStyle?, spoken: Double?) -> Double {
        let spoken = spoken.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        switch style {
        case .circleSymbol:
            return min(1.1, max(0.55, spoken ?? 0.7))
        case .underlineFormula:
            return min(3.2, max(0.8, spoken ?? 1.1))
        case nil:
            return min(2.0, max(0.5, spoken ?? 0.7))
        }
    }

    /// The seconds each lit mark's words take, by mark. Real times when the voice gave
    /// them, else the share of the audio the characters take, else a time per character.
    static func spans(
        of cues: [SpeechCue], duration: Double, spokenLength: Int
    ) -> [Int: Double] {
        var spans: [Int: Double] = [:]
        let length = Double(max(spokenLength, 1))
        let total = duration.isFinite ? max(duration, 0) : 0
        for cue in cues {
            let seconds: Double
            if let start = cue.startTime, let end = cue.endTime {
                seconds = end - start
            } else {
                let characters = Double(max(cue.endUTF16 - cue.startUTF16, 1))
                seconds = total > 0 ? characters / length * total : characters * secondsPerCharacter
            }
            spans[cue.index] = max(seconds, 0)
        }
        return spans
    }
}

/// Where the pen-shaped or arrow-shaped mascot goes for a stroke that is being drawn.
nonisolated enum OrbAim {
    struct Plan: Equatable, Sendable {
        var shape: MascotShape
        /// The centre when the body stays an orb, in the formula's points.
        var center: MascotPoint
        /// The line the nib follows, in the formula's points.
        var path: [MascotPoint]
    }

    /// `placed` is the stroke where it is drawn, `ink` the tinted glyph when it has no ring,
    /// `spot` where an orb would sit. All in the formula's points.
    static func plan(kind: SpeechMarkLayout.Kind, placed: MarkRect?, ink: MarkRect?, spot: MarkRect) -> Plan {
        let center = MascotPoint(x: spot.x + spot.width / 2, y: spot.y + spot.height / 2)
        if let placed {
            switch kind {
            case .circle:
                let ring = MarkRect(x: 0, y: 0, width: placed.width, height: placed.height)
                let path = PenRing.points(in: ring).map { MascotPoint(x: placed.x + $0.x, y: placed.y + $0.y) }
                return Plan(shape: .pen, center: center, path: path)
            case .underline:
                let width = max(placed.width, 10), height = max(placed.height, 10)
                let y = placed.y + height + 3
                return Plan(shape: .pen, center: center, path: [
                    MascotPoint(x: placed.x - 3, y: y + 1.5),
                    MascotPoint(x: placed.x + width + 4, y: y - 1),
                ])
            case .arrow:
                let width = max(placed.width, 10), height = max(placed.height, 10)
                let y = placed.y + height / 2
                return Plan(shape: .arrow, center: center, path: [
                    MascotPoint(x: placed.x, y: y + 1),
                    MascotPoint(x: placed.x + width, y: y),
                ])
            }
        }
        if let ink {
            return Plan(shape: .arrow, center: center, path: [MascotPoint(x: ink.x + ink.width / 2, y: ink.y - 2)])
        }
        return Plan(shape: .orb, center: center, path: [center])
    }

    /// The line a formula is written along, left to right, at its baseline.
    static func writingPath(width: Double, height: Double) -> [MascotPoint] {
        let y = max(height, 1) * 0.72
        return [MascotPoint(x: 0, y: y), MascotPoint(x: max(width, 1), y: y)]
    }

    /// Seconds to write a formula `width` points wide: unhurried, and longer for a longer line.
    static func writingSeconds(width: Double) -> Double {
        min(2.4, max(0.8, 0.6 + max(width, 0) / 260))
    }
}

/// A few words said while the answer is being worked out, so there is never silence.
nonisolated enum ThinkingFiller {
    static let locale = "pt-PT"
    static let phrases = ["Deixa-me ver…", "Vamos ver…", "Já vejo…", "Hum, deixa ver…"]

    static func phrase(at index: Int) -> String {
        phrases[((index % phrases.count) + phrases.count) % phrases.count]
    }
}
