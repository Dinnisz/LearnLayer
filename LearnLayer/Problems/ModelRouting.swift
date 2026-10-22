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
    /// Haiku without thinking got 4 of 14 keyed answers right; with this budget, most.
    static let haikuReasoningBudget = 4000
    /// A cheaper model that hasn't written anything by now is dropped for Sonnet.
    static let firstTextDeadline: TimeInterval = 30

    static let planKey = "learnLayerPlan"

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
    static func choice(route: SolverRoute, area: Area, hasFigure: Bool, plan: Plan = plan) -> Choice {
        let haikuThink = Choice(model: haiku, reasoningBudget: haikuReasoningBudget)
        let sonnetChoice = Choice(model: sonnet, reasoningBudget: nil)
        let geminiChoice = Choice(model: gemini, reasoningBudget: nil)
        if hasFigure {
            switch (area, plan) {
            case (.reading, _): return route == .fast ? haikuThink : geminiChoice
            case (_, .paid): return sonnetChoice
            case (_, .free): return geminiChoice
            }
        }
        switch (area, plan) {
        case (.reading, _): return route == .fast ? haikuThink : (plan == .paid ? sonnetChoice : geminiChoice)
        case (.math, .paid): return sonnetChoice
        case (.math, .free): return haikuThink
        case (.physicsChemistry, .paid): return geminiChoice
        case (.physicsChemistry, .free): return haikuThink
        case (.biologyGeology, _): return geminiChoice
        case (.other, _): return route == .fast ? haikuThink : sonnetChoice
        }
    }
}
