import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct OnboardingTests {
    private func freshDefaults() -> UserDefaults {
        let name = "onboarding-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func reduce(_ state: OnboardingState, _ events: OnboardingEvent...) -> (OnboardingState, [OnboardingEffect]) {
        var state = state
        var effects: [OnboardingEffect] = []
        for event in events {
            let result = OnboardingFlow.reduce(state, event)
            state = result.0
            effects += result.1
        }
        return (state, effects)
    }

    // MARK: Steps

    @Test func flowHasNineStepsAndNoSubjectStep() {
        #expect(OnboardingStep.allCases.map(\.rawValue) == ["welcome", "language", "mic", "talk", "permissions", "tryIt", "look", "plan", "done"])
        #expect(!OnboardingStep.allCases.map(\.rawValue).contains("subject"))
    }

    @Test func aLaterVersionShowsOnlyTheNewSteps() {
        #expect(OnboardingStep.steps(since: 0) == OnboardingStep.allCases)
        // Nothing was added after version 1, so a student who finished it sees the whole flow if asked again.
        #expect(OnboardingStep.steps(since: 1) == OnboardingStep.allCases)
    }

    // MARK: Transitions

    @Test func nextWalksEveryStepInOrderAndFinishes() {
        var state = OnboardingState.fresh()
        var visited = [state.current]
        var lastEffects: [OnboardingEffect] = []
        while !state.finished {
            let result = OnboardingFlow.reduce(state, .next)
            state = result.0
            lastEffects = result.1
            if !state.finished { visited.append(state.current) }
        }
        #expect(visited == OnboardingStep.allCases)
        #expect(lastEffects == [.complete])
        #expect(OnboardingStep.allCases.allSatisfy { state.status($0) == .done })
    }

    @Test func enteringTheMicAndTalkScreensAsksForTheirPermission() {
        var state = OnboardingState.fresh()
        var all: [OnboardingEffect] = []
        for _ in 0..<3 {
            let result = OnboardingFlow.reduce(state, .next)
            state = result.0
            all += result.1
        }
        #expect(state.current == .talk)
        #expect(all == [.requestPermission(.microphone), .requestPermission(.speech)])
    }

    @Test func backGoesToThePreviousStepAndKeepsStatuses() {
        let (state, _) = reduce(.fresh(), .next, .next)
        let (back, effects) = reduce(state, .back)
        #expect(back.current == .language)
        #expect(back.status(.welcome) == .done)
        #expect(back.status(.language) == .done)
        #expect(effects.isEmpty, "going back never asks a permission again")
    }

    @Test func backOnTheFirstStepDoesNothing() {
        let start = OnboardingState.fresh()
        let (state, effects) = reduce(start, .back)
        #expect(state == start)
        #expect(effects.isEmpty)
    }

    @Test func skipMarksTheStepSkippedAndMovesOn() {
        let (state, _) = reduce(.fresh(), .next, .next, .skip)
        #expect(state.current == .talk)
        #expect(state.status(.mic) == .skipped)
    }

    @Test func skippingTheLastStepStillFinishes() {
        var state = OnboardingState.fresh()
        state.current = .done
        let (end, effects) = reduce(state, .skip)
        #expect(end.finished)
        #expect(effects == [.complete])
    }

    @Test func skipAllEndsTheFlowWithoutMarkingAnythingDone() {
        let (state, effects) = reduce(.fresh(), .next, .skipAll)
        #expect(state.skippedAll)
        #expect(!state.finished)
        #expect(effects == [.complete])
        #expect(state.status(.welcome) == .done)
        #expect(state.status(.mic) == .skipped)
        #expect(state.status(.done) == .skipped)
    }

    @Test func aBlockedStepKeepsItsMarkOnNextButSkipOverridesIt() {
        var state = OnboardingState.fresh()
        state.current = .mic
        state.statuses[.mic] = .blocked(reason: "no microphone")
        #expect(reduce(state, .next).0.status(.mic) == .blocked(reason: "no microphone"))
        #expect(reduce(state, .skip).0.status(.mic) == .skipped)
    }

    // MARK: Permissions and relaunch

    @Test func permissionChangesAreRecorded() {
        let (state, effects) = reduce(.fresh(), .permissionChanged(.microphone, .granted))
        #expect(state.permissions[.microphone] == .granted)
        #expect(effects.isEmpty)
    }

    @Test func thePermissionsStepIsDoneOnceAllThreeAreAllowed() {
        var state = OnboardingState.fresh()
        state.current = .permissions
        let (partial, _) = reduce(state, .permissionChanged(.accessibility, .granted), .permissionChanged(.screenRecording, .grantedNeedsRelaunch))
        #expect(partial.status(.permissions) == .pending)
        let (all, _) = reduce(partial, .permissionChanged(.inputMonitoring, .granted))
        #expect(all.status(.permissions) == .done)
        #expect(all.current == .permissions)
    }

    @Test func relaunchRequestSavesTheResumePointAndRelaunches() {
        var state = OnboardingState.fresh()
        state.current = .permissions
        let (after, effects) = reduce(state, .relaunchRequested)
        #expect(after.resumeAfterRelaunch)
        #expect(after.current == .tryIt)
        #expect(after.status(.permissions) == .done)
        #expect(effects == [.relaunch])
    }

    @Test func relaunchResumedClearsTheFlag() {
        var state = OnboardingState.fresh()
        state.current = .tryIt
        state.resumeAfterRelaunch = true
        let (after, effects) = reduce(state, .relaunchResumed)
        #expect(!after.resumeAfterRelaunch)
        #expect(after.current == .tryIt)
        #expect(effects.isEmpty)
    }

    @Test func dismissCountsAndClosesButStaysResumable() {
        let (state, effects) = reduce(.fresh(), .next, .dismiss)
        #expect(state.dismissCount == 1)
        #expect(!state.finished && !state.skippedAll)
        #expect(effects == [.close])
    }

    @Test func resetStartsOver() {
        var state = OnboardingState.fresh()
        state.finished = true
        state.current = .done
        state.dismissCount = 2
        let (after, _) = reduce(state, .reset)
        #expect(after.current == .welcome)
        #expect(!after.finished)
        #expect(after.dismissCount == 0)
        #expect(after.steps.allSatisfy { after.status($0) == .pending })
    }

    // MARK: Persistence

    @Test func stateRoundTripsThroughJSON() throws {
        var state = OnboardingState.fresh(now: Date(timeIntervalSince1970: 1000))
        state.current = .look
        state.statuses[.mic] = .blocked(reason: "denied")
        state.permissions[.speech] = .denied
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(OnboardingState.self, from: data) == state)
    }

    @Test func storeSavesTheStateAndMirrorsTheKeys() {
        let defaults = freshDefaults()
        let store = OnboardingStore(defaults: defaults)
        var state = OnboardingState.fresh()
        state.resumeAfterRelaunch = true
        state.dismissCount = 1
        store.save(state)
        #expect(store.savedState == state)
        #expect(defaults.integer(forKey: "onboarding.version") == 1)
        #expect(defaults.bool(forKey: "onboarding.resumeAfterRelaunch"))
        #expect(defaults.integer(forKey: "onboarding.dismissCount") == 1)
        #expect(defaults.integer(forKey: "onboarding.completedVersion") == 0)
        state.finished = true
        store.save(state)
        #expect(defaults.integer(forKey: "onboarding.completedVersion") == 1)
    }

    // MARK: Launch decision and migration

    private let newUser = ExistingUserSignals(hasStudyData: false, hasAPIKey: false)

    @Test func aNewStudentSeesTheFlowFromTheStart() {
        let store = OnboardingStore(defaults: freshDefaults())
        guard case .show(let state) = store.launchDecision(existingUser: newUser) else {
            Issue.record("expected the flow")
            return
        }
        #expect(state.current == .welcome)
    }

    @Test func anExistingStudentIsMigratedOnceAndNeverForced() {
        let defaults = freshDefaults()
        let store = OnboardingStore(defaults: defaults)
        let existing = ExistingUserSignals(hasStudyData: true, hasAPIKey: false)
        #expect(store.launchDecision(existingUser: existing) == .migratedExistingUser)
        #expect(defaults.integer(forKey: "onboarding.completedVersion") == 1)
        #expect(store.launchDecision(existingUser: existing) == .none)
        let keyOnly = OnboardingStore(defaults: freshDefaults())
        #expect(keyOnly.launchDecision(existingUser: ExistingUserSignals(hasStudyData: false, hasAPIKey: true)) == .migratedExistingUser)
    }

    @Test func aFinishedFlowIsNotShownAgain() {
        let store = OnboardingStore(defaults: freshDefaults())
        var state = OnboardingState.fresh()
        state.finished = true
        store.save(state)
        #expect(store.launchDecision(existingUser: newUser) == .none)
    }

    @Test func aSkippedFlowIsNotShownAgainForThatVersion() {
        let store = OnboardingStore(defaults: freshDefaults())
        store.save(reduce(.fresh(), .skipAll).0)
        #expect(store.launchDecision(existingUser: newUser) == .none)
    }

    @Test func aKilledFlowResumesAtTheSavedStep() {
        let store = OnboardingStore(defaults: freshDefaults())
        let state = reduce(.fresh(), .next, .next, .next).0
        store.save(state)
        #expect(store.launchDecision(existingUser: newUser) == .show(state))
    }

    @Test func afterTwoDismissalsItStopsOpeningByItself() {
        let store = OnboardingStore(defaults: freshDefaults())
        let once = reduce(.fresh(), .next, .dismiss).0
        store.save(once)
        #expect(store.launchDecision(existingUser: newUser) == .show(once))
        let twice = reduce(once, .dismiss).0
        store.save(twice)
        #expect(store.launchDecision(existingUser: newUser) == .none)
    }

    @Test func aRelaunchResumeBeatsTheDismissalLimit() {
        let store = OnboardingStore(defaults: freshDefaults())
        var state = OnboardingState.fresh()
        state.current = .tryIt
        state.dismissCount = 2
        state.resumeAfterRelaunch = true
        store.save(state)
        #expect(store.launchDecision(existingUser: newUser) == .show(state))
    }

    @Test func aStateFromAnOlderVersionStartsFresh() {
        let store = OnboardingStore(defaults: freshDefaults())
        var old = OnboardingState.fresh()
        old.version = 0
        old.current = .look
        store.save(old)
        guard case .show(let state) = store.launchDecision(existingUser: newUser) else {
            Issue.record("expected the flow")
            return
        }
        #expect(state.current == .welcome)
    }

    // MARK: Coordinator

    @Test func theCoordinatorRunsEffectsAndSavesEveryStep() {
        let defaults = freshDefaults()
        let store = OnboardingStore(defaults: defaults)
        var asked: [PermissionKind] = []
        var relaunches = 0
        var completes = 0
        var actions = OnboardingCoordinator.Actions()
        actions.requestPermission = { asked.append($0) }
        actions.relaunch = { relaunches += 1 }
        actions.complete = { completes += 1 }
        let coordinator = OnboardingCoordinator(store: store, actions: actions)
        coordinator.start(existingUser: newUser)
        #expect(coordinator.isActive)
        coordinator.send(.next)
        coordinator.send(.next)
        #expect(asked == [.microphone])
        #expect(store.savedState?.current == .mic)
        coordinator.send(.next)
        coordinator.send(.next)
        #expect(coordinator.state.current == .permissions)
        coordinator.send(.relaunchRequested)
        #expect(relaunches == 1)
        #expect(defaults.bool(forKey: "onboarding.resumeAfterRelaunch"))
        coordinator.send(.skipAll)
        #expect(completes == 1)
        #expect(!coordinator.isActive)
    }

    @Test func theCoordinatorResumesAfterARelaunch() {
        let store = OnboardingStore(defaults: freshDefaults())
        var state = OnboardingState.fresh()
        state.current = .tryIt
        state.resumeAfterRelaunch = true
        store.save(state)
        let coordinator = OnboardingCoordinator(store: store, actions: .init())
        coordinator.start(existingUser: newUser)
        #expect(coordinator.state.current == .tryIt)
        #expect(!coordinator.state.resumeAfterRelaunch)
        #expect(store.savedState?.resumeAfterRelaunch == false)
    }
}
