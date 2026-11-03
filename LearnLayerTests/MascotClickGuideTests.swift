import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// The mascot moves only when the student clicks it, and then it really explains: it goes
/// to each step's part (the figure, else the data in the statement) with that data
/// underlined in step with it. It is always the one sphere, never a pen or an arrow. The
/// final answer is on screen from the start and stays. What is already on screen is
/// highlighted, never written again.
@Suite @MainActor
struct MascotClickGuideTests {
    // MARK: Pacing and steps

    @Test func eachStepGetsABeatLongEnoughToTravelAndRead() {
        #expect(MascotGuide.beat(characters: 0, quotes: 0) == MascotGuide.minimumBeat)
        #expect(MascotGuide.beat(characters: 10_000, quotes: 20) == MascotGuide.maximumBeat)
        #expect(MascotGuide.beat(characters: 40, quotes: 2) > MascotGuide.beat(characters: 40, quotes: 0))
        #expect(MascotGuide.beat(characters: 40, quotes: 1, reduceMotion: true) < MascotGuide.beat(characters: 40, quotes: 1))
        // Longer than the figure takes to start magnifying, so the zoom is seen.
        #expect(MascotGuide.minimumBeat > FigureFocusGeometry.zoomDelay * 2)
    }

    @Test func aClickWalksTheSolutionFromTheOpenStepAndAHintsStepOnly() {
        #expect(MascotGuide.steps(isSolution: true, isHint: false, selected: nil, current: 0, count: 3) == [0, 1, 2])
        #expect(MascotGuide.steps(isSolution: true, isHint: false, selected: 1, current: 0, count: 3) == [1, 2])
        #expect(MascotGuide.steps(isSolution: true, isHint: false, selected: 9, current: 0, count: 3) == [2])
        #expect(MascotGuide.steps(isSolution: false, isHint: true, selected: nil, current: 2, count: 3) == [1])
        #expect(MascotGuide.steps(isSolution: false, isHint: true, selected: nil, current: 0, count: 3).isEmpty)
        #expect(MascotGuide.steps(isSolution: false, isHint: false, selected: nil, current: 2, count: 3).isEmpty)
        #expect(MascotGuide.steps(isSolution: true, isHint: false, selected: nil, current: 0, count: 0).isEmpty)
    }

    @Test func besideADatumTheSphereCoversNoWordsOfTheText() {
        let text = CGRect(x: 100, y: 50, width: 400, height: 120)
        let datum = CGRect(x: 180, y: 90, width: 60, height: 16)
        let size = 84.0
        let room = MascotGuide.spot(beside: datum, text: text, bounds: CGSize(width: 1200, height: 800), bodySize: size)
        #expect(room.x - size / 2 >= text.maxX)
        #expect(room.y == datum.midY)
        // No room on the right: it waits on the left of the text instead.
        let tight = MascotGuide.spot(beside: datum, text: text, bounds: CGSize(width: 520, height: 800), bodySize: size)
        #expect(tight.x + size / 2 <= text.minX)
    }

    // MARK: One sphere, never an arrow

    @Test func theBodyIsAlwaysTheSphere() {
        #expect(VoiceMascot.bodyShape == .orb)
        for shape in [MascotShape.orb, .pen, .arrow] {
            let frame = VoiceMascot.frame(
                phase: .presenting, speaking: true, level: 0.5, focus: 0, drawingCount: 2, reduceMotion: false, shape: shape
            )
            #expect(frame.shape == .orb, "asked for \(shape), still the sphere")
        }
    }

    @Test func theBodyNeverMorphsIntoAnArrowEvenWhenAFrameAsksForOne() {
        var frame = VoiceMascot.frame(phase: .presenting, speaking: true, level: 0.5, focus: 0, drawingCount: 2, reduceMotion: false)
        frame.shape = .arrow
        frame.pointing = true
        let body = MascotBodyState()
        for tick in 0..<120 {
            let look = body.advance(frame: frame, time: 1_000 + Double(tick) / 60)
            #expect(!look.morph.isShaped)
            #expect(look.morph.arrow < 1e-6 && look.morph.pen < 1e-6)
        }
    }

    @Test func everyMarkSendsTheSphereNotAPenOrAnArrow() {
        let spot = MarkRect(x: 0, y: 0, width: 42, height: 42)
        let box = MarkRect(x: 10, y: 20, width: 30, height: 40)
        for kind in [SpeechMarkLayout.Kind.circle, .underline, .arrow] {
            #expect(OrbAim.plan(kind: kind, placed: box, ink: nil, spot: spot).shape == .orb)
        }
        #expect(OrbAim.plan(kind: .circle, placed: nil, ink: box, spot: spot).shape == .orb)
    }

    // MARK: Same formula, other notation

    @Test func fractionsMatchASlash() {
        #expect(VoiceCanvasPlan.isOnScreen("\\frac{d}{t}", onScreen: ["v = d/t"]))
        #expect(VoiceCanvasPlan.isOnScreen("v = d/t", onScreen: ["v = \\frac{d}{t}"]))
        #expect(VoiceCanvasPlan.isOnScreen("\\dfrac{a+b}{2}", onScreen: ["m = (a+b)/2"]))
    }

    @Test func multiplicationSignsMatch() {
        for screen in ["F = m · a", "F = m × a", "F = m*a", "F=m\\cdot a", "F = m \\times a"] {
            #expect(VoiceCanvasPlan.isOnScreen("F = m \\cdot a", onScreen: [screen]), "\(screen)")
        }
    }

    @Test func subscriptsAndSuperscriptsMatch() {
        #expect(VoiceCanvasPlan.isOnScreen("v_0 = 12", onScreen: ["v₀ = 12"]))
        #expect(VoiceCanvasPlan.isOnScreen("x^2 + 1", onScreen: ["y = x² + 1"]))
        #expect(VoiceCanvasPlan.isOnScreen("x^{2}+1", onScreen: ["x^2 + 1"]))
    }

    @Test func leftRightAndBracesAreIgnored() {
        #expect(VoiceCanvasPlan.isOnScreen("\\left( a + b \\right)^2", onScreen: ["(a+b)²"]))
    }

    @Test func decimalCommaMatchesPoint() {
        #expect(VoiceCanvasPlan.isOnScreen("t = 2.5", onScreen: ["t = 2,5 s"]))
        #expect(VoiceCanvasPlan.isOnScreen("t = 2{,}5", onScreen: ["t = 2.5 s"]))
    }

    @Test func unitSpacingIsIgnored() {
        #expect(VoiceCanvasPlan.isOnScreen("a = 2\\,\\text{m/s}^2", onScreen: ["a = 2 m/s²"]))
        #expect(VoiceCanvasPlan.isOnScreen("v = 12 \\mathrm{m/s}", onScreen: ["v=12m/s"]))
    }

    @Test func theSidesOfAnEqualsMatchEitherWay() {
        #expect(VoiceCanvasPlan.isOnScreen("22 = v", onScreen: ["v = 22"]))
        #expect(VoiceCanvasPlan.isOnScreen("m a = F", onScreen: ["F = m a"]))
        #expect(!VoiceCanvasPlan.isOnScreen("v = 23", onScreen: ["v = 22"]))
    }

    @Test func shortFormulasMatchOnlyWholeTokens() {
        #expect(VoiceCanvasPlan.isOnScreen("t", onScreen: ["durante t = 5 s"]))
        #expect(VoiceCanvasPlan.isOnScreen("12", onScreen: ["v0 = 12 m/s"]))
        #expect(!VoiceCanvasPlan.isOnScreen("1", onScreen: ["v0 = 12 m/s"]))
        #expect(!VoiceCanvasPlan.isOnScreen("x", onScreen: ["max = 3"]))
    }

    // MARK: Nothing re-written

    @Test func aFormulaAlreadyOnScreenIsNotWrittenAgain() {
        let statement = "Um carro parte com v0 = 12 m/s e acelera com a = 2 m/s²."
        #expect(VoiceCanvasPlan.isOnScreen("v_0 = 12", onScreen: [statement]))
        #expect(VoiceCanvasPlan.isOnScreen("v_{0}=12", onScreen: [statement]))
        #expect(VoiceCanvasPlan.isOnScreen("v = 12 + 2 \\cdot 5", onScreen: ["Velocidade v = 12 + 2 · 5 = 22"]))
        #expect(!VoiceCanvasPlan.isOnScreen("v = v_0 + a t", onScreen: [statement]))
        // A lone symbol counts only as a whole token on screen.
        #expect(VoiceCanvasPlan.isOnScreen("a", onScreen: [statement]))
        #expect(!VoiceCanvasPlan.isOnScreen("x", onScreen: [statement]))
        #expect(!VoiceCanvasPlan.isOnScreen("v", onScreen: [statement]))

        let drawing = [VoiceDrawingCommand.formula(latex: "v = v_0 + a t")]
        // The formula the marks land on is in the statement: only the new one is written.
        let written = VoiceCanvasPlan.formulas(drawing: drawing, presented: "v_0 = 12", started: [0], onScreen: [statement])
        #expect(written.count == 1)
        #expect(written.allSatisfy { !VoiceCanvasPlan.isOnScreen($0, onScreen: [statement]) })
        #expect(VoiceCanvasPlan.formulas(drawing: drawing, presented: "v_0 = 12", started: [0]).count == 2)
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

    @Test func askingForTheSolutionNeverMovesTheMascot() async throws {
        let session = try session()
        #expect(session.mascotFocusStep == nil)
        #expect(!session.isGuiding)
        // Not while the steps come in, not when they are all in, not when the voice names one.
        let run = Task { await session.runCascade(reduceMotion: true) }
        for _ in 0..<200 where session.visibleSolutionSteps < 1 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(session.visibleSolutionSteps >= 1)
        #expect(session.mascotFocusStep == nil)
        session.voiceSaid("Accelerating at a = 2 m/s² for t = 5 s.")
        #expect(session.mascotFocusStep == nil)
        await run.value
        #expect(session.mascotFocusStep == nil)
        #expect(!session.isGuiding)
    }

    @Test func theFinalAnswerIsVisibleFromTheStartAndStays() async throws {
        let session = try session()
        #expect(session.visibleSolutionSteps == 0)
        #expect(session.showsFinalAnswer)
        let run = Task { await session.runCascade(reduceMotion: true) }
        var seen: [Bool] = []
        for _ in 0..<300 where !session.cascadeFinished {
            seen.append(session.showsFinalAnswer)
            try await Task.sleep(for: .milliseconds(20))
        }
        await run.value
        seen.append(session.showsFinalAnswer)
        #expect(seen.allSatisfy { $0 }, "the answer never leaves while the steps come in")
        session.mascotClicked(reduceMotion: true)
        #expect(session.showsFinalAnswer)
        session.stopGuide()
        #expect(session.showsFinalAnswer)
    }

    @Test func aClickSendsTheMascotToTheFirstStepWithItsDataUnderlined() throws {
        let session = try session()
        #expect(session.mascotClicked(reduceMotion: true))
        defer { session.stopGuide() }
        #expect(session.isGuiding)
        #expect(session.mascotFocusStep == 0)
        // Its data is underlined the moment it is there, and the step is on screen.
        #expect(session.underlinedStep == 0)
        #expect(session.visibleSolutionSteps >= 1)
        // The figure is drawn up to that step, not the finished picture.
        #expect(session.figureStep == 1)
        #expect(!session.figureRevealed)
    }

    @Test func theMascotMovesOnToTheNextStepByItself() async throws {
        let session = try session()
        session.mascotClicked(reduceMotion: true)
        defer { session.stopGuide() }
        #expect(session.mascotFocusStep == 0)
        for _ in 0..<250 where session.mascotFocusStep == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(session.mascotFocusStep == 1)
        #expect(session.underlinedStep == 1)
        #expect(session.visibleSolutionSteps >= 2)
    }

    @Test func aSecondClickOrPickingAStepStopsIt() throws {
        let session = try session()
        session.finishCascade()
        session.mascotClicked(reduceMotion: true)
        #expect(session.mascotClicked(reduceMotion: true), "the click is used to stop it")
        #expect(session.mascotFocusStep == nil)

        session.mascotClicked(reduceMotion: true)
        session.select(step: 2)
        #expect(session.mascotFocusStep == nil)
        #expect(session.underlinedStep == 2)

        session.mascotClicked(reduceMotion: true)
        #expect(session.mascotFocusStep == 2, "from the step open")
        session.cancel()
        #expect(session.mascotFocusStep == nil)
    }

    @Test func eachStepIsSaidWhileTheMascotIsOnIt() async throws {
        let session = try session()
        var said: [(step: Int, focus: Int?)] = []
        let steps = session.guideSteps
        #expect(!steps.isEmpty)
        session.mascotClicked(reduceMotion: true) { step in
            said.append((step, session.mascotFocusStep))
        }
        defer { session.stopGuide() }
        for _ in 0..<400 where session.isGuiding { try await Task.sleep(for: .milliseconds(20)) }
        #expect(said.map(\.step) == steps)
        #expect(said.allSatisfy { $0.step == $0.focus }, "the voice says the step the body is on")
    }

    @Test func stoppingTheGuideStopsTheVoiceWaitingOnAStep() async throws {
        let session = try session()
        var started = 0
        session.mascotClicked(reduceMotion: true) { _ in
            started += 1
            try? await Task.sleep(for: .seconds(30))
        }
        try await Task.sleep(for: .milliseconds(50))
        session.stopGuide()
        try await Task.sleep(for: .milliseconds(100))
        #expect(started == 1)
        #expect(session.mascotFocusStep == nil)
    }

    @Test func whatIsSaidIsWordsNotTheFormula() throws {
        let session = try session()
        for step in session.guideSteps {
            let spoken = try #require(session.spokenStepText(step))
            #expect(!spoken.isEmpty)
            #expect(!spoken.contains("\\"), "no LaTeX is read aloud")
        }
    }

    @Test func narrationIsEuropeanPortuguese() {
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: TutorLanguage.settingKey)
        defer { defaults.set(saved, forKey: TutorLanguage.settingKey) }
        defaults.set("pt-PT", forKey: TutorLanguage.settingKey)
        #expect(VoiceTutorSession.narrationLocale == "pt-PT")
        let pick = SpeechVoicePlan.selection(locale: VoiceTutorSession.narrationLocale, storedVoice: "", model: AISettings.speechModel)
        #expect(pick.voice == SpeechVoicePlan.europeanPortugueseVoice)
    }

    @Test func narrationFollowsTheAppLanguage() {
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: TutorLanguage.settingKey)
        defer { defaults.set(saved, forKey: TutorLanguage.settingKey) }
        defaults.set("en", forKey: TutorLanguage.settingKey)
        #expect(VoiceTutorSession.narrationLocale == "en-US")
        defaults.set("pt-PT", forKey: TutorLanguage.settingKey)
        #expect(VoiceTutorSession.narrationLocale == "pt-PT")
    }

    @Test func withNothingToExplainTheClickGoesToTalk() throws {
        let session = try session()
        session.debugOpen(.tryIt)
        #expect(!session.mascotClicked(reduceMotion: false))
        #expect(session.mascotFocusStep == nil)
    }

    @Test func whatIsOnScreenIsKnownSoItIsNotWrittenAgain() throws {
        let session = try session()
        session.finishCascade()
        let shown = session.onScreenText
        #expect(shown.contains(session.question.text))
        #expect(shown.contains { $0.contains("Velocidade") })
        #expect(VoiceCanvasPlan.isOnScreen("v_0 = 12", onScreen: shown))
        #expect(VoiceCanvasPlan.isOnScreen("v = 12 + 2 \\cdot 5 = 22", onScreen: shown))
    }
    #endif
}
