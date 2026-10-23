//
//  OnboardingCoordinator.swift
//  LearnLayer
//

import Foundation
import Observation

/// Runs the effects of the onboarding reducer. It owns the current state and saves it after every
/// event. No UI yet: the card, the notch prompts and the sample question come with the next phase.
@MainActor @Observable
final class OnboardingCoordinator {
    /// The impure side of the flow, in closures so a test can record them.
    struct Actions {
        var requestPermission: (PermissionKind) -> Void = { PermissionMonitor.shared.request($0) }
        var relaunch: () -> Void = { AppRelaunch.now() }
        var complete: () -> Void = {}
        var close: () -> Void = {}
    }

    private(set) var state: OnboardingState
    private(set) var isActive = false
    private let store: OnboardingStore
    private let actions: Actions

    init(store: OnboardingStore = OnboardingStore(), actions: Actions = Actions(), state: OnboardingState = .fresh()) {
        self.store = store
        self.actions = actions
        self.state = state
    }

    /// Decides at launch. Returns the decision so the app can show a hint after a migration.
    @discardableResult
    func start(existingUser: ExistingUserSignals) -> OnboardingLaunchDecision {
        let decision = store.launchDecision(existingUser: existingUser)
        if case .show(let saved) = decision {
            state = saved
            isActive = true
            if saved.resumeAfterRelaunch { send(.relaunchResumed) } else { store.save(state) }
        }
        return decision
    }

    /// A manual run (Settings › Rever a introdução): starts again, whatever was finished before.
    func begin() {
        state = OnboardingState.fresh(now: Date())
        isActive = true
        store.save(state)
    }

    #if DEBUG
    /// `-onboardingStep <id>`: opens the flow on that screen, for screenshots. No permission is asked.
    func debugJump(to step: OnboardingStep) {
        if !state.steps.contains(step) { state = .fresh(now: Date()) }
        state.current = step
        isActive = true
        store.save(state)
    }
    #endif

    func send(_ event: OnboardingEvent) {
        let (next, effects) = OnboardingFlow.reduce(state, event, now: Date())
        state = next
        store.save(state)
        for effect in effects { run(effect) }
    }

    private func run(_ effect: OnboardingEffect) {
        switch effect {
        case .requestPermission(let kind): actions.requestPermission(kind)
        case .relaunch: actions.relaunch()
        case .complete:
            isActive = false
            actions.complete()
        case .close:
            isActive = false
            actions.close()
        }
    }
}
