//
//  OnboardingStore.swift
//  LearnLayer
//

import Foundation

/// What the app already knows about the student when the flow first runs, to tell a new
/// install from an update. Injected so a test can say either.
struct ExistingUserSignals: Equatable, Sendable {
    var hasStudyData: Bool
    var hasAPIKey: Bool
    var isExisting: Bool { hasStudyData || hasAPIKey }
}

/// What to do at launch.
enum OnboardingLaunchDecision: Equatable, Sendable {
    /// Open the flow with this state (new run, or resuming).
    case show(OnboardingState)
    /// Nothing to show.
    case none
    /// An existing student on their first launch of a build with onboarding:
    /// marked finished, never forced. The notch may show a one-time hint.
    case migratedExistingUser
}

/// Keys under `onboarding.*`. The state JSON is the truth; the other keys mirror parts of it
/// so they can be read without decoding.
struct OnboardingStore {
    static let versionKey = "onboarding.version"
    static let completedVersionKey = "onboarding.completedVersion"
    static let stateKey = "onboarding.state"
    static let resumeAfterRelaunchKey = "onboarding.resumeAfterRelaunch"
    static let dismissCountKey = "onboarding.dismissCount"
    /// Stops dismissCount from hiding the flow forever: two Esc presses end the automatic opening.
    static let maxAutomaticDismissals = 2

    var defaults: UserDefaults = .standard

    var completedVersion: Int { defaults.integer(forKey: Self.completedVersionKey) }

    var savedState: OnboardingState? {
        guard let data = defaults.data(forKey: Self.stateKey) else { return nil }
        return try? JSONDecoder().decode(OnboardingState.self, from: data)
    }

    func save(_ state: OnboardingState) {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: Self.stateKey) }
        defaults.set(OnboardingStep.currentVersion, forKey: Self.versionKey)
        defaults.set(state.resumeAfterRelaunch, forKey: Self.resumeAfterRelaunchKey)
        defaults.set(state.dismissCount, forKey: Self.dismissCountKey)
        if state.finished { defaults.set(state.version, forKey: Self.completedVersionKey) }
    }

    func clear() {
        for key in [Self.versionKey, Self.completedVersionKey, Self.stateKey, Self.resumeAfterRelaunchKey, Self.dismissCountKey] {
            defaults.removeObject(forKey: key)
        }
    }

    /// The rule at launch.
    /// - Finished the current version: nothing.
    /// - Skipped everything for this version: nothing (Settings can start it again).
    /// - Never saw onboarding but already uses the app: counts as finished (migration), once.
    /// - A relaunch was requested: resume where the state says.
    /// - Closed with Esc twice: stop opening by itself.
    /// - Otherwise: show the saved state, or a fresh one (only the steps added since the last finished version).
    func launchDecision(existingUser: ExistingUserSignals, now: Date = Date()) -> OnboardingLaunchDecision {
        let completed = completedVersion
        if completed >= OnboardingStep.currentVersion { return .none }
        let saved = savedState
        if saved == nil, completed == 0, existingUser.isExisting {
            defaults.set(OnboardingStep.currentVersion, forKey: Self.completedVersionKey)
            defaults.set(OnboardingStep.currentVersion, forKey: Self.versionKey)
            return .migratedExistingUser
        }
        if let saved {
            if saved.skippedAll, saved.version >= OnboardingStep.currentVersion { return .none }
            if saved.resumeAfterRelaunch { return .show(saved) }
            if saved.dismissCount >= Self.maxAutomaticDismissals { return .none }
            if saved.version >= OnboardingStep.currentVersion, !saved.finished { return .show(saved) }
        }
        return .show(.fresh(completedVersion: completed, now: now))
    }
}
