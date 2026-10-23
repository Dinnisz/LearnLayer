//
//  OnboardingFlow.swift
//  LearnLayer
//

import Foundation

/// The screens of the first-run flow, in order. The raw value is stored, so it never changes.
enum OnboardingStep: String, CaseIterable, Codable, Sendable {
    case welcome, language, mic, talk, permissions, tryIt, look, plan, done

    /// The flow version that introduced this step. A later version shows only the steps
    /// added since the one the student finished.
    var addedIn: Int { 1 }

    static let currentVersion = 1

    /// The steps a student still has to see, given the version they last finished (0 = never).
    static func steps(since completedVersion: Int) -> [OnboardingStep] {
        let new = allCases.filter { $0.addedIn > completedVersion }
        return new.isEmpty ? allCases : new
    }
}

enum OnboardingStepStatus: Codable, Equatable, Sendable {
    case pending
    case done
    case skipped
    case blocked(reason: String)
}

/// Everything the flow remembers. Saved as JSON after every transition.
struct OnboardingState: Codable, Equatable, Sendable {
    var version: Int
    /// The path for this run: all steps, or only the ones added since the last finished version.
    var steps: [OnboardingStep]
    var current: OnboardingStep
    var statuses: [OnboardingStep: OnboardingStepStatus]
    var permissions: [PermissionKind: PermissionStatus]
    var skippedAll: Bool
    var finished: Bool
    /// Times the student closed the card with Esc. Two is enough: it stops opening by itself.
    var dismissCount: Int
    /// Set just before a relaunch that macOS needs for a permission, cleared when the app is back.
    var resumeAfterRelaunch: Bool
    var startedAt: Date?

    static func fresh(completedVersion: Int = 0, now: Date? = nil) -> OnboardingState {
        let path = OnboardingStep.steps(since: completedVersion)
        return OnboardingState(
            version: OnboardingStep.currentVersion,
            steps: path,
            current: path[0],
            statuses: Dictionary(uniqueKeysWithValues: path.map { ($0, .pending) }),
            permissions: [:],
            skippedAll: false,
            finished: false,
            dismissCount: 0,
            resumeAfterRelaunch: false,
            startedAt: now
        )
    }

    var isLast: Bool { current == steps.last }
    var index: Int { steps.firstIndex(of: current) ?? 0 }

    func status(_ step: OnboardingStep) -> OnboardingStepStatus { statuses[step] ?? .pending }
}

enum OnboardingEvent: Equatable, Sendable {
    case next
    case back
    case skip
    /// "Skip everything" from the ⋯ menu: the flow ends, nothing is marked done.
    case skipAll
    case permissionChanged(PermissionKind, PermissionStatus)
    /// The student pressed Restart after a grant that macOS applies on relaunch.
    case relaunchRequested
    /// The app came back from that relaunch.
    case relaunchResumed
    /// Esc: close the card, resume next launch (up to twice).
    case dismiss
    /// Start again from the first step (Settings › Rever a introdução).
    case reset
}

/// What the coordinator must do after a transition. The reducer never does any of it.
enum OnboardingEffect: Equatable, Sendable {
    case requestPermission(PermissionKind)
    case relaunch
    /// The flow is over (finished or skipped): open the main window.
    case complete
    /// The card closes but the flow stays resumable.
    case close
}

enum OnboardingFlow {
    /// The permissions step is done once these are allowed (the global talk key is optional).
    static let requiredOnPermissionsStep: [PermissionKind] = [.accessibility, .screenRecording, .inputMonitoring]

    static func reduce(_ state: OnboardingState, _ event: OnboardingEvent, now: Date? = nil) -> (OnboardingState, [OnboardingEffect]) {
        var state = state
        if state.startedAt == nil { state.startedAt = now }
        switch event {
        case .next:
            return advance(state, marking: .done)
        case .skip:
            return advance(state, marking: .skipped)
        case .back:
            guard state.index > 0 else { return (state, []) }
            state.current = state.steps[state.index - 1]
            return (state, [])
        case .skipAll:
            for step in state.steps where state.status(step) == .pending { state.statuses[step] = .skipped }
            state.skippedAll = true
            return (state, [.complete])
        case .permissionChanged(let kind, let status):
            state.permissions[kind] = status
            if state.current == .permissions,
               OnboardingFlow.requiredOnPermissionsStep.allSatisfy({ state.permissions[$0]?.isGranted == true }) {
                state.statuses[.permissions] = .done
            }
            return (state, [])
        case .relaunchRequested:
            state.resumeAfterRelaunch = true
            if state.current == .permissions {
                if state.status(.permissions) == .pending { state.statuses[.permissions] = .done }
                if let next = nextStep(after: .permissions, in: state) { state.current = next }
            }
            return (state, [.relaunch])
        case .relaunchResumed:
            state.resumeAfterRelaunch = false
            return (state, [])
        case .dismiss:
            state.dismissCount += 1
            return (state, [.close])
        case .reset:
            var fresh = OnboardingState.fresh(now: now)
            fresh.dismissCount = 0
            return (fresh, [])
        }
    }

    private static func nextStep(after step: OnboardingStep, in state: OnboardingState) -> OnboardingStep? {
        guard let i = state.steps.firstIndex(of: step), i + 1 < state.steps.count else { return nil }
        return state.steps[i + 1]
    }

    private static func advance(_ state: OnboardingState, marking mark: OnboardingStepStatus) -> (OnboardingState, [OnboardingEffect]) {
        var state = state
        // A step already marked (a permission arrived, or a blocked reason) keeps its mark when Next is pressed.
        if state.status(state.current) == .pending || mark == .skipped && state.status(state.current) != .done {
            state.statuses[state.current] = mark
        }
        guard let next = nextStep(after: state.current, in: state) else {
            state.finished = true
            return (state, [.complete])
        }
        state.current = next
        return (state, entryEffects(for: next))
    }

    /// Permission prompts with a visible reason: asked when their screen appears.
    private static func entryEffects(for step: OnboardingStep) -> [OnboardingEffect] {
        switch step {
        case .mic: [.requestPermission(.microphone)]
        case .talk: [.requestPermission(.speech)]
        default: []
        }
    }
}
