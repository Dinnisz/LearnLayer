//
//  MascotGuide.swift
//  LearnLayer
//

import CoreGraphics
import Foundation

/// The mascot explaining the steps, and only once the student clicks it. Asking for the
/// solution or a hint never moves it: the steps come in on their own, the sphere stays
/// where it rests. A click sends it through the steps one at a time: to the part of the
/// figure each step is about (magnified), else to the step's data in the statement
/// (magnified too), with that data underlined in blue the moment the step uses it. A
/// second click stops it and it goes back to rest.
nonisolated enum MascotGuide {
    /// The shortest and longest the mascot stays on one step: time to get there, for the
    /// part to grow, and to read the underlined data.
    static let minimumBeat = 2.2
    static let maximumBeat = 4.5
    /// Reading time for what the step says, per character.
    static let secondsPerCharacter = 0.015
    /// Time to look at each datum underlined in the statement.
    static let secondsPerQuote = 0.35
    /// With Reduce Motion it does not travel, so each step is a little shorter.
    static let reducedMotionScale = 0.8

    /// How long the mascot stays on a step that says `characters` and uses `quotes` data.
    static func beat(characters: Int, quotes: Int, reduceMotion: Bool = false) -> Double {
        let raw = minimumBeat + Double(max(0, characters)) * secondsPerCharacter + Double(max(0, quotes)) * secondsPerQuote
        let beat = min(maximumBeat, max(minimumBeat, raw))
        return reduceMotion ? beat * reducedMotionScale : beat
    }

    /// The steps a click walks through, from 0: in the whole solution, from the step open
    /// (or the first) to the last; after a hint, the step reached. None outside those.
    static func steps(isSolution: Bool, isHint: Bool, selected: Int?, current: Int, count: Int) -> [Int] {
        guard count > 0 else { return [] }
        if isSolution {
            let from = selected.map { min(max($0, 0), count - 1) } ?? 0
            return Array(from..<count)
        }
        if isHint, current >= 1, current <= count { return [current - 1] }
        return []
    }

    /// Where the sphere waits beside a datum in the statement: level with it, just past the
    /// text's right edge (or its left one when there is no room), so it covers no words.
    /// `datum` and `text` are in the same coordinates; `bounds` is the room there is;
    /// `bodySize` is the sphere's side (`VoiceMascot.size`).
    static func spot(beside datum: CGRect, text: CGRect, bounds: CGSize, bodySize: Double) -> CGPoint {
        let half = CGFloat(bodySize / 2)
        let gap: CGFloat = 10
        let right = text.maxX + gap + half
        let x = right + half <= bounds.width ? right : max(half, text.minX - gap - half)
        let y = min(max(datum.midY, half), max(half, bounds.height - half))
        return CGPoint(x: x, y: y)
    }

    /// What the mascot says for a step: a cue to what to look at, then the step. It points
    /// at the figure when the plan wants a visual explanation (`pointer`), else at the data
    /// the step uses in the statement, so it never just reads the question back.
    static func narration(step: String, quotes: [String], hasFigure: Bool, pointer: Bool, language: TutorLanguage = .pt) -> String {
        let body = step.trimmingCharacters(in: .whitespacesAndNewlines)
        let cue: String?
        if pointer && hasFigure {
            cue = language == .en ? "Look at the figure." : "Olha para a figura."
        } else {
            let shown = quotes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0.count <= 40 }.prefix(2)
            cue = shown.isEmpty ? nil : language == .en
                ? "Notice " + shown.map { "“\($0)”" }.joined(separator: " and ") + "."
                : "Repara em " + shown.map { "«\($0)»" }.joined(separator: " e ") + "."
        }
        return [cue, body.isEmpty ? nil : body].compactMap { $0 }.joined(separator: " ")
    }
}
