//
//  ModelRouting.swift
//  LearnLayer
//

import Foundation

/// Which model writes the first answer, from the subject, the plan and
/// whether a figure goes with the question. Chosen from a blind-judged
/// comparison on IAVE exams (October 2026). Sonnet stays the fallback: an
/// unreadable reply, no text within `firstTextDeadline`, or "Explain better"
/// all go to `AISettings.strongModel`.
enum ModelRouting {
    enum Area: String, CaseIterable {
        case math, physicsChemistry, biologyGeology, reading, other
    }

    enum Plan: String {
        case free, paid
    }

    struct Choice: Equatable {
        var model: String
        /// `reasoning.max_tokens`; nil leaves reasoning off.
        var reasoningBudget: Int?
    }

    static let haiku = "anthropic/claude-haiku-5.5"
    static let sonnet = "anthropic/claude-sonnet-5.5"
    static let gemini = "google/gemini-3.8-flash"
    /// Haiku without thinking got 4 of 14 keyed answers right; with 2000
    /// thinking tokens it matched 4000 (judge 8.7) and was faster.
    static let haikuReasoningBudget = 2000
    /// A cheaper model that hasn't written anything by now is dropped for Sonnet.
    static let firstTextDeadline: TimeInterval = 30

    static let planKey = "learnLayerPlan"

    /// Routing switch, `cheapFirst` by default (23/23 vs 22/23 for `current`
    /// at about the same cost in the October paid A/B). `current` is the routing above (A);
    /// `cheapFirst` (B) answers first with Gemini or Haiku-with-thinking and
    /// leaves Sonnet to the existing escalations (a failed answer/symbolic
    /// check, unreadable JSON, no text in time). Set with
    /// `defaults write … learnLayerRouting cheapFirst` or the launch
    /// argument `-learnLayerRouting cheapFirst`.
    enum Config: String, CaseIterable {
        case current, cheapFirst
    }

    static let configKey = "learnLayerRouting"

    static var config: Config {
        Config(rawValue: UserDefaults.standard.string(forKey: configKey) ?? "") ?? .cheapFirst
    }

    /// No payments yet: everyone is on the paid routing unless set to free.
    static var plan: Plan {
        Plan(rawValue: UserDefaults.standard.string(forKey: planKey) ?? "") ?? .paid
    }

    static func area(of subject: String?) -> Area {
        guard let subject, !subject.isEmpty else { return .other }
        let name = subject.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        let short = name.trimmingCharacters(in: .whitespaces)
        if short == "bg" || ["biolog", "geolog"].contains(where: name.contains) {
            return .biologyGeology
        }
        if short == "fq" || short == "fqa" || ["fisic", "phys", "quim", "chem"].contains(where: name.contains) {
            return .physicsChemistry
        }
        if ["matem", "math", "macs", "calc", "algebr", "geometr", "statist", "estatist"].contains(where: name.contains) {
            return .math
        }
        let reading = ["portugu", "ingles", "english", "frances", "french", "alema", "german", "espanhol", "spanish",
                       "histor", "geograf", "geograph", "filosof", "philosoph", "literat", "latim", "latin", "econom", "sociolog", "psicolog"]
        if reading.contains(where: name.contains) { return .reading }
        return .other
    }

    /// `route` is the classifier's; `hasFigure` is true when page images are sent.
    static func choice(route: SolverRoute, area: Area, hasFigure: Bool, plan: Plan = plan, config: Config = config) -> Choice {
        if config == .cheapFirst { return cheapFirstChoice(route: route, area: area, hasFigure: hasFigure) }
        let haikuThink = Choice(model: haiku, reasoningBudget: haikuReasoningBudget)
        let sonnetChoice = Choice(model: sonnet, reasoningBudget: nil)
        let geminiChoice = Choice(model: gemini, reasoningBudget: nil)
        if hasFigure {
            if plan == .free { return geminiChoice }
            return area == .math || area == .other ? sonnetChoice : geminiChoice
        }
        switch (area, plan) {
        case (.math, .paid): return sonnetChoice
        case (.math, .free), (.biologyGeology, .free), (.reading, .free): return haikuThink
        case (.physicsChemistry, _), (.biologyGeology, .paid), (.reading, .paid): return geminiChoice
        case (.other, _): return route == .fast ? haikuThink : sonnetChoice
        }
    }

    /// Config B. Never Sonnet first: Gemini reads every figure page (it read
    /// figures as well as Sonnet in the October comparison at a fraction of
    /// the price) and answers physics, chemistry, biology and reading;
    /// maths, and a question whose subject is unknown, go to Haiku with
    /// thinking (4/14 without thinking, matched Sonnet's judge score with it).
    static func cheapFirstChoice(route: SolverRoute, area: Area, hasFigure: Bool) -> Choice {
        let haikuThink = Choice(model: haiku, reasoningBudget: haikuReasoningBudget)
        let geminiChoice = Choice(model: gemini, reasoningBudget: nil)
        if hasFigure { return geminiChoice }
        switch area {
        case .math, .other: return haikuThink
        case .physicsChemistry, .biologyGeology, .reading: return geminiChoice
        }
    }

    /// The model for "Explain better" (the student asks again). A keeps
    /// Sonnet. B tries Gemini first, unless Gemini already wrote the answer
    /// being replaced or Sonnet already answered, then Sonnet.
    static func explainBetterModel(firstModel: String, solvedByStronger: Bool, config: Config = config) -> String {
        guard config == .cheapFirst, !solvedByStronger, firstModel != gemini else { return AISettings.strongModel }
        return gemini
    }
}
