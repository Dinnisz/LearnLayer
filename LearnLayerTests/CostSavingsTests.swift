import Foundation
import Testing
@testable import LearnLayer

private func suite(_ name: String = UUID().uuidString) -> UserDefaults {
    let defaults = UserDefaults(suiteName: "CostSavingsTests-" + name)!
    defaults.removePersistentDomain(forName: "CostSavingsTests-" + name)
    return defaults
}

private func check(_ kind: ExplanationScript.Check.Kind, _ left: String, _ right: String, variable: String? = nil) -> ExplanationScript.Check {
    ExplanationScript.Check(kind: kind, left: left, right: right, variable: variable)
}

// MARK: MatA635 item 8: a check that restates the answer proves nothing

@Suite @MainActor
struct AnswerAuditTests {
    /// The one check Gemini wrote for MatA635 item 8 (wrong answer, kept).
    private let item8 = check(.equal, "cos(a)*(1 + sin(a))/(2*sin(a))", "(1/tan(a))*(1 + sin(a))/2", variable: "a")

    @Test func aRestatedFormulaIsNotATest() {
        #expect(AnswerAudit.restatesItself(item8))
        #expect(AnswerAudit.needsStrongerModel(checks: [item8], area: .math, firstModelIsStrong: false, requiresCheckForMath: false))
    }

    @Test func aNumericCheckStillCounts() {
        // MatA635 4.2: (6-3)^2 + (3-0)^2 = 45.
        let numeric = check(.equal, "(6-3)^2+(3-0)^2", "45")
        #expect(!AnswerAudit.restatesItself(numeric))
        #expect(!AnswerAudit.needsStrongerModel(checks: [numeric], area: .math, firstModelIsStrong: false, requiresCheckForMath: false))
        // One real check among restatements is enough evidence.
        #expect(!AnswerAudit.needsStrongerModel(checks: [item8, numeric], area: .math, firstModelIsStrong: false, requiresCheckForMath: false))
    }

    @Test func calculusChecksTestValues() {
        for kind in [ExplanationScript.Check.Kind.derivative, .integral, .limit, .jump] {
            #expect(!AnswerAudit.restatesItself(check(kind, "x^2", "2*x", variable: "x")))
        }
    }

    @Test func anUnreadableCheckProvesNothing() {
        #expect(AnswerAudit.restatesItself(check(.equal, "((", "x")))
    }

    @Test func theStrongModelIsNeverAskedToConfirmItself() {
        #expect(!AnswerAudit.needsStrongerModel(checks: [item8], area: .math, firstModelIsStrong: true, requiresCheckForMath: true))
    }

    @Test func readingAnswersAreNotAudited() {
        #expect(!AnswerAudit.needsStrongerModel(checks: [item8], area: .reading, firstModelIsStrong: false, requiresCheckForMath: true))
        #expect(!AnswerAudit.needsStrongerModel(checks: [], area: .biologyGeology, firstModelIsStrong: false, requiresCheckForMath: true))
    }

    @Test func noChecksAtAllEscalatesOnlyWhenTheFlagIsOn() {
        // MatA635 items 1, 6 and 10 had no checks and were right: off by default.
        #expect(!AnswerAudit.needsStrongerModel(checks: [], area: .math, firstModelIsStrong: false, requiresCheckForMath: false))
        #expect(AnswerAudit.needsStrongerModel(checks: [], area: .math, firstModelIsStrong: false, requiresCheckForMath: true))
        #expect(!AnswerAudit.needsStrongerModel(checks: [], area: .physicsChemistry, firstModelIsStrong: false, requiresCheckForMath: true))
    }

    @Test func aGeminiFigureModelIsEscalatedToSonnetNotToItself() {
        let gemini = ModelRouting.gemini
        // Figure model set to Gemini and Gemini answered: the second pass is the strong model.
        #expect(SolutionProvider.escalationModel(hasImages: true, after: gemini, figureModel: gemini) == AISettings.strongModel)
        // A different figure model from Settings still wins for a page, as before.
        #expect(SolutionProvider.escalationModel(hasImages: true, after: ModelRouting.haiku, figureModel: gemini) == gemini)
        #expect(SolutionProvider.escalationModel(hasImages: false, after: gemini, figureModel: gemini) == AISettings.strongModel)
        #expect(SolutionProvider.escalationModel(hasImages: true, after: nil, figureModel: AISettings.strongModel) == AISettings.strongModel)
    }
}

// MARK: Classifier skipped when the subject says it all

@Suite @MainActor
struct KnownSubjectRouteTests {
    @Test func knownSubjectsPickTheRouteWithoutAClassifier() {
        #expect(RouteDecision.knownSubject("Matemática A")?.needsStrongModel == true)
        #expect(RouteDecision.knownSubject("Physics and Chemistry A")?.needsStrongModel == true)
        #expect(RouteDecision.knownSubject("FQA")?.needsStrongModel == true)
        #expect(RouteDecision.knownSubject("Biologia e Geologia")?.needsStrongModel == false)
        #expect(RouteDecision.knownSubject("Português")?.needsStrongModel == false)
        #expect(RouteDecision.knownSubject("História A")?.kind == "reading")
    }

    @Test func anUnknownOrMissingSubjectStillAsksTheClassifier() {
        #expect(RouteDecision.knownSubject(nil) == nil)
        #expect(RouteDecision.knownSubject("") == nil)
        #expect(RouteDecision.knownSubject("Underwater basket weaving") == nil)
    }

    #if DEBUG
    private final class Calls: @unchecked Sendable { var value = 0 }

    @Test func theClassifierCallIsSkippedForABiologyQuestionOnlyWhenTheFlagIsOn() async throws {
        let calls = Calls()
        QuestionClassifier.mock = { _ in
            calls.value += 1
            return RouteDecision.Classification(kind: "reading", needsStrong: false, reason: "commentary")
        }
        defer { QuestionClassifier.mock = nil }
        let text = "Explique de que modo a fotossíntese depende da luz que chega às folhas das plantas aquáticas."
        let defaults = suite()
        defaults.set(true, forKey: CostFlags.skipKnownSubjectClassifierKey)
        let on = CostFlags(defaults: defaults)
        let known = try await SolutionProvider.classifiedRoute(groupText: text, images: [], subject: "Biologia e Geologia", flags: on)
        #expect(calls.value == 0)
        #expect(known.needsStrongModel == false)
        // No subject: the classifier is still asked.
        _ = try await SolutionProvider.classifiedRoute(groupText: text, images: [], subject: nil, flags: on)
        #expect(calls.value == 1)
        // Flag off (the default): asked for a known subject too.
        _ = try await SolutionProvider.classifiedRoute(groupText: text, images: [], subject: "Biologia e Geologia", flags: CostFlags(defaults: suite()))
        #expect(calls.value == 2)
    }

    @Test func anEquationStillGoesStrongBeforeAnySubjectShortcut() async throws {
        let defaults = suite()
        defaults.set(true, forKey: CostFlags.skipKnownSubjectClassifierKey)
        let outcome = try await SolutionProvider.classifiedRoute(
            groupText: "Resolva a equação 2x + 3 = 11 e indique o valor de x.", images: [], subject: "Biologia e Geologia",
            flags: CostFlags(defaults: defaults)
        )
        #expect(outcome.needsStrongModel == true)
        #expect(outcome.reason == "equation")
    }
    #endif

    @Test func theShortcutIsOffUntilAnEvalSaysOtherwise() {
        #expect(!CostFlags(defaults: suite()).skipsClassifierForKnownSubject)
        let on = suite()
        on.set(true, forKey: CostFlags.skipKnownSubjectClassifierKey)
        #expect(CostFlags(defaults: on).skipsClassifierForKnownSubject)
    }
}

// MARK: Stable cached prefix

@Suite @MainActor
struct PromptPrefixTests {
    @Test func theSystemPromptNeverDependsOnTheQuestion() {
        let first = ProblemPrompt.system(language: "Portuguese (Portugal)")
        #expect(first == ProblemPrompt.system(language: "Portuguese (Portugal)"))
        let one = ProblemPrompt.user(groupText: "Questão A sobre derivadas.", labels: ["1"], figureNote: nil)
        let two = ProblemPrompt.user(groupText: "Questão B sobre limites.", labels: ["2"], figureNote: "uma figura")
        #expect(one != two)
        #expect(!first.contains("Questão A") && !first.contains("derivadas"))
        #expect(ExplanationPrompt.system(language: "English") == ExplanationPrompt.system(language: "English"))
        #expect(IllustrationPrompt.system(language: "English") == IllustrationPrompt.system(language: "English"))
    }

    @Test func variableTextComesAfterTheCacheBreakpoint() throws {
        let rule = "JSON ONLY"
        let blocks = try #require(
            OpenRouterMessages.systemContent(system: "STATIC PREFIX", model: ModelRouting.sonnet, jsonOnlyRule: rule) as? [[String: Any]]
        )
        // The breakpoint sits on the static instructions, ahead of anything the request adds.
        #expect(blocks.first?["text"] as? String == "STATIC PREFIX")
        #expect(blocks.first?["cache_control"] != nil)
        #expect(blocks.dropFirst().allSatisfy { $0["cache_control"] == nil })
        let user = OpenRouterMessages.userContent(text: "Q1", images: [Data([1])]) as? [[String: Any]]
        #expect(user?.contains { $0["cache_control"] != nil } == false)
    }

    @Test func otherProvidersGetNoCacheMarker() {
        for model in [ModelRouting.gemini, "openai/gpt-4"] {
            #expect(OpenRouterMessages.systemContent(system: "S", model: model, jsonOnlyRule: "R") is String)
        }
    }

    @Test func theStaticPromptsAreLongEnoughToBeCached() {
        // Anthropic caches a prefix of 1 024 tokens or more (Sonnet); about four characters a token.
        #expect(ProblemPrompt.system(language: "English").count / 4 >= 1_024)
        #expect(IllustrationPrompt.system(language: "English").count / 4 >= 1_024)
    }
}

// MARK: Voice is opt-in and counted apart

@Suite @MainActor
struct VoiceOptInTests {
    /// Portuguese (Portugal) speaks with the ElevenLabs voice unless the student turns it off.
    @Test func premiumVoiceIsOnUntilTheStudentTurnsItOff() {
        let defaults = suite()
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.voiceEnabled)
        #expect(preferences.premiumVoiceEnabled)
        preferences.premiumVoiceEnabled = false
        #expect(!AppPreferences(defaults: defaults).premiumVoiceEnabled)
    }

    @Test func withoutOptInTheMacSpeaksEvenWithAKey() {
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: true, attemptFailed: false, premiumVoice: false) == .system)
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: true, attemptFailed: false, premiumVoice: true) == .openRouter)
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: false, attemptFailed: false, premiumVoice: true) == .system)
    }

    @Test func voicedExplanationsAreCountedPerMonth() {
        var meter = VoiceMeter(defaults: suite())
        meter.calendar.timeZone = TimeZone(identifier: "UTC")!
        let october = Date(timeIntervalSince1970: 1_792_000_000)
        let november = october.addingTimeInterval(40 * 86_400)
        #expect(meter.voicedExplanations(in: october) == 0)
        meter.recordVoicedExplanation(at: october)
        meter.recordVoicedExplanation(at: october)
        meter.recordVoicedExplanation(at: november)
        #expect(meter.voicedExplanations(in: october) == 2)
        #expect(meter.voicedExplanations(in: november) == 1)
        #expect(meter.monthKey(for: october) == "2026-10")
    }

    @Test func voiceSpendIsSeparateFromTextSpend() {
        struct Fake: UsageSource {
            var all: [UsageEntry]
            func entries() -> [UsageEntry] { all }
        }
        let now = Date()
        let usage = Fake(all: [
            UsageEntry(date: now, model: ModelRouting.sonnet, cost: 0.04, tokens: 100),
            UsageEntry(date: now, model: "elevenlabs/eleven-flash-v2.5", cost: 0.024, tokens: 0, kind: UsageEntry.voiceKind),
        ])
        #expect(abs(usage.monthlyTotal() - 0.064) < 1e-9)
        #expect(abs(usage.monthlyVoiceTotal() - 0.024) < 1e-9)
        #expect(abs(usage.monthlyTextTotal() - 0.04) < 1e-9)
    }

    @Test func aUsageLineWrittenBeforeKindsExistedStillReads() throws {
        let line = #"{"cost":0.01,"date":"2026-10-01T10:00:00Z","model":"anthropic\/claude-haiku-5.5","tokens":10}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let entry = try decoder.decode(UsageEntry.self, from: Data(line.utf8))
        #expect(entry.kind == nil && !entry.isVoice)
        #expect(SpeechPrice.isSpeechModel("elevenlabs/eleven-v4-turbo"))
        #expect(!SpeechPrice.isSpeechModel(ModelRouting.gemini))
    }
}

// MARK: Shared answer and audio cache (client)

// The store override is process-wide, so these run one at a time.
@Suite(.serialized) @MainActor
struct SharedAnswerCacheTests {
    private actor Memory: SharedAnswerCache.Store {
        var answers: [String: Data] = [:]
        var clips: [String: Data] = [:]
        var reads = 0
        func answer(forKey key: String) -> Data? { reads += 1; return answers[key] }
        func putAnswer(_ data: Data, forKey key: String, kind: SharedAnswerCache.Kind, promptVersion: String) { answers[key] = data }
        func audio(forKey key: String) -> Data? { reads += 1; return clips[key] }
        func putAudio(_ data: Data, forKey key: String) { clips[key] = data }
        func readCount() -> Int { reads }
    }

    private struct Sample: Codable, Equatable { var answer: String }

    private let question = "Determine o valor de x na equação 3x + 2 = 11, indicando todos os passos da resolução."

    @Test func theKeyIgnoresCaseAndWhitespaceOnly() {
        let a = SharedAnswerCache.key(kind: .solution, question: question, language: "Portuguese (Portugal)")
        let b = SharedAnswerCache.key(kind: .solution, question: "  " + question.uppercased().replacingOccurrences(of: " ", with: "  ") + "\n", language: "pt-PT")
        #expect(a == b)
        #expect(a.count == 64)
    }

    @Test func aDifferentNumberLanguageOrKindIsADifferentKey() {
        let base = SharedAnswerCache.key(kind: .solution, question: question, language: "pt")
        #expect(base != SharedAnswerCache.key(kind: .solution, question: question.replacingOccurrences(of: "11", with: "12"), language: "pt"))
        #expect(base != SharedAnswerCache.key(kind: .solution, question: question.replacingOccurrences(of: "3x", with: "x3"), language: "pt"))
        #expect(base != SharedAnswerCache.key(kind: .solution, question: question, language: "English"))
        #expect(base != SharedAnswerCache.key(kind: .explanation, question: question, language: "pt"))
        #expect(base != SharedAnswerCache.key(kind: .solution, question: SharedAnswerCache.scoped(question, labels: ["4.2"]), language: "pt"))
    }

    @Test func aQuestionThatPointsAtAFigureStaysPrivate() {
        #expect(SharedAnswerCache.isShareable(question: question))
        #expect(!SharedAnswerCache.isShareable(question: "Na Figura 2 está representado um paralelepípedo retângulo. Determine o seu volume."))
        #expect(!SharedAnswerCache.isShareable(question: "Observe o gráfico da função f e indique o seu máximo absoluto em todo o domínio."))
        #expect(!SharedAnswerCache.isShareable(question: "x = 2"))
    }

    @Test func nothingIsAskedOrSentWhileTheFlagIsOff() async {
        let memory = Memory()
        SharedAnswerCache.storeOverride = memory
        defer { SharedAnswerCache.storeOverride = nil }
        let off = CostFlags(defaults: suite())
        #expect(!off.sharedAnswerCache)
        let miss = await SharedAnswerCache.lookup(Sample.self, kind: .solution, question: question, language: "pt", flags: off)
        await SharedAnswerCache.publish(Sample(answer: "x"), kind: .solution, question: question, language: "pt", promptVersion: "1", flags: off)
        _ = await SharedAnswerCache.lookupAudio(spoken: "olá", voice: "v", language: "pt", flags: off)
        #expect(miss == nil)
        #expect(await memory.readCount() == 0)
        #expect(await memory.answers.isEmpty)
    }

    @Test func aPublishedAnswerServesTheNextStudent() async {
        let memory = Memory()
        SharedAnswerCache.storeOverride = memory
        defer { SharedAnswerCache.storeOverride = nil }
        let defaults = suite()
        defaults.set(true, forKey: CostFlags.sharedAnswerCacheKey)
        let on = CostFlags(defaults: defaults)
        #expect(await SharedAnswerCache.lookup(Sample.self, kind: .solution, question: question, language: "pt", flags: on) == nil)
        await SharedAnswerCache.publish(Sample(answer: "x = 3"), kind: .solution, question: question, language: "pt", promptVersion: "25", flags: on)
        let hit = await SharedAnswerCache.lookup(Sample.self, kind: .solution, question: "  " + question.lowercased(), language: "Portuguese (Portugal)", flags: on)
        #expect(hit == Sample(answer: "x = 3"))
        // Another language does not get the Portuguese answer.
        #expect(await SharedAnswerCache.lookup(Sample.self, kind: .solution, question: question, language: "English", flags: on) == nil)
    }

    @Test func aFigureQuestionIsNeverUploaded() async {
        let memory = Memory()
        SharedAnswerCache.storeOverride = memory
        defer { SharedAnswerCache.storeOverride = nil }
        let defaults = suite()
        defaults.set(true, forKey: CostFlags.sharedAnswerCacheKey)
        await SharedAnswerCache.publish(
            Sample(answer: "?"), kind: .solution, question: "Na Figura 4 estão representados uma circunferência e uma reta. Determine a área.",
            language: "pt", promptVersion: "25", flags: CostFlags(defaults: defaults)
        )
        #expect(await memory.answers.isEmpty)
    }

    @Test func audioIsKeyedByTheExactSpokenTextAndVoice() async {
        let memory = Memory()
        SharedAnswerCache.storeOverride = memory
        defer { SharedAnswerCache.storeOverride = nil }
        let defaults = suite()
        defaults.set(true, forKey: CostFlags.sharedAnswerCacheKey)
        let on = CostFlags(defaults: defaults)
        await SharedAnswerCache.publishAudio(Data([1, 2, 3]), spoken: "Vamos resolver.", voice: "joana", language: "pt", flags: on)
        #expect(await SharedAnswerCache.lookupAudio(spoken: "Vamos resolver.", voice: "joana", language: "pt", flags: on) == Data([1, 2, 3]))
        #expect(await SharedAnswerCache.lookupAudio(spoken: "Vamos resolver", voice: "joana", language: "pt", flags: on) == nil)
        #expect(await SharedAnswerCache.lookupAudio(spoken: "Vamos resolver.", voice: "other", language: "pt", flags: on) == nil)
    }

    @Test func theSharedCacheIsOffByDefault() {
        #expect(!CostFlags(defaults: suite()).sharedAnswerCache)
        #expect(!CostFlags(defaults: suite()).requiresCheckForMath)
    }
}
