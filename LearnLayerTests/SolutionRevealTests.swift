import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// The worked solution comes in one step at a time, never all at once, with a clear
/// beat for each step, the answer after the last, and the voice never ahead of the screen.
@Suite @MainActor
struct SolutionRevealTests {
    // MARK: Pacing

    @Test func eachStepGetsABeatBetweenTheShortestAndTheLongest() {
        #expect(SolutionReveal.gap(characters: 0, quotes: 0) == SolutionReveal.minimumGap)
        #expect(SolutionReveal.gap(characters: 10_000, quotes: 9) == SolutionReveal.maximumGap)
        let short = SolutionReveal.gap(characters: 20, quotes: 0)
        let long = SolutionReveal.gap(characters: 60, quotes: 0)
        #expect(long > short)
        // Data to find in the statement takes time too.
        #expect(SolutionReveal.gap(characters: 20, quotes: 2) > short)
    }

    @Test func reduceMotionIsQuickerButStillOneByOne() {
        let normal = SolutionReveal.gap(characters: 40, quotes: 1)
        let reduced = SolutionReveal.gap(characters: 40, quotes: 1, reduceMotion: true)
        #expect(reduced < normal)
        #expect(reduced > 0.5)
    }

    @Test func theStepsComeInOneAfterAnotherNeverTogether() {
        let schedule = SolutionReveal.schedule(characters: [30, 80, 10, 50], quotes: [1, 0, 2, 0])
        #expect(schedule.count == 4)
        #expect(schedule.starts.first == SolutionReveal.lead)
        for (earlier, later) in zip(schedule.starts, schedule.starts.dropFirst()) {
            #expect(later - earlier >= SolutionReveal.minimumGap - 1e-9)
            #expect(later - earlier <= SolutionReveal.maximumGap + 1e-9)
        }
        // At no moment do two steps arrive at once: the count goes up by one at a time.
        var previous = 0
        for tick in stride(from: 0.0, through: schedule.answerAt + 1, by: 0.05) {
            let shown = schedule.shown(at: tick)
            #expect(shown - previous <= 1, "two steps at \(tick)")
            previous = shown
        }
        #expect(previous == 4)
    }

    @Test func nothingIsOnScreenBeforeTheLeadAndTheFirstStepComesThen() {
        let schedule = SolutionReveal.schedule(characters: [10, 10], quotes: [0, 0])
        #expect(schedule.shown(at: 0) == 0)
        #expect(schedule.revealing(at: 0) == nil)
        #expect(schedule.shown(at: SolutionReveal.lead) == 1)
        #expect(schedule.revealing(at: SolutionReveal.lead) == 0)
    }

    @Test func theAnswerComesAfterTheLastStepWithABreath() {
        let schedule = SolutionReveal.schedule(characters: [10, 40, 90], quotes: [0, 1, 0])
        let last = schedule.starts[2]
        #expect(schedule.answerAt >= last + SolutionReveal.answerHold - 1e-9)
        #expect(!schedule.showsAnswer(at: last))
        #expect(schedule.revealing(at: last) == 2)
        #expect(schedule.showsAnswer(at: schedule.answerAt))
        // Once the answer is there nothing is coming in any more.
        #expect(schedule.revealing(at: schedule.answerAt) == nil)
        #expect(schedule.nextEvent(after: schedule.answerAt) == nil)
    }

    @Test func theNextEventIsTheNextStepThenTheAnswer() {
        let schedule = SolutionReveal.schedule(characters: [10, 10], quotes: [0, 0])
        #expect(schedule.nextEvent(after: 0) == schedule.starts[0])
        #expect(schedule.nextEvent(after: schedule.starts[0]) == schedule.starts[1])
        #expect(schedule.nextEvent(after: schedule.starts[1]) == schedule.answerAt)
    }

    @Test func resumingGivesTheNextStepItsWholeBeat() {
        let schedule = SolutionReveal.schedule(characters: [10, 50, 20], quotes: [0, 0, 0])
        #expect(schedule.resumeElapsed(shown: 0) == 0)
        let resumed = schedule.resumeElapsed(shown: 2)
        #expect(resumed == schedule.starts[1])
        #expect(schedule.shown(at: resumed) == 2)
        #expect(schedule.nextEvent(after: resumed) == schedule.starts[2])
        // More than there are steps: picked up after the last.
        #expect(schedule.resumeElapsed(shown: 9) == schedule.starts[2])
    }

    @Test func aSolutionWithNoStepsHasOnlyTheAnswer() {
        let schedule = SolutionReveal.schedule(characters: [], quotes: [])
        #expect(schedule.count == 0)
        #expect(schedule.shown(at: 100) == 0)
        #expect(schedule.showsAnswer(at: SolutionReveal.lead))
    }

    // MARK: The voice

    private let steps = [["v0 = 12 m/s"], ["a = 2 m/s²", "t = 5 s"], ["v0 = 12 m/s", "t = 5 s"]]

    @Test func theSpokenStepIsTheOneWhoseDataIsSaid() {
        #expect(SolutionReveal.spokenStep(steps: steps, spoken: "Now take a = 2 m/s² for t = 5 s.") == 1)
        #expect(SolutionReveal.spokenStep(steps: steps, spoken: "It starts at v0 = 12 m/s and lasts t = 5 s.") == 2)
        #expect(SolutionReveal.spokenStep(steps: steps, spoken: "Nothing from the statement here.") == nil)
        #expect(SolutionReveal.spokenStep(steps: steps, spoken: nil) == nil)
        #expect(SolutionReveal.spokenStep(steps: steps, spoken: "") == nil)
    }

    @Test func aDatumTwoStepsShareMovesForwardNotBack() {
        // "v0 = 12 m/s" is in steps 0 and 2.
        #expect(SolutionReveal.spokenStep(steps: steps, spoken: "Recall v0 = 12 m/s.") == 0)
        #expect(SolutionReveal.spokenStep(steps: steps, spoken: "Recall v0 = 12 m/s.", from: 1) == 2)
        #expect(SolutionReveal.spokenStep(steps: steps, spoken: "Recall v0 = 12 m/s.", from: 2) == 2)
        // Nothing ahead: the first one.
        #expect(SolutionReveal.spokenStep(steps: [["x = 1"], ["x = 1"]], spoken: "x = 1", from: 5) == 0)
    }

    @Test func theVoiceBringsItsStepOnScreenAndNeverTakesOneAway() {
        #expect(SolutionReveal.shown(1, spokenStep: 2, count: 4) == 3)
        #expect(SolutionReveal.shown(3, spokenStep: 0, count: 4) == 3)
        #expect(SolutionReveal.shown(2, spokenStep: nil, count: 4) == 2)
        #expect(SolutionReveal.shown(2, spokenStep: 9, count: 4) == 4)
    }

    // MARK: The session

    #if DEBUG
    private func session() throws -> QuestionSession {
        let statement = "Um carro parte com v0 = 12 m/s e acelera com a = 2 m/s² durante t = 5 s."
        let json = #"{"subject":"Física","parts":[{"label":"1","asks":"Calcule a velocidade final.","hint":"Use v = v0 + a t.","answer":"22 m/s","cards":[{"title":"Dados","note":"Os dados.","latex":"","quotes":["v0 = 12 m/s"]},{"title":"Aceleração","note":"Durante 5 s.","latex":"","quotes":["a = 2 m/s²","t = 5 s"]},{"title":"Velocidade","note":"Somar.","latex":"v = 12 + 2 \\cdot 5 = 22"}]}]}"#
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let session = QuestionSession(question: ExamQuestion(
            label: "1", group: "1", pageIndex: 0, labelBounds: .zero,
            bounds: .zero, text: statement, groupText: statement
        ))
        session.debugShow(solution)
        session.debugOpen(.solution)
        return session
    }

    @Test func theWholeSolutionStartsWithNoStepsOnScreen() throws {
        let session = try session()
        #expect(session.totalSteps == 3)
        #expect(session.cascadingCount == 0)
        #expect(session.visibleSolutionSteps == 0)
        #expect(!session.cascadeFinished)
        // The final answer is there from the start, before any step.
        #expect(session.showsFinalAnswer)
        #expect(session.revealingStep == nil)
        // Nothing of the answer in the figure before the steps come in.
        #expect(!session.figureRevealed)
        #expect(session.figureStep == 0)
    }

    @Test func theStepComingInIsUnderlinedAndDrawnButTheMascotStaysPut() async throws {
        let session = try session()
        // A clock the cascade steps itself, held once two steps are in: a slow machine
        // cannot carry it past the moment checked here.
        let clock = SteppedClock()
        let run = Task {
            await session.runCascade(reduceMotion: true, now: { clock.now }) { seconds in
                if session.visibleSolutionSteps >= 2 { try? await Task.sleep(for: .seconds(3600)) }
                clock.now += seconds
            }
        }
        defer { run.cancel() }
        for _ in 0..<500 where session.visibleSolutionSteps < 2 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(session.visibleSolutionSteps == 2)
        #expect(session.revealingStep == 1)
        #expect(session.underlinedStep == 1)
        #expect(session.figureStep == 2)
        // The steps coming in never set the mascot off: only a click does.
        #expect(session.mascotFocusStep == nil)
        #expect(session.showsFinalAnswer)
        // The pointer still wins for the underlines.
        session.hover(step: 0, true)
        #expect(session.underlinedStep == 0)
    }

    @Test func theCascadeEndsWithEveryStepAndTheAnswer() async throws {
        let session = try session()
        await session.runCascade(reduceMotion: true)
        #expect(session.cascadingCount == nil)
        #expect(session.visibleSolutionSteps == 3)
        #expect(session.cascadeFinished)
        #expect(session.showsFinalAnswer)
        #expect(session.figureRevealed)
        #expect(session.mascotFocusStep == nil)
        // A solution already in stays in: running again changes nothing.
        await session.runCascade(reduceMotion: true)
        #expect(session.visibleSolutionSteps == 3)
    }

    @Test func theVoiceNamingALaterStepBringsItIn() async throws {
        let session = try session()
        // The cascade held at its first step, with no timer, so nothing races the checks.
        session.debugBeginCascade(shown: 1)
        #expect(session.visibleSolutionSteps == 1)
        session.voiceSaid("Accelerating at a = 2 m/s² for t = 5 s.")
        #expect(session.spokenStep == 1)
        #expect(session.visibleSolutionSteps == 2)
        // The voice underlines the step it names; it does not send the mascot anywhere.
        #expect(session.underlinedStep == 1)
        #expect(session.mascotFocusStep == nil)
        session.voiceSaid(nil)
        #expect(session.spokenStep == nil)
        #expect(session.visibleSolutionSteps == 2)
    }

    @Test func finishingShowsEverythingAtOnceForChecks() throws {
        let session = try session()
        session.finishCascade()
        #expect(session.cascadingCount == nil)
        #expect(session.visibleSolutionSteps == 3)
        #expect(session.cascadeFinished)
        #expect(session.showsFinalAnswer)
    }

    @Test func outsideTheWholeSolutionNothingCascades() throws {
        let session = try session()
        session.debugOpen(.hint)
        session.nextStep()
        #expect(session.cascadingCount == nil)
        #expect(session.revealingStep == nil)
        // After a hint the mascot stays put until it is clicked.
        #expect(session.mascotFocusStep == nil)
        #expect(session.guideSteps == [0])
    }

    private final class SteppedClock: @unchecked Sendable {
        var now: TimeInterval = 0
    }
    #endif
}
