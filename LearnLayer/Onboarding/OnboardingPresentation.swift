//
//  OnboardingPresentation.swift
//  LearnLayer
//

import SwiftUI

/// What the card shows around a screen, derived from the flow state. Pure, so a test can read it.
nonisolated enum OnboardingPresentation {
    struct Dot: Equatable, Sendable {
        var step: OnboardingStep
        var isCurrent: Bool
        var isPast: Bool
    }

    static func dots(_ state: OnboardingState) -> [Dot] {
        state.steps.enumerated().map { index, step in
            Dot(step: step, isCurrent: index == state.index, isPast: index < state.index)
        }
    }

    /// Back is there on every step but the first.
    static func canGoBack(_ state: OnboardingState) -> Bool { state.index > 0 }

    /// The last screen has nothing to skip.
    static func canSkip(_ state: OnboardingState) -> Bool { !state.isLast }

    /// The first step's Skip ends the whole flow (after a confirmation); the others skip one step.
    static func skipEndsFlow(_ state: OnboardingState) -> Bool { state.index == 0 }

    /// "Step 3 of 9", for VoiceOver.
    static func position(_ state: OnboardingState) -> (index: Int, total: Int) { (state.index + 1, state.steps.count) }

    /// Secondary text is dimmed white; with Increase Contrast it is brightened a little.
    static func secondaryOpacity(_ base: Double, increaseContrast: Bool) -> Double {
        increaseContrast ? min(1, base + 0.2) : base
    }

    /// The big button's label key. Screens with a better verb say it.
    static func primaryTitle(_ step: OnboardingStep) -> LocalizedStringKey {
        switch step {
        case .welcome: "Start"
        case .plan: "Use for free"
        case .done: "Start learning"
        default: "Continue"
        }
    }

    /// Steps whose own Skip-like secondary action says "Not now" instead of the top-right Skip.
    static func hasNotNow(_ step: OnboardingStep) -> Bool { step == .mic }

    // MARK: Choices

    static let attributionChoices = ["Instagram", "TikTok", "YouTube", "Friend", "Teacher", "Google", "Other"]

    /// The language the flow starts in: the Mac's first preferred language, Portuguese of any region → pt-PT.
    static func initialLanguage(preferred: [String]) -> OnboardingClips.Language {
        OnboardingClips.language(forLocale: preferred.first ?? "en")
    }

    static func locale(for language: OnboardingClips.Language) -> Locale {
        Locale(identifier: language == .pt ? "pt-PT" : "en")
    }

    static func preference(for language: OnboardingClips.Language) -> AppPreferences.Language {
        language == .pt ? .portuguese : .english
    }

    /// Debug: `-onboardingStep welcome` → that step. Nil when absent or unknown.
    static func debugStep(arguments: [String]) -> OnboardingStep? {
        guard let index = arguments.firstIndex(of: "-onboardingStep"), index + 1 < arguments.count else { return nil }
        return OnboardingStep(rawValue: arguments[index + 1])
    }

    static func debugReset(arguments: [String]) -> Bool { arguments.contains("-onboardingReset") }
}
