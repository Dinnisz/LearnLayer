import Foundation
import Testing
@testable import LearnLayer

/// The invisible brain: beliefs, observed preferences, the explanation plan,
/// and the on-device graph. Nothing here is a review queue.
@Suite
struct MemoryBrainTests {
    private func store() -> MemoryStore { MemoryStore(fileURL: nil) }

    private func quiet(_ suffix: String) -> String {
        var n = 0
        while true {
            let text = "quiet-\(suffix)-\(n)"
            if !(10..<22).contains(ExplanationPlanner.stableBucket(text)) { return text }
            n += 1
        }
    }

    // MARK: Beliefs

    @Test func aCorrectAnswerRaisesConfidenceAndAMissLowersIt() {
        var belief = ConceptBelief(conceptID: "local/derivadas")
        let before = belief.probability
        belief.apply(.similarCorrect, difficulty: 3)
        #expect(belief.probability > before)
        #expect(belief.confirmedSuccesses == 1)
        let mid = belief.probability
        belief.apply(.similarWrong, difficulty: 3)
        #expect(belief.probability < mid)
    }

    @Test func difficultyScalesSuccessUpAndMissesDown() {
        #expect(ConceptBelief.scale(difficulty: 5, success: true) > ConceptBelief.scale(difficulty: 1, success: true))
        #expect(ConceptBelief.scale(difficulty: 1, success: false) > ConceptBelief.scale(difficulty: 5, success: false))
    }

    @Test func decayPullsTowardThePriorWithoutSchedulingAnything() {
        var belief = ConceptBelief(conceptID: "local/limites", alpha: 10, beta: 2, lastEvidence: 0, confirmedSuccesses: 2, reachedFluent: true)
        let before = belief.probability
        belief.decay(days: belief.halfLifeDays)
        #expect(belief.probability < before)
        #expect(belief.probability > 0.5)
        #expect(belief.lastEvidence == 0)
        #expect(belief.halfLifeDays == 45 * 3)
    }

    @Test func aSuccessLendsALittleEvidenceToThePrerequisite() {
        let memory = store()
        memory.linkPrereq("local/limites", of: "local/derivadas")
        let before = memory.belief(for: "local/limites").alpha
        memory.observe(.similarCorrect, concept: "local/derivadas", difficulty: 3)
        #expect(memory.belief(for: "local/limites").alpha > before)
    }

    // MARK: Preferences

    @Test func fewerThanFiveEventsStaysAtTheDefault() {
        let memory = store()
        memory.observe(.mascot(.analogy), area: "math", state: .learning, kind: .exercise)
        memory.observe(.mascot(.analogy), area: "math", state: .learning, kind: .exercise)
        #expect(memory.emphasis(.analogy, area: "math", state: .learning, kind: .exercise) == .default)
    }

    @Test func repeatedAnalogyAsksCrossTheHysteresis() {
        let memory = store()
        for _ in 0..<6 {
            memory.observe(.mascot(.analogy), area: "math", state: .learning, kind: .exercise)
        }
        #expect(memory.emphasis(.analogy, area: "math", state: .learning, kind: .exercise) == .more)
        #expect(PreferenceEstimate.level(x: 0.2, previous: .more, events: 6, frozen: false) == .more)
        #expect(PreferenceEstimate.level(x: 0.1, previous: .more, events: 6, frozen: false) == .default)
        #expect(PreferenceEstimate.level(x: 0.4, previous: .default, events: 4, frozen: false) == .default)
    }

    @Test func oldSignalsWeighLess() {
        let now = Date()
        let fresh = StoredSignal(dimension: .visual, context: "math|learning|exercise", direction: 1, weight: 1, at: now)
        let old = StoredSignal(dimension: .visual, context: "math|learning|exercise", direction: 1, weight: 1, at: now.addingTimeInterval(-60 * 86_400))
        let recent = PreferenceEstimate.value(signals: Array(repeating: fresh, count: 6), dimension: .visual, context: "math|learning|exercise", now: now).x
        let faded = PreferenceEstimate.value(signals: Array(repeating: old, count: 6), dimension: .visual, context: "math|learning|exercise", now: now).x
        #expect(faded < recent)
        #expect(PreferenceEstimate.decayedWeight(1, ageDays: 30) == 0.5)
    }

    @Test func aRequestedEmphasisThatDoesNotHelpFreezes() {
        var outcomes: [StoredOutcome] = []
        for _ in 0..<4 { outcomes.append(StoredOutcome(dimension: .visual, emphasis: .more, correct: false, at: Date())) }
        outcomes.append(StoredOutcome(dimension: .visual, emphasis: .default, correct: true, at: Date()))
        #expect(PreferenceEstimate.shouldFreeze(outcomes: outcomes, dimension: .visual))
        let memory = store()
        for outcome in outcomes { memory.observeOutcome(dimension: outcome.dimension, emphasis: outcome.emphasis, correct: outcome.correct) }
        #expect(memory.emphasis(.visual, area: "math", state: .learning, kind: .exercise) == .default)
    }

    @Test func algebraFollowsMistakesNotRequests() {
        let memory = store()
        for _ in 0..<8 {
            memory.observe(.explainBetter(.algebra), area: "math", state: .learning, kind: .exercise)
        }
        #expect(memory.emphasis(.algebra, area: "math", state: .learning, kind: .exercise) == .default)
        #expect(PreferenceEstimate.attributions(.explainBetter(.algebra)).isEmpty)
        memory.observeSkill("chain-rule", correct: false)
        memory.observeSkill("chain-rule", correct: false)
        #expect(memory.emphasis(.algebra, area: "math", state: .learning, kind: .exercise) == .more)
    }

    @Test func thePlanDoesNotNameALearningStyle() {
        let plan = ExplanationPlanner.plan(PlannerInput(question: quiet("style"), kind: .exercise))
        #expect(!plan.promptBlock.contains("\"style\""))
        #expect(!plan.promptBlock.lowercased().contains("learner"))
        #expect(PreferenceDimension.allCases.map(\.rawValue).contains("style") == false)
    }

    // MARK: Planner

    @Test func aNewExerciseOpensOnAHintWithTheSolutionOneTapAway() {
        let plan = ExplanationPlanner.plan(PlannerInput(question: quiet("exercise"), kind: .exercise, state: .new, adaptationsEnabled: false))
        #expect(plan.hintFirst)
        #expect(plan.revealFinalResult == "on_tap")
    }

    @Test func mostraTudoOpensTheFullSolution() {
        let plan = ExplanationPlanner.plan(PlannerInput(
            question: quiet("all"), kind: .exercise, state: .new, adaptationsEnabled: false, utterance: "mostra tudo"
        ))
        #expect(!plan.hintFirst)
        #expect(plan.revealFinalResult == "inline")
        #expect(PedagogicalFloor.requestsFullReveal("Mostra-me tudo"))
        #expect(!PedagogicalFloor.requestsFullReveal("dá-me uma pista"))
    }

    @Test func aFormulaIsDirect() {
        let plan = ExplanationPlanner.plan(PlannerInput(question: quiet("formula"), kind: .formula, state: .new, adaptationsEnabled: false))
        #expect(plan.mode == "direct")
        #expect(!plan.hintFirst)
        #expect(plan.revealFinalResult == "inline")
    }

    @Test func aFluentConceptCollapsesToText() {
        let plan = ExplanationPlanner.plan(PlannerInput(question: quiet("fluent"), kind: .formula, state: .fluent, adaptationsEnabled: false))
        #expect(plan.collapseRoutineSteps)
        #expect(plan.maxSteps <= 3)
        #expect(plan.channel == "text")
    }

    @Test func examEveStaysShortAndDoesNotQuiz() {
        let plan = ExplanationPlanner.plan(PlannerInput(
            question: quiet("eve"), kind: .exercise, state: .learning, examEve: true, adaptationsEnabled: false
        ))
        #expect(plan.maxSteps <= 3)
        #expect(!plan.checkQuestion)
        #expect(plan.hintFirst)
    }

    @Test func gamingAsksForAHintAndSkipsTheLecture() {
        let plan = ExplanationPlanner.plan(PlannerInput(
            question: quiet("game"), kind: .exercise, state: .learning, gaming: true, adaptationsEnabled: false
        ))
        #expect(plan.hintFirst)
        #expect(plan.revealFinalResult == "on_tap")
        #expect(!plan.checkQuestion)
        #expect(ExplanationPlanner.looksLikeGaming(resultOnly: 4, withinSeconds: 600))
        #expect(!ExplanationPlanner.looksLikeGaming(resultOnly: 3, withinSeconds: 600))
    }

    @Test func turningAdaptationsOffIgnoresAVisualHabit() {
        let ignored = ExplanationPlanner.plan(PlannerInput(
            question: quiet("visual"), kind: .formula, state: .learning, adaptationsEnabled: false, visual: .more
        ))
        #expect(!ignored.pointer)
        let kept = ExplanationPlanner.plan(PlannerInput(
            question: quiet("visual"), kind: .formula, state: .learning, adaptationsEnabled: true, visual: .more
        ))
        #expect(kept.pointer)
        #expect(kept.voiceStyle == "pointing")
    }

    @Test func lessAnalogyClearsTheAnchors() {
        let plan = ExplanationPlanner.plan(PlannerInput(
            question: quiet("anchor"), kind: .formula, state: .learning, adaptationsEnabled: true,
            anchors: ["o carro"], analogy: .less
        ))
        #expect(plan.anchors.isEmpty)
    }

    @Test func theValidatorCatchesASolutionThatOpensBeforeTheHint() {
        let plan = ExplanationPlanner.plan(PlannerInput(question: quiet("check"), kind: .exercise, state: .new, adaptationsEnabled: false))
        let issues = PlanValidator.issues(
            plan: plan,
            steps: [PlanValidator.Step(kind: "step", focus: "algebra")],
            voiceCharacters: 0
        )
        #expect(issues.contains("hintFirst"))
    }

    // MARK: Graph, privacy

    @Test func recordingAQuestionCanBeReopenedAndDeletingTombstonesIt() {
        let memory = store()
        let id = memory.record(QuestionRecord(
            text: "Qual é a derivada de x^2?", documentName: "exame.pdf", page: 2,
            concepts: ["local/derivadas"], kind: .exercise, language: "pt-PT",
            explanationJSON: "{\"steps\":[{\"text\":\"2x\"}]}", area: "math"
        ))
        #expect(memory.explanationJSON(forQuestion: id)?.contains("2x") == true)
        let again = memory.record(QuestionRecord(
            text: "Qual é a derivada de x^2?", documentName: nil, page: nil,
            concepts: ["local/derivadas"], kind: .exercise, language: "pt-PT", explanationJSON: nil, area: "math"
        ))
        #expect(again == id)
        memory.delete(nodeID: id)
        #expect(memory.liveNodes.contains { $0.id == id } == false)
        #expect(memory.explanationJSON(forQuestion: id) == nil)
    }

    @Test func migratingStudyDropsDueDatesAndKeepsTheQuestion() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let study = folder.appendingPathComponent("study.json")
        let body = """
        {"cards":[{"equationText":"x^2 + 1","topic":"Derivadas","subject":"Matemática","documentName":"exame.pdf","pageIndex":3,"due":"2099-01-01","grade":"DUE-SENTINEL","script":{"equation":"x^2 + 1"}}]}
        """
        try body.write(to: study, atomically: true, encoding: .utf8)
        let memory = store()
        memory.migrateStudyIfNeeded(studyURL: study)
        let exported = try #require(memory.exportData())
        let text = try #require(String(data: exported, encoding: .utf8))
        #expect(text.contains("x^2 + 1"))
        #expect(!text.contains("DUE-SENTINEL"))
        #expect(FileManager.default.fileExists(atPath: study.path))
    }

    @Test func syncStaysNilUntilConsentAndTheSealHidesTheQuestion() throws {
        let memory = store()
        let secret = "pergunta secreta 42"
        memory.record(QuestionRecord(
            text: secret, documentName: nil, page: nil, concepts: ["local/segredo"],
            kind: .exercise, language: "pt-PT", explanationJSON: nil, area: "math"
        ))
        let key = Data(repeating: 7, count: 32)
        #expect(memory.syncPackage(key: key) == nil)
        var consent = memory.consent
        consent.memorySync = true
        memory.setConsent(consent)
        let package = try #require(memory.syncPackage(key: key))
        let encoded = try JSONEncoder().encode(package)
        let visible = try #require(String(data: encoded, encoding: .utf8))
        #expect(!visible.contains(secret))
        let sealed = try #require(package.nodes.first { $0.kind == "question" })
        let opened = try #require(MemoryCipher.open(.init(combined: Data(base64Encoded: sealed.payload)!), key: key))
        #expect(String(data: opened, encoding: .utf8)?.contains(secret) == true)
        let round = MemoryCipher.seal(Data("olá".utf8), key: key)
        #expect(MemoryCipher.open(round, key: key) == Data("olá".utf8))
    }

    @Test func analyticsStayNilUntilConsentAndNeverCarryTheQuestion() throws {
        let memory = store()
        var plan = ExplanationPlanner.plan(PlannerInput(question: quiet("event"), kind: .exercise, adaptationsEnabled: false))
        plan.anchors = ["pergunta secreta 42"]
        plan.standing = ["pergunta secreta 42"]
        #expect(memory.analyticsEvent(area: "math", concept: "local/segredo", kind: .exercise, plan: plan, hintCount: 1, replayCount: 0) == nil)
        var consent = memory.consent
        consent.productAnalytics = true
        memory.setConsent(consent)
        let event = try #require(memory.analyticsEvent(area: "math", concept: "local/segredo", kind: .exercise, plan: plan, hintCount: 1, replayCount: 0))
        let encoded = try JSONEncoder().encode(event)
        let text = try #require(String(data: encoded, encoding: .utf8))
        #expect(!text.contains("pergunta secreta"))
        #expect(event.hintCount == 1)
        #expect(plan.withoutText.anchors.isEmpty)
    }
}
