//
//  ObservedPreferences.swift
//  LearnLayer
//
//  Habits noticed from what the student does, per step kind. Numbers only:
//  there is no style label, in storage, in the prompt, or on screen.
//

import Foundation

/// A dimension of the explanation, relative to the universal default (0).
enum PreferenceDimension: String, Codable, CaseIterable, Sendable {
    case analogy, visual, algebra, voice, help
}

/// What a step was doing, so a tap is attributed to that kind and not to the whole explanation.
enum StepFocus: String, Codable, CaseIterable, Sendable {
    case analogy, visual, algebra, rule, numeric, result
}

/// How far a dimension sits from the default. One step either way, never a type of student.
enum Emphasis: String, Codable, Equatable, Sendable {
    case less, `default`, more

    var promptValue: String {
        switch self {
        case .less: "less"
        case .default: "default"
        case .more: "more"
        }
    }
}

/// A question the student asked the mascot, classified in the same request.
enum MascotAsk: String, Codable, Sendable {
    case example, analogy, showGraph, stepByStep, why
}

/// One observable action. Algebra detail is not learned from these; it comes from labeled mistakes.
enum PreferenceSignal: Equatable, Sendable {
    case mascot(MascotAsk)
    /// "Explain better" on one step, or on the whole explanation when `focus` is nil.
    case explainBetter(StepFocus?)
    case hint(StepFocus)
    case replay(StepFocus)
    case expand(StepFocus)
    /// Collapsed steps of this kind were left closed across several encounters.
    case neverExpand(StepFocus)
    case interruptVoice(StepFocus)
    case dragGraph
    /// Asked for the whole solution. More structure next time, never a lecture.
    case showSolution
}

struct StoredSignal: Equatable, Sendable, Codable {
    var dimension: PreferenceDimension
    /// "user" or "area|state|kind", for example "physics|learning|exercise".
    var context: String
    /// +1 asks for more of the dimension, −1 for less.
    var direction: Double
    var weight: Double
    var at: Date
}

struct StoredOutcome: Equatable, Sendable, Codable {
    var dimension: PreferenceDimension
    var emphasis: Emphasis
    var correct: Bool
    var at: Date
}

/// A procedure the student gets wrong, separate from what they ask for.
struct SkillState: Equatable, Sendable, Codable {
    var id: String
    var wrong: Int
    var right: Int

    /// More intermediate lines where they miss, fewer where they already have it.
    var emphasis: Emphasis {
        if wrong >= 2 && wrong > right { return .more }
        if right >= 4 && wrong == 0 { return .less }
        return .default
    }
}

enum PreferenceEstimate {
    static let minimumEvents = 5
    static let kappa = 5.0
    static let kappa2 = 3.0
    static let halfLifeDays = 30.0
    /// Leave the default at ±0.30, return at ±0.15.
    static let leave = 0.30
    static let back = 0.15

    static func decayedWeight(_ weight: Double, ageDays: Double) -> Double {
        guard ageDays > 0 else { return weight }
        return weight * pow(0.5, ageDays / halfLifeDays)
    }

    /// Shrinkage toward 0, then toward the user's own estimate. Fewer than five events stays at 0.
    static func value(
        signals: [StoredSignal],
        dimension: PreferenceDimension,
        context: String,
        now: Date
    ) -> (x: Double, events: Int) {
        let mine = signals.filter { $0.dimension == dimension }
        let events = mine.count
        guard events >= minimumEvents else { return (0, events) }
        let user = aggregate(mine, now: now)
        let local = mine.filter { $0.context == context }
        let localValue = aggregate(local, now: now)
        let n = localValue.mass
        let x = (n * localValue.mean + kappa2 * user.mean) / (n + kappa2)
        return (x, events)
    }

    /// Hysteresis so a noisy signal does not flip the level on every question.
    static func level(x: Double, previous: Emphasis, events: Int, frozen: Bool) -> Emphasis {
        if frozen || events < minimumEvents { return .default }
        switch previous {
        case .default:
            if x >= leave { return .more }
            if x <= -leave { return .less }
            return .default
        case .more:
            if x < back { return x <= -leave ? .less : .default }
            return .more
        case .less:
            if x > -back { return x >= leave ? .more : .default }
            return .less
        }
    }

    /// A requested emphasis that does not help, after about four checks, goes back to the default.
    static func shouldFreeze(outcomes: [StoredOutcome], dimension: PreferenceDimension) -> Bool {
        let more = outcomes.filter { $0.dimension == dimension && $0.emphasis == .more }
        let base = outcomes.filter { $0.dimension == dimension && $0.emphasis == .default }
        guard more.count >= 4, !base.isEmpty else { return false }
        let moreRate = Double(more.filter(\.correct).count) / Double(more.count)
        let baseRate = Double(base.filter(\.correct).count) / Double(base.count)
        return moreRate <= baseRate
    }

    /// Where a signal lands. Algebra is absent on purpose: mistakes own that dimension.
    static func attributions(_ signal: PreferenceSignal) -> [(PreferenceDimension, Double, Double)] {
        switch signal {
        case .mascot(let ask):
            switch ask {
            case .example, .analogy: return [(.analogy, 1, 1.0)]
            case .showGraph: return [(.visual, 1, 1.0)]
            case .stepByStep: return [(.help, 1, 1.0)]
            case .why: return [(.help, 1, 0.4)]
            }
        case .explainBetter(let focus):
            if let focus, let dimension = dimension(for: focus), dimension != .algebra {
                return [(dimension, 1, 0.7)]
            }
            return []
        case .hint(let focus):
            if let dimension = dimension(for: focus), dimension != .algebra {
                return [(dimension, 1, 0.6), (.help, 1, 0.6)]
            }
            return [(.help, 1, 0.6)]
        case .replay(let focus):
            guard let dimension = dimension(for: focus), dimension != .algebra else { return [] }
            return [(dimension, 1, 0.4)]
        case .expand(let focus):
            guard let dimension = dimension(for: focus), dimension != .algebra else { return [] }
            return [(dimension, 1, 0.3)]
        case .neverExpand(let focus):
            guard let dimension = dimension(for: focus), dimension != .algebra else { return [] }
            return [(dimension, -1, 0.1)]
        case .interruptVoice(let focus):
            var rows: [(PreferenceDimension, Double, Double)] = [(.voice, -1, 0.3)]
            if focus == .analogy { rows.append((.analogy, -1, 0.3)) }
            return rows
        case .dragGraph:
            return [(.visual, 1, 0.3)]
        case .showSolution:
            return [(.help, -1, 0.8)]
        }
    }

    static func dimension(for focus: StepFocus) -> PreferenceDimension? {
        switch focus {
        case .analogy: .analogy
        case .visual: .visual
        case .algebra: .algebra
        case .rule, .numeric, .result: nil
        }
    }

    private static func aggregate(_ signals: [StoredSignal], now: Date) -> (mean: Double, mass: Double) {
        var mass = 0.0
        var signed = 0.0
        for signal in signals {
            let days = max(0, now.timeIntervalSince(signal.at) / 86_400)
            let weight = decayedWeight(signal.weight, ageDays: days)
            mass += weight
            signed += weight * signal.direction
        }
        let mean = mass == 0 ? 0 : signed / (mass + kappa)
        return (mean, mass)
    }
}
