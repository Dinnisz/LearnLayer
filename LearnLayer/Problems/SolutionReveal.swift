//
//  SolutionReveal.swift
//  LearnLayer
//

import Foundation

/// The worked solution's steps coming in one at a time when it opens, never all at
/// once: each step gets a beat in proportion to what it says and to the data it
/// underlines in the statement. The final answer is on screen from the start and stays
/// (`QuestionSession.showsFinalAnswer`); `answerAt` only marks when the cascade is over.
/// The voice never runs ahead of the screen: a step it names is on screen at once.
/// The mascot does not follow the cascade: it moves only when clicked (`MascotGuide`).
nonisolated enum SolutionReveal {
    /// Before the first step, so the panel has settled.
    static let lead = 0.35
    /// The shortest and longest a step stays the newest before the next comes in.
    static let minimumGap = 0.9
    static let maximumGap = 2.0
    /// Reading time for what the step says, per character.
    static let secondsPerCharacter = 0.012
    /// Time to follow each underline from the step to the statement.
    static let secondsPerQuote = 0.2
    /// With Reduce Motion the steps fade in one by one, a little quicker.
    static let reducedMotionScale = 0.7
    /// After the last step, before the cascade is over.
    static let answerHold = 0.5

    /// When each step comes in, from the moment the solution opens.
    struct Schedule: Equatable, Sendable {
        /// Seconds from the start at which each step appears, ascending.
        var starts: [Double]
        /// Seconds from the start at which the cascade is over, after the last step.
        var answerAt: Double

        var count: Int { starts.count }

        /// How many steps are on screen `elapsed` seconds in.
        func shown(at elapsed: Double) -> Int {
            starts.prefix { $0 <= elapsed + 1e-9 }.count
        }

        func showsAnswer(at elapsed: Double) -> Bool {
            elapsed + 1e-9 >= answerAt
        }

        /// The step that came in last, which the underlines follow; nil before the first
        /// and once the cascade is over.
        func revealing(at elapsed: Double) -> Int? {
            guard !showsAnswer(at: elapsed) else { return nil }
            let shown = shown(at: elapsed)
            return shown > 0 ? shown - 1 : nil
        }

        /// The next moment something comes in, after `elapsed`; nil once the answer is there.
        func nextEvent(after elapsed: Double) -> Double? {
            if let next = starts.first(where: { $0 > elapsed + 1e-9 }) { return next }
            return showsAnswer(at: elapsed) ? nil : answerAt
        }

        /// Where to pick the schedule up with `shown` steps already on screen: the moment the
        /// last of them came in, so the next still gets its whole beat.
        func resumeElapsed(shown: Int) -> Double {
            guard shown > 0, !starts.isEmpty else { return 0 }
            return starts[min(shown, starts.count) - 1]
        }
    }

    /// How long a step stays the newest: its words to read and its data to find.
    static func gap(characters: Int, quotes: Int, reduceMotion: Bool = false) -> Double {
        let raw = minimumGap + Double(max(0, characters)) * secondsPerCharacter + Double(max(0, quotes)) * secondsPerQuote
        let gap = min(maximumGap, max(minimumGap, raw))
        return reduceMotion ? gap * reducedMotionScale : gap
    }

    /// One entry per step: the characters it shows and how many of its quotes are in the statement.
    static func schedule(characters: [Int], quotes: [Int], reduceMotion: Bool = false) -> Schedule {
        var starts: [Double] = []
        var cursor = lead
        for index in characters.indices {
            starts.append(cursor)
            let quoteCount = quotes.indices.contains(index) ? quotes[index] : 0
            cursor += gap(characters: characters[index], quotes: quoteCount, reduceMotion: reduceMotion)
        }
        // The last step's beat ends a little early: the answer only needs a breath after it.
        let answerAt = starts.last.map { max($0 + answerHold, cursor - (cursor - $0) / 2) } ?? lead
        return Schedule(starts: starts, answerAt: answerAt)
    }

    /// The step the voice is saying, from the statement's data it names: the step whose
    /// quotes it says most of. A tie goes to the first at or after `from` (the step on
    /// screen now), so a datum two steps share moves the explanation forward, not back.
    static func spokenStep(steps: [[String]], spoken: String?, from: Int? = nil) -> Int? {
        guard let spoken, !spoken.isEmpty else { return nil }
        let counts = steps.map { quotes in
            Set(quotes.map(StatementQuotes.key).filter { !$0.isEmpty && !StatementQuotes.ranges(of: $0, in: spoken).isEmpty }).count
        }
        guard let best = counts.max(), best > 0 else { return nil }
        let tied = counts.indices.filter { counts[$0] == best }
        if let from, let ahead = tied.first(where: { $0 >= from }) { return ahead }
        return tied.first
    }

    /// Steps on screen once the voice has named `spokenStep`: never fewer than before.
    static func shown(_ shown: Int, spokenStep: Int?, count: Int) -> Int {
        guard let spokenStep, spokenStep >= 0 else { return shown }
        return min(count, max(shown, spokenStep + 1))
    }
}
