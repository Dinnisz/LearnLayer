import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct ModelRoutingTests {
    @Test func subjectsMapToAreas() {
        #expect(ModelRouting.area(of: "Matemática A") == .math)
        #expect(ModelRouting.area(of: "MACS") == .math)
        #expect(ModelRouting.area(of: "Física e Química A") == .physicsChemistry)
        #expect(ModelRouting.area(of: "FQ") == .physicsChemistry)
        #expect(ModelRouting.area(of: "Biologia e Geologia") == .biologyGeology)
        #expect(ModelRouting.area(of: "BG") == .biologyGeology)
        #expect(ModelRouting.area(of: "Português") == .reading)
        #expect(ModelRouting.area(of: "Inglês") == .reading)
        #expect(ModelRouting.area(of: "História A") == .reading)
        #expect(ModelRouting.area(of: "Geografia A") == .reading)
        #expect(ModelRouting.area(of: "Filosofia") == .reading)
        #expect(ModelRouting.area(of: nil) == .other)
        #expect(ModelRouting.area(of: "Desenho") == .other)
    }

    @Test func paidPlanRouting() {
        let sonnet = ModelRouting.Choice(model: ModelRouting.sonnet, reasoningBudget: nil)
        let gemini = ModelRouting.Choice(model: ModelRouting.gemini, reasoningBudget: nil)
        #expect(ModelRouting.choice(route: .strong, area: .math, hasFigure: false, plan: .paid, config: .current) == sonnet)
        #expect(ModelRouting.choice(route: .strong, area: .physicsChemistry, hasFigure: false, plan: .paid, config: .current) == gemini)
        #expect(ModelRouting.choice(route: .strong, area: .biologyGeology, hasFigure: false, plan: .paid, config: .current) == gemini)
        #expect(ModelRouting.choice(route: .fast, area: .reading, hasFigure: false, plan: .paid, config: .current) == gemini)
        #expect(ModelRouting.choice(route: .strong, area: .math, hasFigure: true, plan: .paid, config: .current) == sonnet)
        #expect(ModelRouting.choice(route: .strong, area: .physicsChemistry, hasFigure: true, plan: .paid, config: .current) == gemini)
        #expect(ModelRouting.choice(route: .strong, area: .other, hasFigure: false, plan: .paid, config: .current) == sonnet)
    }

    @Test func freePlanRouting() {
        let haikuThink = ModelRouting.Choice(model: ModelRouting.haiku, reasoningBudget: 2000)
        let gemini = ModelRouting.Choice(model: ModelRouting.gemini, reasoningBudget: nil)
        #expect(ModelRouting.choice(route: .strong, area: .math, hasFigure: false, plan: .free, config: .current) == haikuThink)
        #expect(ModelRouting.choice(route: .strong, area: .biologyGeology, hasFigure: false, plan: .free, config: .current) == haikuThink)
        #expect(ModelRouting.choice(route: .fast, area: .reading, hasFigure: false, plan: .free, config: .current) == haikuThink)
        #expect(ModelRouting.choice(route: .strong, area: .physicsChemistry, hasFigure: false, plan: .free, config: .current) == gemini)
        for area in ModelRouting.Area.allCases {
            #expect(ModelRouting.choice(route: .strong, area: area, hasFigure: true, plan: .free, config: .current) == gemini)
            if area != .other {
                for route in [SolverRoute.fast, .strong] {
                    #expect(ModelRouting.choice(route: route, area: area, hasFigure: false, plan: .free, config: .current).model != ModelRouting.sonnet)
                }
            }
        }
    }

    @Test func haikuAlwaysThinksAndOthersDoNot() {
        for area in ModelRouting.Area.allCases {
            for route in [SolverRoute.fast, .strong] {
                for figure in [false, true] {
                    for plan in [ModelRouting.Plan.free, .paid] {
                        let choice = ModelRouting.choice(route: route, area: area, hasFigure: figure, plan: plan)
                        #expect((choice.model == ModelRouting.haiku) == (choice.reasoningBudget != nil))
                    }
                }
            }
        }
    }

    @Test func fallbackIsSonnet() {
        #expect(ModelRouting.sonnet == AISettings.strongModel)
        #expect(ModelRouting.firstTextDeadline == 30)
    }

    @Test func noTextInTimeIsReported() async {
        await #expect(throws: SolutionProvider.NoTextInTime.self) {
            _ = try await SolutionProvider.withFirstTextDeadline(0.05, onPartial: { _ in }) { _, _ in
                try await Task.sleep(for: .seconds(3600))
                return 1
            }
        }
    }

    @Test func textInTimeKeepsTheAnswer() async throws {
        var seen: [String] = []
        let value = try await SolutionProvider.withFirstTextDeadline(0.2, onPartial: { seen.append($0) }) { pass, _ in
            pass("{")
            try await Task.sleep(for: .seconds(0.4))
            return 7
        }
        #expect(value == 7)
        #expect(seen == ["{"])
    }

    /// The API answered with Haiku thinking for ~30 s where the app expected Gemini (CDI3 2025/26 Q2, 8 Nov 2026):
    /// a model that is thinking is not given up on, and nothing of its thinking reaches the student's panel.
    @Test func thinkingBeforeTheFirstWordsIsNotGivenUpOn() async throws {
        var seen: [String] = []
        let value = try await SolutionProvider.withFirstTextDeadline(0.1, onPartial: { seen.append($0) }) { pass, thinking in
            thinking()
            try await Task.sleep(for: .seconds(0.3))
            pass("{")
            return 3
        }
        #expect(value == 3)
        #expect(seen == ["{"])
    }

    @Test func aSolutionAskedWithoutStreamingMayTakeLongerThanOtherCalls() {
        #expect(OpenRouterClient.plainSolutionTimeout >= 180)
    }

    @Test func portuguesePromptRulesOutBrazilianForms() {
        let system = ProblemPrompt.system(language: "Portuguese (Portugal)")
        #expect(system.contains("European Portuguese"))
        #expect(system.contains("você"))
        #expect(system.contains("facto"))
        #expect(system.contains("registra"))
        #expect(!ProblemPrompt.system(language: "English").contains("European Portuguese"))
    }

    @Test func newModelsArePriced() {
        #expect(ModelPrice.rate(for: "google/gemini-3.8-flash").outputPerMillion == 4.125)
        #expect(ModelPrice.rate(for: "z-ai/glm-5.3-flash").inputPerMillion == 0.0052)
        #expect(ModelPrice.rate(for: "anthropic/claude-haiku-5.5").outputPerMillion == 0.5)
        #expect(ModelPrice.rate(for: "deepseek/deepseek-v4.1-flash").inputPerMillion == 0.045)
        #expect(ModelPrice.rate(for: AISettings.lessonModel).outputPerMillion == 0.50)
    }
}

@Suite @MainActor
struct CheapFirstRoutingTests {
    let haikuThink = ModelRouting.Choice(model: ModelRouting.haiku, reasoningBudget: ModelRouting.haikuReasoningBudget)
    let gemini = ModelRouting.Choice(model: ModelRouting.gemini, reasoningBudget: nil)

    @Test func neverStartsOnSonnet() {
        for area in ModelRouting.Area.allCases {
            for figure in [false, true] {
                for route in [SolverRoute.fast, .strong] {
                    let choice = ModelRouting.choice(route: route, area: area, hasFigure: figure, plan: .paid, config: .cheapFirst)
                    #expect(choice.model != ModelRouting.sonnet)
                }
            }
        }
    }

    @Test func cheapFirstRouting() {
        #expect(ModelRouting.choice(route: .strong, area: .math, hasFigure: false, config: .cheapFirst) == haikuThink)
        #expect(ModelRouting.choice(route: .strong, area: .other, hasFigure: false, config: .cheapFirst) == haikuThink)
        #expect(ModelRouting.choice(route: .strong, area: .math, hasFigure: true, config: .cheapFirst) == gemini)
        #expect(ModelRouting.choice(route: .strong, area: .other, hasFigure: true, config: .cheapFirst) == gemini)
        #expect(ModelRouting.choice(route: .strong, area: .physicsChemistry, hasFigure: false, config: .cheapFirst) == gemini)
        #expect(ModelRouting.choice(route: .fast, area: .reading, hasFigure: false, config: .cheapFirst) == gemini)
    }

    @Test func currentConfigUnchanged() {
        let sonnet = ModelRouting.Choice(model: ModelRouting.sonnet, reasoningBudget: nil)
        #expect(ModelRouting.choice(route: .strong, area: .math, hasFigure: true, plan: .paid, config: .current) == sonnet)
        #expect(ModelRouting.choice(route: .strong, area: .other, hasFigure: false, plan: .paid, config: .current) == sonnet)
    }

    @Test func explainBetter() {
        #expect(ModelRouting.explainBetterModel(firstModel: ModelRouting.haiku, solvedByStronger: false, config: .current) == AISettings.strongModel)
        #expect(ModelRouting.explainBetterModel(firstModel: ModelRouting.haiku, solvedByStronger: false, config: .cheapFirst) == ModelRouting.gemini)
        #expect(ModelRouting.explainBetterModel(firstModel: ModelRouting.gemini, solvedByStronger: false, config: .cheapFirst) == AISettings.strongModel)
        #expect(ModelRouting.explainBetterModel(firstModel: ModelRouting.haiku, solvedByStronger: true, config: .cheapFirst) == AISettings.strongModel)
    }

    @Test func configDefaultsToCheapFirst() {
        let saved = UserDefaults.standard.string(forKey: ModelRouting.configKey)
        defer { UserDefaults.standard.set(saved, forKey: ModelRouting.configKey) }
        UserDefaults.standard.removeObject(forKey: ModelRouting.configKey)
        #expect(ModelRouting.config == .cheapFirst)
        UserDefaults.standard.set("current", forKey: ModelRouting.configKey)
        #expect(ModelRouting.config == .current)
    }
}
