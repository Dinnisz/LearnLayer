//
//  ConceptBelief.swift
//  LearnLayer
//
//  Hidden knowledge estimate per concept. Never drawn. A Beta belief of
//  "can do it without help", with forgetting that only fades confidence.
//

import Foundation

/// What moved the belief. Weights are the starting values from the design, not measured effects.
enum BeliefEvent: Equatable, Sendable {
    /// A similar question, right on the first try, without a hint.
    case similarCorrect
    case similarWrong
    /// A guided step or a check question, answered correctly.
    case guidedCorrect
    /// Asked again about the same concept within ten minutes.
    case reask
    /// A step of this concept was replayed at least twice.
    case replay
    /// "Explain better" on this concept.
    case explainBetter
    /// A harder question on the same concept, with no re-ask for a week.
    case harderQuiet
    /// Steps seen quickly, without a replay. Very weak.
    case fastSteps

    /// Base evidence, before difficulty scaling.
    var delta: (alpha: Double, beta: Double) {
        switch self {
        case .similarCorrect: (1.0, 0)
        case .similarWrong: (0, 1.0)
        case .guidedCorrect: (0.8, 0)
        case .reask: (0, 0.5)
        case .replay: (0, 0.3)
        case .explainBetter: (0, 0.5)
        case .harderQuiet: (0.2, 0)
        case .fastSteps: (0.05, 0)
        }
    }

    var confirmsSuccess: Bool {
        switch self {
        case .similarCorrect, .guidedCorrect: true
        default: false
        }
    }
}

/// Beta(α, β) for one concept, plus when the last piece of evidence arrived.
struct ConceptBelief: Equatable, Sendable, Codable {
    var conceptID: String
    var alpha: Double
    var beta: Double
    /// Unix seconds of the last evidence (not of a decay pass).
    var lastEvidence: Int
    var confirmedSuccesses: Int
    /// Set once the belief has been fluent, so later decay can read as rusty.
    var reachedFluent: Bool

    static let priorAlpha = 1.0
    static let priorBeta = 1.0
    /// Starting half-life. Each confirmed success lengthens it.
    static let baseHalfLifeDays = 45.0

    enum State: String, Equatable, Sendable {
        case new, learning, fluent, rusty
    }

    init(
        conceptID: String,
        alpha: Double = ConceptBelief.priorAlpha,
        beta: Double = ConceptBelief.priorBeta,
        lastEvidence: Int = 0,
        confirmedSuccesses: Int = 0,
        reachedFluent: Bool = false
    ) {
        self.conceptID = conceptID
        self.alpha = alpha
        self.beta = beta
        self.lastEvidence = lastEvidence
        self.confirmedSuccesses = confirmedSuccesses
        self.reachedFluent = reachedFluent
    }

    /// Expected "can do it without help".
    var probability: Double {
        let total = alpha + beta
        guard total > 0 else { return 0.5 }
        return alpha / total
    }

    /// Variance of the Beta. Low means the estimate has settled.
    var uncertainty: Double {
        let total = alpha + beta
        guard total > 0 else { return 1 }
        return (alpha * beta) / (total * total * (total + 1))
    }

    var hasEvidence: Bool { alpha + beta > Self.priorAlpha + Self.priorBeta + 0.05 }

    var state: State {
        if !hasEvidence { return .new }
        if reachedFluent && probability <= 0.75 { return .rusty }
        if probability < 0.35 { return .new }
        if probability > 0.75 && uncertainty < 0.05 { return .fluent }
        return .learning
    }

    /// Days of half-life. Grows with confirmed successes and never schedules a review.
    var halfLifeDays: Double { Self.baseHalfLifeDays * (1 + Double(confirmedSuccesses)) }

    /// Pull α and β toward the prior. Idempotent once `lastEvidence` is `now` only if called
    /// after evidence; decay itself does not move `lastEvidence`, so the caller passes the
    /// elapsed time explicitly and then may stamp `lastEvidence`.
    mutating func decay(days: Double) {
        guard days > 0 else { return }
        let factor = pow(0.5, days / halfLifeDays)
        alpha = Self.priorAlpha + (alpha - Self.priorAlpha) * factor
        beta = Self.priorBeta + (beta - Self.priorBeta) * factor
    }

    /// Fold one event in. `difficulty` is 1...5; a success on a harder question counts more,
    /// a miss on an easier one counts more.
    mutating func apply(_ event: BeliefEvent, difficulty: Int = 3) {
        let scale = Self.scale(difficulty: difficulty, success: event.delta.alpha > 0 && event.delta.beta == 0)
        alpha += event.delta.alpha * scale
        beta += event.delta.beta * (event.delta.alpha == 0 && event.delta.beta > 0
            ? Self.scale(difficulty: difficulty, success: false)
            : 1)
        if event.confirmsSuccess { confirmedSuccesses += 1 }
        if state == .fluent { reachedFluent = true }
    }

    /// Successes weigh more as difficulty rises; misses weigh more as it falls.
    static func scale(difficulty: Int, success: Bool) -> Double {
        let d = Double(min(5, max(1, difficulty)))
        if success { return 0.7 + 0.15 * d }
        return 1.45 - 0.15 * d
    }
}
