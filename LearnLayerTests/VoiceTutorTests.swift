import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct VoiceTutorTests {
    @Test func decodesEveryDrawingCommand() throws {
        let json = """
        {"spoken":" The slope is the acceleration. ","drawing":[
          {"op":"highlight","term":" acceleration ","from":null,"to":null,"latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null},
          {"op":"circle","term":"a","from":null,"to":null,"latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null},
          {"op":"arrow","term":null,"from":"v","to":"a","latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null},
          {"op":"formula","term":null,"from":null,"to":null,"latex":"a=\\\\Delta v/\\\\Delta t","expression":null,"variable":null,"xMin":null,"xMax":null},
          {"op":"plot","term":null,"from":null,"to":null,"latex":null,"expression":"2*t","variable":"t","xMin":0,"xMax":5}
        ]}
        """
        let reply = try VoiceTutorReply.decode(from: json)
        #expect(reply.spoken == "The slope is the acceleration.")
        #expect(reply.drawing == [
            .highlight(term: "acceleration"),
            .circle(term: "a"),
            .arrow(from: "v", to: "a"),
            .formula(latex: "a=\\Delta v/\\Delta t"),
            .plot(expression: "2*t", variable: "t", xMin: 0, xMax: 5),
        ])
    }

    @Test func acceptsAliasesAndDropsAMarkItCannotDraw() throws {
        let json = """
        ```json
        {"spoken":"Look.","drawing":[
          {"type":"underline","term":"force"},
          {"op":"sparkle","term":"nope"},
          {"kind":"write","latex":"F=ma"},
          {"op":"graph","expression":"x^2"},
          {"op":"arrow","from":"v"},
          {"op":"circle","term":"  "},
          "nope"
        ]}
        ```
        """
        let reply = try VoiceTutorReply.decode(from: json)
        #expect(reply.spoken == "Look.")
        #expect(reply.drawing == [
            .highlight(term: "force"),
            .formula(latex: "F=ma"),
            .plot(expression: "x^2", variable: "x", xMin: -5, xMax: 5),
        ])
    }

    @Test func rejectsAReplyWithNothingToSay() throws {
        #expect(throws: VoiceTutorDecodeError.emptySpoken) {
            try VoiceTutorReply.decode(from: #"{"spoken":"   ","drawing":[]}"#)
        }
        #expect(throws: VoiceTutorDecodeError.unreadable) {
            try VoiceTutorReply.decode(from: "no json here")
        }
        let spokenOnly = try VoiceTutorReply.decode(from: #"{"spoken":"Hi.","drawing":null}"#)
        #expect(spokenOnly.drawing.isEmpty)
    }

    @Test func marksAppearAcrossTheUtterance() {
        #expect(VoiceTutorReply.revealedCount(commandCount: 0, fraction: 0.4) == 0)
        #expect(VoiceTutorReply.revealedCount(commandCount: 2, fraction: 0) == 1)
        #expect(VoiceTutorReply.revealedCount(commandCount: 2, fraction: 0.49) == 1)
        #expect(VoiceTutorReply.revealedCount(commandCount: 2, fraction: 0.5) == 2)
        #expect(VoiceTutorReply.revealedCount(commandCount: 2, fraction: 1) == 2)
        #expect(VoiceTutorReply.revealedCount(commandCount: 3, fraction: -1) == 1)
    }

    @Test func paidVoiceNeedsAnOpenRouterKeyAndASuccessfulAttempt() {
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: false, attemptFailed: false) == .system)
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: true, attemptFailed: false) == .openRouter)
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: true, attemptFailed: true) == .system)
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: false, attemptFailed: true) == .system)
    }

    @Test func localeFollowsTheLanguageWhenTheCountryIsMissing() {
        let supported = ["en-US", "pt-PT", "pt-BR", "ja-JP", "zh-Hans-CN", "zh-Hant-TW"]
        #expect(SpeechLocaleMatch.ranked(preferred: ["ja-JP"], supported: supported) == ["ja-JP"])
        #expect(SpeechLocaleMatch.ranked(preferred: ["pt_PT"], supported: supported) == ["pt-PT", "pt-BR"])
        #expect(SpeechLocaleMatch.ranked(preferred: ["pt-AO"], supported: supported) == ["pt-PT", "pt-BR"])
        #expect(SpeechLocaleMatch.ranked(preferred: ["zh-Hans"], supported: supported) == ["zh-Hans-CN", "zh-Hant-TW"])
        #expect(SpeechLocaleMatch.ranked(preferred: ["fr-FR", "en-GB"], supported: supported) == ["en-US"])
        #expect(SpeechLocaleMatch.ranked(preferred: ["mi-NZ"], supported: supported).isEmpty)
        #expect(SpeechLocaleMatch.systemPreferred(languages: ["pt-PT", "en-US"], currentIdentifier: "pt_PT") == ["pt-PT", "en-US"])
    }

    @Test func anEquationIsStillTheStrongModel() {
        let equation = RouteDecision.hardOverride(groupText: "f(x) = x^2")
        #expect(equation?.needsStrongModel == true)
        #expect(VoiceTutorRouting.modelID(needsStrongModel: true) == AISettings.strongModel)
        #expect(RouteDecision.hardOverride(groupText: "What does the author claim about duty?") == nil)
        #expect(VoiceTutorRouting.modelID(needsStrongModel: false) == AISettings.defaultModel)
    }

    @Test func characterEstimateUsesTheOpenRouterSpeechRate() throws {
        #expect(SpeechPrice.estimateDollars(for: "") == 0)
        #expect(SpeechPrice.characters(in: "a b") == 3)
        #expect(SpeechPrice.characters(in: "e\u{0301}") == 2)
        let thousand = String(repeating: "a", count: 1_000)
        #expect(abs(SpeechPrice.estimateDollars(for: thousand) - 0.02) < 1e-12)
        #expect(abs(SpeechPrice.estimateDollars(for: thousand, model: SpeechPrice.flashModel) - 0.02) < 1e-12)
        #expect(abs(SpeechPrice.estimateDollars(for: thousand, model: "elevenlabs/eleven-v4") - 0.04) < 1e-12)
        let over = String(repeating: "b", count: 10_050)
        #expect(SpeechPrice.characters(in: over) == 10_000)
        #expect(abs(SpeechPrice.estimateDollars(for: over) - 0.2) < 1e-12)
        #expect(SpeechPrice.maxCharacters(model: SpeechPrice.flashModel) == 40_000)
        #expect(SpeechPrice.characters(in: over, model: SpeechPrice.flashModel) == 10_050)
        #expect(SpeechPrice.maxCharacters(model: "elevenlabs/eleven-v3") == 5_000)
        #expect(SpeechPrice.characters(in: over, model: "elevenlabs/eleven-v3") == 5_000)
        let catalogJSON = """
        {"data":[
          {"id":"elevenlabs/eleven-v4","pricing":{"prompt":"0.00001"}},
          {"id":"elevenlabs/eleven-flash-v2.5","pricing":{"character":"25"}},
          {"id":"per-second","pricing":{"completion":"0.01"}}
        ]}
        """.data(using: .utf8)!
        let catalog = SpeechPrice.rates(in: catalogJSON)
        #expect(catalog["per-second"] == nil)
        #expect(abs(SpeechPrice.estimateDollars(for: thousand, model: "elevenlabs/eleven-v4", catalog: catalog) - 0.01) < 1e-12)
        #expect(abs((catalog[SpeechPrice.flashModel] ?? 0) - 25.0 / 1_000_000) < 1e-15)
        #expect(SpeechPrice.rates(in: Data("nope".utf8)).isEmpty)

        let body = OpenRouterSpeechRequest.json(
            model: SpeechPrice.defaultModel,
            input: "Olá",
            voice: AISettings.defaultSpeechVoiceID,
            responseFormat: "mp3",
            languageCode: "pt-PT",
            voiceSettings: nil
        )
        let encoded = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        let object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let json = try #require(String(data: encoded, encoding: .utf8))
        #expect(object["model"] as? String == "elevenlabs/eleven-v4-turbo")
        #expect(object["input"] as? String == "Olá")
        #expect(object["voice"] as? String == "river")
        #expect(object["response_format"] as? String == "mp3")
        #expect(object["provider"] == nil)
        #expect(object["speed"] == nil)
        #expect(!json.contains("language_code"))
        #expect(OpenRouterSpeechRequest.languageCode(for: "pt-PT", model: SpeechPrice.defaultModel) == nil)
        #expect(OpenRouterSpeechRequest.languageCode(for: "pt-PT", model: SpeechPrice.flashModel) == "pt")
        #expect(OpenRouterSpeechRequest.languageCode(for: " en-GB ", model: SpeechPrice.flashModel) == "en")
        let withSettings = OpenRouterSpeechRequest.json(
            model: SpeechPrice.defaultModel,
            input: "Hello",
            voice: "river",
            responseFormat: "pcm",
            languageCode: " en-GB ",
            voiceSettings: OpenRouterSpeechRequest.VoiceSettings(
                stability: 0.5, similarityBoost: 0.8, style: nil, useSpeakerBoost: true, speed: 1.1
            )
        )
        let tuned = try #require(
            ((withSettings["provider"] as? [String: Any])?["options"] as? [String: Any])?["elevenlabs"] as? [String: Any]
        )
        let settings = try #require(tuned["voice_settings"] as? [String: Any])
        #expect(withSettings["response_format"] as? String == "pcm")
        #expect(tuned["language_code"] == nil)
        #expect(settings["similarity_boost"] as? Double == 0.8)
        #expect(settings["use_speaker_boost"] as? Bool == true)
        #expect(settings["stability"] as? Double == 0.5)
        #expect(settings["speed"] == nil)
        let regional = OpenRouterSpeechRequest.json(
            model: SpeechPrice.flashModel,
            input: "Olá",
            voice: "river",
            responseFormat: "mp3",
            languageCode: "pt-PT",
            voiceSettings: nil
        )
        let flashLanguage = try #require(
            ((regional["provider"] as? [String: Any])?["options"] as? [String: Any])?["elevenlabs"] as? [String: Any]
        )
        #expect(flashLanguage["language_code"] as? String == "pt")
        let refused = Data(#"{"error":{"code":400,"message":"language_code is not supported"}}"#.utf8)
        #expect(OpenRouterSpeechRequest.errorText(from: refused) == "language_code is not supported")
        let slower = OpenRouterSpeechRequest.json(
            model: "elevenlabs/eleven-flash-v2.5",
            input: "Hello",
            voice: "voice",
            responseFormat: "mp3",
            languageCode: nil,
            voiceSettings: OpenRouterSpeechRequest.VoiceSettings(
                stability: nil, similarityBoost: nil, style: nil, useSpeakerBoost: nil, speed: 0.9
            )
        )
        let flash = try #require(
            ((slower["provider"] as? [String: Any])?["options"] as? [String: Any])?["elevenlabs"] as? [String: Any]
        )
        #expect((flash["voice_settings"] as? [String: Any])?["speed"] as? Double == 0.9)
        #expect(OpenRouterSpeechRequest.audio(from: Data([0xFF, 0xFB]), status: 200) == Data([0xFF, 0xFB]))
        #expect(OpenRouterSpeechRequest.audio(from: Data("{".utf8), status: 200) == nil)
        #expect(OpenRouterSpeechRequest.audio(from: Data([1, 2]), status: 401) == nil)
        #expect(OpenRouterSpeechRequest.audio(from: Data(), status: 200) == nil)
        let timedAudio = Data("mp3".utf8).base64EncodedString()
        let timedBody = """
        {"audio_base64":"\(timedAudio)","normalized_alignment":{"characters":["a"],"character_start_times_seconds":[1.5],"character_end_times_seconds":[1.8]}}
        """.data(using: .utf8)!
        let timedPayload = try #require(OpenRouterSpeechRequest.payload(from: timedBody, status: 200, spoken: "a"))
        #expect(timedPayload.audio == Data("mp3".utf8))
        #expect(timedPayload.alignment?.endTimes == [1.8])
    }

    #if DEBUG
    @Test func voiceCostIsReservedOnTheSameLedgerAndCap() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("learnlayer-voice-\(UUID().uuidString).json")
        OpenRouterClient.resetLedgerForTesting(fileURL: url)
        defer { OpenRouterClient.resetLedgerForTesting(fileURL: nil) }
        let thousand = String(repeating: "a", count: 1_000)
        OpenRouterClient.costCap = 0.01
        #expect(VoiceTutorSpend.reserve(text: thousand) == nil)
        #expect(OpenRouterClient.costCapExceeded)
        #expect(OpenRouterClient.ledger.calls == 0)
        #expect(OpenRouterClient.spentThisRun == 0)

        OpenRouterClient.resetLedgerForTesting(fileURL: url)
        OpenRouterClient.costCap = 0.10
        let held = VoiceTutorSpend.reserve(text: thousand)
        #expect(held != nil)
        VoiceTutorSpend.abandon(held)
        let again = VoiceTutorSpend.reserve(text: thousand)
        #expect(again != nil)
        VoiceTutorSpend.record(text: thousand, hold: again)
        #expect(OpenRouterClient.ledger.calls == 1)
        #expect(OpenRouterClient.ledger.tokens == 0)
        #expect(abs(OpenRouterClient.ledger.cost - 0.02) < 1e-12)
        #expect(abs(OpenRouterClient.spentThisRun - 0.02) < 1e-12)
        #expect(OpenRouterClient.callsThisRun == 1)
        #expect(!OpenRouterClient.costCapExceeded)
    }
    #endif

    @Test func voiceSpendReachesTheLedgerAndTheUsageLog() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("learnlayer-voice-\(UUID().uuidString).json")
        OpenRouterClient.resetLedgerForTesting(fileURL: url)
        defer {
            OpenRouterClient.resetLedgerForTesting(fileURL: nil)
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: UsageLog.fileURL(besideLedger: url))
        }
        let text = String(repeating: "a", count: 500)
        let hold = VoiceTutorSpend.reserve(text: text)
        VoiceTutorSpend.record(text: text, hold: hold)
        // The ledger override is process-wide, so a parallel test may add its own lines: look for this one.
        let logged = UsageLog(url: UsageLog.fileURL(besideLedger: url)).entries()
        let mine = logged.filter { $0.model == SpeechPrice.defaultModel && abs($0.cost - 0.01) < 1e-12 && $0.tokens == 0 }
        #expect(mine.count == 1)
        let ledger = CostLedger.load(from: url)
        #expect(ledger.calls >= 1)
        #expect(ledger.cost >= 0.01 - 1e-12)
    }

    @Test func voiceTutorCallEstimateStaysUnderCap() {
        let fast = AISettings.defaultModel
        let strong = AISettings.strongModel
        #expect(OpenRouterClient.estimatedVoiceTutorCallCost(model: fast, maxTokens: VoiceTutorPrompt.initialMaxTokens) < 0.05)
        #expect(OpenRouterClient.estimatedVoiceTutorCallCost(model: strong, maxTokens: VoiceTutorPrompt.initialMaxTokens) < 0.05)
        #expect(OpenRouterClient.estimatedVoiceTutorCallCost(model: strong, maxTokens: VoiceTutorPrompt.continuationMaxTokens) < 0.05)
    }

    @Test func tutorRequestIncludesSolutionAndFigureContext() throws {
        let json = """
        {"subject":"Mat","parts":[{"label":"2.1","asks":"Calcule y","hint":"Usa a derivada","steps":["Separa variáveis"],"answer":{"text":"y = e^t"},"uses":[]}],"checks":[],"needsFigure":false}
        """
        let solution = try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
        let work = VoiceTutorWorkContext.build(
            label: "2.1",
            groupLabels: ["2", "2.1"],
            solution: solution,
            part: solution.parts.first,
            solutionFigure: nil,
            illustration: nil,
            timing: nil,
            groupFigure: "Circuito da figura 1",
            figureNote: nil
        )
        #expect(work.contains("Alínea (question label): 2.1"))
        #expect(work.contains("Step 1: Separa variáveis"))
        #expect(work.contains("Circuito da figura 1"))
        let user = VoiceTutorPrompt.user(
            transcript: "explica a alínea 2.1",
            question: "Grupo 2 do exame",
            page: "Page 3:\nEnunciado da alínea 2.1",
            subject: "Mat",
            questionLabel: "2.1",
            workContext: work
        )
        #expect(user.contains("Alínea (question label): 2.1"))
        #expect(user.contains("Work shown on screen"))
        #expect(user.contains("Separa variáveis"))
        let messages = OpenRouterClient.voiceTutorRequest(
            transcript: "x", question: "q", page: "p", subject: "s", language: "pt-PT",
            questionLabel: "2.1", workContext: "Figure on screen: sign table for x."
        )
        #expect(messages.user.contains("Work shown on screen"))
        #expect(messages.user.contains("sign table"))
    }

    @Test func voiceRequestsUseTheSpokenPrompt() {
        let messages = OpenRouterClient.voiceTutorRequest(
            transcript: "explica isto",
            question: "x = x0 + v0*t",
            page: "A página",
            subject: "Física",
            language: "Portuguese"
        )
        let written = ProblemPrompt.system(language: "Portuguese")
        let explanation = ExplanationPrompt.system(language: "Portuguese")
        #expect(messages.system == VoiceTutorPrompt.system(language: "Portuguese"))
        #expect(messages.user == VoiceTutorPrompt.user(
            transcript: "explica isto", question: "x = x0 + v0*t", page: "A página", subject: "Física"
        ))
        #expect(messages == VoiceTutorPrompt.request(
            transcript: "explica isto", question: "x = x0 + v0*t", page: "A página", subject: "Física", language: "Portuguese"
        ))
        #expect(messages.system != written)
        #expect(messages.system != explanation)
        #expect(messages.system.contains("This answer will be spoken aloud."))
        #expect(messages.user.contains("This answer will be spoken aloud."))
        #expect(messages.system.contains("European Portuguese (pt-PT) only"))
        #expect(messages.system.contains("Never use English, Brazilian Portuguese"))
        #expect(messages.system.contains("Short sentences."))
        #expect(messages.system.contains("at most two to four short sentences"))
        #expect(messages.system.contains("No Markdown, no bullets, and no tables."))
        #expect(messages.system.contains("No raw LaTeX and no symbols in \"spoken\""))
        #expect(messages.system.contains("x igual a x zero mais v zero vezes t"))
        #expect(messages.system.contains("twelve metres per second"))
        #expect(messages.system.contains("Formulas and symbols go only here"))
        #expect(messages.user.contains("explica isto"))
        #expect(!written.contains("spoken aloud"))
        #expect(!explanation.contains("spoken aloud"))
        #expect(!written.contains("x igual a x zero mais v zero vezes t"))
        #expect(!explanation.contains("x igual a x zero mais v zero vezes t"))
        #expect(ProblemPrompt.version != VoiceTutorPrompt.version)
        #expect(ExplanationPrompt.version != VoiceTutorPrompt.version)
        #expect(VoiceTutorPrompt.version == "17")
        #expect(messages.system.contains("\"delta t\", \"v igual a delta x sobre delta t\""))
        #expect(!VoiceTutorPrompt.retryNote.isEmpty)
        #expect(messages.system.contains("Explaining a symbol or a term of a formula in the question or on the page"))
        #expect(IllustrationPrompt.version != VoiceTutorPrompt.version)
        #expect(messages.system.contains("a [[0]]fórmula diz"))
        #expect(messages.system.contains("never a number without an item"))
        #expect(messages.system.contains("write the same [[n]] before it again"))
        #expect(messages.system.contains("esse mesmo [[1]]a"))
        #expect(messages.system.contains("op is exactly the English word \"formula\""))
        #expect(messages.system.contains("Never put [[n]] on the word that names the symbol"))
        #expect(messages.system.contains("the [[0]]a is how quickly"))
        #expect(messages.system.contains("[[n]]"))
        #expect(messages.system.contains("not on the first copy of the word"))
        #expect(messages.system.contains("only when the user message includes a Page section"))
        #expect(messages.system.contains("the equation on your page"))
        #expect(messages.system.contains("Work shown on screen"))
        #expect(messages.user.contains("Page:\nA página"))
        #expect(messages.system.contains("Never reply in English"))
        #expect(messages.system.contains("\"segment\" is the sentence"))
        #expect(messages.system.contains("\"anchor\" is a short word or phrase"))
    }

    @Test func spokenTextDropsMarkdownAndLatexBeforeSpeech() {
        let formula = "x igual a x zero mais v zero vezes t"
        #expect(SpokenText.sanitize(formula) == formula)
        #expect(SpokenText.sanitize("The slope is the acceleration.") == "The slope is the acceleration.")
        #expect(SpokenText.sanitize("isn't twelve metres per second.") == "isn't twelve metres per second.")
        #expect(SpokenText.sanitize("**Listen**: the slope is the acceleration.") == "Listen: the slope is the acceleration.")
        #expect(SpokenText.sanitize("_one_ idea and __two__ more") == "one idea and two more")

        let listed = """
        # Title

        - first idea
        - second idea
        """
        #expect(SpokenText.sanitize(listed) == "Title first idea second idea")

        let table = """
        | speed | time |
        | --- | --- |
        | twelve | three |
        """
        #expect(SpokenText.sanitize(table) == "speed time twelve three")
        #expect(SpokenText.sanitize("See [the notes](https://example.com/a).") == "See the notes.")
        #expect(SpokenText.sanitize("the value is $x^2$ now") == "the value is now")
        #expect(SpokenText.sanitize("$x^2$") == "")
        #expect(SpokenText.sanitize("the value \\frac{1}{2} here") == "the value here")
        #expect(SpokenText.sanitize("\\sqrt{\\frac{1}{2}}") == "")
        #expect(SpokenText.sanitize("\\(x = x_0 + v_0 t\\) metres") == "metres")
        #expect(SpokenText.sanitize("```\nx^2\n``` then stop") == "then stop")

        let mixed = "The formula is \(formula). **Then** we stop."
        #expect(SpokenText.sanitize(mixed) == "The formula is \(formula). Then we stop.")
        let once = SpokenText.sanitize(mixed + "\n- and $a^2$ plus \\frac{1}{2}")
        #expect(SpokenText.sanitize(once) == once)
        #expect(SpokenText.sanitize("O mesmo [[1]]a aparece.") == "O mesmo [[1]]a aparece.")
        #expect(SpokenText.forSpeech("O mesmo [[1]]a aparece.") == "O mesmo a aparece.")
        #expect(!once.contains("$"))
        #expect(!once.contains("\\"))
        #expect(!once.contains("*"))
        #expect(once.contains(formula))

        let noisy = String(repeating: "**hi** ", count: 5_000)
        let spoken = SpokenText.forSpeech(noisy)
        #expect(spoken.unicodeScalars.count == 10_000)
        #expect(!spoken.contains("*"))
        #expect(SpokenText.forSpeech(spoken) == spoken)
    }

    @Test func decodeSanitizesSpokenAndKeepsDrawingLatex() throws {
        let json = """
        {"spoken":" See **this** $x^2$. ","drawing":[
          {"op":"formula","latex":"$x^2$"}
        ]}
        """
        let reply = try VoiceTutorReply.decode(from: json)
        #expect(reply.spoken == "See this.")
        #expect(reply.drawing == [.formula(latex: "$x^2$")])
        #expect(throws: VoiceTutorDecodeError.emptySpoken) {
            try VoiceTutorReply.decode(from: #"{"spoken":" $x^2$ ","drawing":[]}"#)
        }
        #expect(throws: VoiceTutorDecodeError.emptySpoken) {
            try VoiceTutorReply.decode(from: #"{"spoken":"** **","drawing":[]}"#)
        }
    }

    @Test func holdOptionStartsAndReleaseSends() {
        let down = flags(code: 58, option: true)
        #expect(PushToTalk.decision(key: .option, event: down, holding: false, listening: false, textInput: false) == .begin)
        let right = flags(code: 61, option: true)
        #expect(PushToTalk.decision(key: .option, event: right, holding: false, listening: false, textInput: false) == .begin)
        let held = flags(code: 58, option: true)
        #expect(PushToTalk.decision(key: .option, event: held, holding: true, listening: true, textInput: false) == .sustain)
        let up = flags(code: 58, option: false)
        #expect(PushToTalk.decision(key: .option, event: up, holding: true, listening: true, textInput: false) == .end)
        let idleUp = flags(code: 58, option: false)
        #expect(PushToTalk.decision(key: .option, event: idleUp, holding: false, listening: false, textInput: false) == .ignore)
        let lost = TalkKeyEvent(kind: .flagsChanged, keyCode: 0, option: false, function: false, command: false, control: false, isRepeat: false)
        #expect(PushToTalk.decision(key: .option, event: lost, holding: true, listening: true, textInput: false) == .end)
    }

    @Test func fnIsTheOtherTalkKeyAndACharacterIsNot() {
        let fn = flags(code: 63, function: true)
        #expect(PushToTalk.decision(key: .option, event: fn, holding: false, listening: false, textInput: false) == .ignore)
        #expect(PushToTalk.decision(key: .function, event: fn, holding: false, listening: false, textInput: false) == .begin)
        let fnUp = flags(code: 63, function: false)
        #expect(PushToTalk.decision(key: .function, event: fnUp, holding: true, listening: true, textInput: false) == .end)
        let typed = TalkKeyEvent(kind: .keyDown, keyCode: 46, option: true, function: false, command: false, control: false, isRepeat: false)
        #expect(PushToTalk.decision(key: .option, event: typed, holding: false, listening: false, textInput: false) == .ignore)
        let shift = flags(code: 56, option: true)
        #expect(PushToTalk.decision(key: .option, event: shift, holding: true, listening: true, textInput: false) == .ignore)
    }

    @Test func chordsTextFieldsAndTheButtonDoNotDoubleStart() {
        let chord = flags(code: 58, option: true, command: true)
        #expect(PushToTalk.decision(key: .option, event: chord, holding: false, listening: false, textInput: false) == .pass)
        let field = flags(code: 61, option: true)
        #expect(PushToTalk.decision(key: .option, event: field, holding: false, listening: false, textInput: true) == .pass)
        let release = flags(code: 58, option: false)
        #expect(PushToTalk.decision(key: .option, event: release, holding: true, listening: true, textInput: true) == .end)
        let adopt = flags(code: 58, option: true)
        #expect(PushToTalk.decision(key: .option, event: adopt, holding: false, listening: true, textInput: false) == .adopt)
        #expect(TalkKey.resolved(nil) == .option)
        #expect(TalkKey.resolved("function") == .function)
        #expect(TalkKey.resolved("wake") == .option)
        #expect(AISettings.talkKey(stored: nil) == .option)
        #expect(AISettings.talkKey(stored: "nope") == .option)
        #expect(TalkKey.allCases == [.option, .function])
    }

    @Test func mascotFollowsThePhaseTheLevelAndTheMark() {
        let idle = VoiceMascot.frame(phase: .idle, speaking: false, level: 0.9, focus: 1, drawingCount: 3, reduceMotion: false)
        #expect(idle.presence == .idle)
        #expect(idle.motion == .breathe)
        #expect(idle.aim == .rest)
        #expect(idle.animates)

        let listening = VoiceMascot.frame(phase: .listening, speaking: false, level: 1.4, focus: nil, drawingCount: 0, reduceMotion: false)
        #expect(listening.presence == .listening)
        #expect(listening.motion == .pulse(level: 1))
        #expect(listening.level == 1)

        let quiet = VoiceMascot.frame(phase: .listening, speaking: false, level: -3, focus: nil, drawingCount: 0, reduceMotion: false)
        #expect(quiet.motion == .pulse(level: 0))

        let thinking = VoiceMascot.frame(phase: .thinking, speaking: false, level: 0.2, focus: 0, drawingCount: 2, reduceMotion: false)
        #expect(thinking.presence == .thinking)
        #expect(thinking.motion == .swirl)
        #expect(thinking.aim == .rest)

        let speaking = VoiceMascot.frame(phase: .presenting, speaking: true, level: 0.4, focus: 1, drawingCount: 3, reduceMotion: false)
        #expect(speaking.presence == .speaking)
        #expect(speaking.motion == .speak(level: 0.4))
        #expect(speaking.aim == .mark(1))

        let after = VoiceMascot.frame(phase: .presenting, speaking: false, level: 0.4, focus: 2, drawingCount: 3, reduceMotion: false)
        #expect(after.presence == .idle)
        #expect(after.motion == .breathe)
        #expect(after.aim == .mark(2))

        let failed = VoiceMascot.frame(phase: .failed, speaking: true, level: 1, focus: 0, drawingCount: 1, reduceMotion: false)
        #expect(failed.presence == .idle)
        #expect(failed.aim == .rest)

        let none = VoiceMascot.frame(phase: .presenting, speaking: true, level: 0.5, focus: nil, drawingCount: 2, reduceMotion: false)
        #expect(none.aim == .rest)
        let overflow = VoiceMascot.frame(phase: .presenting, speaking: true, level: .nan, focus: 9, drawingCount: 2, reduceMotion: false)
        #expect(overflow.level == 0)
        #expect(overflow.aim == .mark(1))

        let still = VoiceMascot.frame(phase: .presenting, speaking: true, level: 0.5, focus: 0, drawingCount: 2, reduceMotion: true)
        #expect(still.motion == .still)
        #expect(still.presence == .speaking)
        #expect(still.aim == .mark(0))
        #expect(!still.animates)
    }

    @Test func levelsStayInRange() {
        #expect(AudioLevel.normalized(rms: 0) == 0)
        #expect(AudioLevel.normalized(rms: -1) == 0)
        #expect(AudioLevel.normalized(rms: .nan) == 0)
        #expect(abs(AudioLevel.normalized(rms: 0.1) - 0.6) < 1e-12)
        #expect(AudioLevel.normalized(rms: 2) == 1)
        #expect(AudioLevel.rms([]) == 0)
        #expect(AudioLevel.rms([0, 0]) == 0)
        #expect(abs(AudioLevel.rms([1, -1, 1, -1]) - 1) < 1e-12)
        #expect(AudioLevel.fromDecibels(-160) == 0)
        #expect(AudioLevel.fromDecibels(-50) == 0)
        #expect(abs(AudioLevel.fromDecibels(-25) - 0.5) < 1e-12)
        #expect(AudioLevel.fromDecibels(3) == 1)
        #expect(AudioLevel.fromDecibels(.nan) == 0)
        #expect(AudioLevel.speechEnergy("") == 0)
        #expect(AudioLevel.speechEnergy("pst") == 0)
        #expect(AudioLevel.speechEnergy("aaaa") == 1)
        #expect(AudioLevel.speechEnergy("ae") == 1)
        let half = AudioLevel.speechEnergy("ab")
        #expect(abs(half - 0.5) < 1e-12)
    }

    @Test func marksFireOnThePhraseAndThenFade() throws {
        let spoken = "The slope is the acceleration. The letter a is next."
        let marks: [(segment: Int?, anchor: String?)] = [(segment: nil, anchor: "acceleration"), (segment: 1, anchor: nil)]
        let cues = SpeechSync.schedule(spoken: spoken, marks: marks, alignment: nil)
        #expect(cues.count == 2)
        #expect(cues[0].startTime == nil)
        #expect(cues[0].startUTF16 < cues[1].startUTF16)
        #expect(cues[0].endUTF16 <= cues[1].startUTF16)

        let length = (spoken as NSString).length
        let letter = SpeechSync.schedule(spoken: spoken, marks: [(segment: nil, anchor: "a")], alignment: nil)
        #expect(letter[0].startUTF16 > cues[0].startUTF16)
        #expect(SpeechSync.wordRange(of: "a", in: "acceleration") == nil)

        let through = letter[0].endUTF16
        #expect(SpeechSync.active(cues: letter, fraction: 0, duration: 0, spokenLength: length, throughUTF16: through) == [0])
        #expect(SpeechSync.active(cues: letter, fraction: 0, duration: 0, spokenLength: length, throughUTF16: through + 40).isEmpty)
        #expect(SpeechSync.started(cues: letter, fraction: 0, duration: 0, spokenLength: length, throughUTF16: through + 40) == [0])
        #expect(SpeechSync.active(cues: letter, fraction: 0, duration: 0, spokenLength: length, throughUTF16: 0).isEmpty)

        let characters = spoken.map { String($0) }
        let starts = characters.indices.map { Double($0) * 0.1 }
        let ends = starts.map { $0 + 0.1 }
        let alignment = SpeechSync.alignment(characters: characters, starts: starts, ends: ends, spoken: spoken)
        let timed = SpeechSync.schedule(spoken: spoken, marks: [(segment: nil, anchor: "acceleration")], alignment: alignment)
        let start = try #require(timed[0].startTime)
        let duration = Double(characters.count) * 0.1
        let fraction = (start + 0.02) / duration
        #expect(SpeechSync.active(
            cues: timed, fraction: fraction, duration: duration, spokenLength: length, throughUTF16: nil
        ) == [0])
        #expect(SpeechSync.active(
            cues: timed, fraction: 0, duration: duration, spokenLength: length, throughUTF16: nil
        ).isEmpty)

        let played = "The slope is the acceleration."
        let clock = SpeechSync.schedule(
            spoken: played,
            marks: [(segment: nil, anchor: "slope"), (segment: nil, anchor: "acceleration")],
            alignment: nil
        )
        let playedLength = (played as NSString).length
        let playback = 8.0
        #expect(clock[0].startTime == nil)
        #expect(clock[1].endUTF16 - clock[1].startUTF16 > clock[0].endUTF16 - clock[0].startUTF16)
        let slopeAt = Double(clock[0].startUTF16) / Double(playedLength)
        let accelerationAt = Double(clock[1].startUTF16) / Double(playedLength)
        #expect(accelerationAt > slopeAt)
        #expect(SpeechSync.active(
            cues: clock, fraction: max(0, slopeAt - 0.01), duration: playback, spokenLength: playedLength, throughUTF16: nil
        ).isEmpty)
        #expect(SpeechSync.active(
            cues: clock, fraction: slopeAt, duration: playback, spokenLength: playedLength, throughUTF16: nil
        ) == [0])
        #expect(SpeechSync.started(
            cues: clock, fraction: slopeAt, duration: playback, spokenLength: playedLength, throughUTF16: nil
        ) == [0])
        #expect(SpeechSync.active(
            cues: clock, fraction: accelerationAt, duration: playback, spokenLength: playedLength, throughUTF16: nil
        ) == [1])
        let slopeWindow = Double(clock[0].endUTF16 - clock[0].startUTF16) / Double(playedLength) * playback
        let accelerationWindow = Double(clock[1].endUTF16 - clock[1].startUTF16) / Double(playedLength) * playback
        #expect(accelerationWindow > slopeWindow)

        let early = SpeechSync.schedule(spoken: spoken, marks: [(segment: nil, anchor: nil), (segment: nil, anchor: nil)], alignment: nil)
        #expect(early[0].startUTF16 < early[1].startUTF16)

        let audio = Data("mp3".utf8).base64EncodedString()
        let payload = """
        {"audio_base64":"\(audio)","alignment":{"characters":["a"],"character_start_times_seconds":[0.2],"character_end_times_seconds":[0.5]}}
        """.data(using: .utf8)!
        let decoded = try #require(SpeechSync.decodeTimestamps(payload, spoken: "a"))
        #expect(decoded.audio == Data("mp3".utf8))
        #expect(decoded.alignment?.startTimes == [0.2])
        let mismatched = try #require(SpeechSync.decodeTimestamps(payload, spoken: "ab"))
        #expect(mismatched.alignment == nil)
    }

    @Test func symbolsInAFormulaAndPointsOnACurveCanBeFound() throws {
        let latex = "a=v_{0}t"
        let a = try #require(FormulaTerms.box(for: "a", in: latex, fontSize: 20))
        let v = try #require(FormulaTerms.box(for: "v0", in: latex, fontSize: 20))
        let same = try #require(FormulaTerms.box(for: "v_0", in: latex, fontSize: 20))
        #expect(a.x < v.x)
        #expect(v == same)
        #expect(FormulaTerms.box(for: "v_{0}", in: latex, fontSize: 20) == v)
        #expect(FormulaTerms.box(for: "z", in: latex, fontSize: 20) == nil)
        let newton = "F = ma"
        let font = 22.0
        let letterA = try #require(FormulaTerms.box(for: "a", in: newton, fontSize: font))
        let letterF = try #require(FormulaTerms.box(for: "F", in: newton, fontSize: font))
        let circled = SpeechMarkLayout.strokes(
            for: .circle(term: "a", anchor: "a"), latex: newton, text: "F = ma", fontSize: font
        )
        #expect(circled.count == 1)
        #expect(circled[0].onFormula)
        #expect(SpeechMarkLayout.intersects(circled[0].rect, letterA))
        #expect(!SpeechMarkLayout.intersects(circled[0].rect, letterF))
        let pointed = SpeechMarkLayout.strokes(
            for: .arrow(from: "F", to: "a", anchor: "força"), latex: newton, text: "a força", fontSize: font
        )
        #expect(pointed.map(\.kind) == [.circle, .arrow, .circle])
        let start = try #require(pointed.first)
        let ring = try #require(pointed.last)
        #expect(SpeechMarkLayout.intersects(start.rect, letterF))
        #expect(SpeechMarkLayout.intersects(ring.rect, letterA))
        #expect(!SpeechMarkLayout.intersects(ring.rect, letterF))
        let spoken = SpeechMarkLayout.strokes(
            for: .highlight(term: "força", anchor: "força"), latex: newton, text: "quanto maior for a força", fontSize: font
        )
        #expect(spoken.count == 1)
        #expect(spoken[0].onFormula == false)
        #expect(spoken[0].rect.x > 0)
        #expect(SpeechMarkLayout.intersects(spoken[0].rect, spoken[0].rect))

        #expect(FormulaTerms.box(for: "a", in: "\\alpha", fontSize: 20) == nil)
        #expect(FormulaTerms.box(for: "alpha", in: "\\alpha", fontSize: 20) != nil)
        #expect(FormulaTerms.key("v_{0}").base == "v")
        #expect(FormulaTerms.key("v_{0}").sub == "0")

        let curve = try #require(FunctionPlot.make(expression: "2*t", variable: "t", xMin: 0, xMax: 5))
        let area = CGSize(width: 300, height: 172)
        let origin = try #require(CurveGraphView.spotlightPoint(graph: curve, x: 0, parameter: 0, size: area))
        let later = try #require(CurveGraphView.spotlightPoint(graph: curve, x: 2, parameter: 0, size: area))
        #expect(origin.x < later.x)
        #expect(later.y < origin.y)
        let mapping = PlotMapping(graph: curve, yRange: curve.yRange, plot: CurveGraphView.plotRect(in: area))
        #expect(later == mapping.point(x: 2, y: 4))
        #expect(CurveGraphView.spotlightPoint(graph: curve, x: 9, parameter: 0, size: area) == nil)

        #expect(PageTerms.line(of: "acceleration", in: "speed\nacceleration is here\n") == 1)
        #expect(PageTerms.line(of: "a", in: "acceleration") == nil)

        #expect(VoiceCheckPlan.voiceEngine(arguments: []) == .automatic)
        #expect(VoiceCheckPlan.voiceEngine(arguments: ["-voiceEngine", "mac"]) == .mac)
        #expect(VoiceCheckPlan.voiceEngine(arguments: ["-voiceEngine", "macOS"]) == .mac)
        #expect(VoiceCheckPlan.voiceEngine(arguments: ["-voiceEngine", "system"]) == .mac)
        #expect(VoiceCheckPlan.voiceEngine(arguments: ["-voiceEngine", "openrouter"]) == .openRouter)
        #expect(VoiceCheckPlan.voiceEngine(arguments: ["-voiceEngine", "ElevenLabs"]) == .openRouter)
        #expect(VoiceCheckPlan.voiceEngine(arguments: ["-voiceEngine"]) == .automatic)
        #expect(VoiceCheckPlan.voiceEngine(arguments: ["-voiceEngine", "nope"]) == .automatic)
        #expect(VoiceCheckPlan.transcript(arguments: ["LearnLayer", "-voiceCheck", "what is a"]) == "what is a")
        #expect(VoiceCheckPlan.transcript(arguments: ["-voiceCheck"]) == nil)
        #expect(VoiceCheckPlan.transcript(arguments: ["-voiceCheck", "-costCap"]) == nil)
        #expect(VoiceCheckPlan.outputDirectory(arguments: ["-voiceCheckDir", "/tmp/out"], temporaryDirectory: "/var/folders/x/") == "/tmp/out")
        #expect(VoiceCheckPlan.outputDirectory(arguments: [], temporaryDirectory: "/var/folders/x") == "/var/folders/x/VoiceCheck")
        let sample = VoiceCheckPlan.context(
            transcript: "what is a", question: "  ", page: "", subject: nil, knownNeedsStrong: nil, useSampleIfEmpty: true
        )
        #expect(sample.questionText == VoiceCheckPlan.sampleQuestion)
        #expect(sample.knownNeedsStrong == true)
        let kept = VoiceCheckPlan.context(
            transcript: "what is a", question: "x = x0 + v0*t", page: "page", subject: "Física", knownNeedsStrong: false, useSampleIfEmpty: true
        )
        #expect(kept.questionText == "x = x0 + v0*t")
        #expect(kept.knownNeedsStrong == false)
        let sentence = "The slope is the acceleration. The letter a is next."
        let cues = SpeechSync.schedule(spoken: sentence, marks: [(segment: nil, anchor: "acceleration"), (segment: 1, anchor: nil)], alignment: nil)
        let first = VoiceCheckPlan.newlyStarted(
            cues: cues, spokenLength: (sentence as NSString).length, fraction: 0, duration: 0, throughUTF16: cues[0].endUTF16, already: []
        )
        #expect(first == [0])
        let again = VoiceCheckPlan.newlyStarted(
            cues: cues, spokenLength: (sentence as NSString).length, fraction: 0, duration: 0, throughUTF16: cues[0].endUTF16, already: Set(first)
        )
        #expect(again.isEmpty)
        #expect(VoiceCheckPlan.highlightLine(index: 0, term: "a", seconds: 1.2) == "highlight 0 a 1.200")
        #expect(VoiceCheckPlan.rangeLine(location: 4, length: 5, seconds: 0.4) == "range 4 5 0.400")
        #expect(VoiceCheckPlan.highlightLabel(term: nil, anchor: nil, index: 0) == "segment 0")
        #expect(VoiceCheckPlan.highlightLabel(term: "a", anchor: "mark", index: 0) == "a")
        #expect(VoiceCheckPlan.backdropLatex(question: "x = x0 + v0*t", formulas: []) == "x = x_{0} + v_{0} t")
        #expect(VoiceCheckPlan.backdropLatex(question: "A long question.", formulas: ["a=v_{0}t"]) == "a=v_{0}t")

        #expect(VoiceLocale.identifier(detectedLanguage: "pt", preferred: ["pt-PT", "en-GB"]) == "pt-PT")
        #expect(VoiceLocale.identifier(detectedLanguage: "pt", preferred: ["pt-BR"]) == "pt-BR")
        #expect(VoiceLocale.identifier(detectedLanguage: "en", preferred: ["en-GB", "pt-PT"]) == "en-GB")
        #expect(VoiceLocale.identifier(detectedLanguage: "es", preferred: ["es-MX", "en-US"]) == "es-MX")
        #expect(VoiceLocale.identifier(detectedLanguage: nil, preferred: ["pt-PT"]) == "pt-PT")
        #expect(VoiceLocale.identifier(detectedLanguage: "en", preferred: ["pt-PT"]) == "en")
        #expect(VoiceLocale.promptLanguage(identifier: "pt-PT").contains("pt-PT"))
        #expect(VoiceLocale.speechCode(detectedLanguage: "pt", preferred: ["pt-PT"], available: ["pt-BR", "pt-PT", "en-US"]) == "pt-PT")
        #expect(VoiceLocale.speechCode(detectedLanguage: "en", preferred: ["en-GB"], available: ["en-US", "en-GB"]) == "en-GB")
        #expect(VoiceLocale.speechCode(detectedLanguage: "es", preferred: ["es-ES"], available: ["es-MX", "es-ES"]) == "es-ES")

        let portugal = SpeechVoicePlan.selection(locale: "pt-PT", storedVoice: "river", model: SpeechPrice.defaultModel)
        #expect(portugal.voice == SpeechVoicePlan.europeanPortugueseVoice)
        #expect(portugal.model == SpeechPrice.flashModel)
        #expect(portugal.languageCode == "pt")
        let brazil = SpeechVoicePlan.selection(locale: "pt-BR", storedVoice: "", model: SpeechPrice.defaultModel)
        #expect(brazil.voice == SpeechVoicePlan.brazilianPortugueseVoice)
        #expect(brazil.voice != portugal.voice)
        #expect(brazil.languageCode == "pt")
        let english = SpeechVoicePlan.selection(locale: "en-US", storedVoice: "river", model: SpeechPrice.defaultModel)
        #expect(english.voice == AISettings.defaultSpeechVoiceID)
        #expect(english.model == SpeechPrice.defaultModel)
        #expect(english.languageCode == nil)
        let chosen = SpeechVoicePlan.selection(locale: "pt-PT", storedVoice: "custom-voice", model: SpeechPrice.defaultModel)
        #expect(chosen.voice == "custom-voice")
        #expect(chosen.model == SpeechPrice.defaultModel)
        let voices = [
            SystemVoiceChoice(name: "Luciana", language: "pt-BR", identifier: "com.apple.voice.pt-BR.Luciana"),
            SystemVoiceChoice(name: "Joana", language: "pt-PT", identifier: "com.apple.voice.pt-PT.Joana"),
            SystemVoiceChoice(name: "Samantha", language: "en-US", identifier: "com.apple.voice.en-US.Samantha"),
        ]
        #expect(SystemVoicePlan.pick(locale: "pt-PT", available: voices)?.name == "Joana")
        #expect(SystemVoicePlan.pick(locale: "pt-BR", available: voices)?.name == "Luciana")
        #expect(SystemVoicePlan.pick(locale: "pt-BR", available: [voices[1]]) == nil)
        #expect(SystemVoicePlan.pick(locale: "en-GB", available: voices)?.language == "en-US")

        let emptyPage = VoiceTutorPrompt.user(transcript: "explica", question: "F = ma", page: "", subject: nil)
        #expect(emptyPage.contains("Page: none. Do not refer to a page."))
        #expect(!emptyPage.contains("Page:\n"))

        #expect(SpeechClock.duration(reported: 0, characters: 140) == 10)
        #expect(SpeechClock.duration(reported: 4, characters: 10) == 4)
        #expect(SpeechClock.range(spokenLength: 20, fraction: 0, previous: 0).length == 0)
        #expect(SpeechClock.range(spokenLength: 20, fraction: 0.5, previous: 0) == NSRange(location: 0, length: 10))
        let timed = "The acceleration is the slope. The force follows mass."
        let timedCues = SpeechSync.schedule(
            spoken: timed, marks: [(segment: 0, anchor: "slope"), (segment: 1, anchor: "force")], alignment: nil
        )
        let timedDuration = SpeechClock.duration(reported: 0, characters: timed.count)
        let timedLength = (timed as NSString).length
        #expect(SpeechSync.started(
            cues: timedCues, fraction: 0.05, duration: timedDuration, spokenLength: timedLength, throughUTF16: nil
        ).isEmpty)
        #expect(SpeechSync.started(
            cues: timedCues, fraction: 0.5, duration: timedDuration, spokenLength: timedLength, throughUTF16: nil
        ) == [0])
        #expect(SpeechSync.started(
            cues: timedCues, fraction: 1, duration: timedDuration, spokenLength: timedLength, throughUTF16: nil
        ).contains(1))

        let formulaBounds = FormulaTerms.bounds(in: newton, fontSize: font)
        let onTheCard = SpeechMarkLayout.placed(
            rect: letterA, bounds: formulaBounds, proposedWidth: 420, proposedHeight: 200
        )
        #expect(abs(onTheCard.x - letterA.x) < 0.01)
        #expect(onTheCard.x + onTheCard.width <= formulaBounds.width + 0.01)
        #expect(onTheCard.x < 160)
        let onTheFormula = SpeechMarkLayout.placed(
            rect: letterA, bounds: formulaBounds, proposedWidth: formulaBounds.width, proposedHeight: formulaBounds.height
        )
        #expect(abs(onTheFormula.x - letterA.x) < 0.01)

        let paid = VoiceCheckPlan.engineLine(
            engine: "OpenRouter/ElevenLabs",
            model: SpeechPrice.flashModel,
            voice: SpeechVoicePlan.europeanPortugueseVoice,
            httpStatus: 200,
            cost: 0.02
        )
        #expect(paid == "speech engine OpenRouter/ElevenLabs model \(SpeechPrice.flashModel) voice \(SpeechVoicePlan.europeanPortugueseVoice) http 200 cost 0.020000")
        #expect(VoiceCheckPlan.engineLine(
            engine: "AVSpeech", model: nil, voice: "com.apple.voice.pt-PT.Joana", httpStatus: nil, cost: nil
        ) == "speech engine AVSpeech voice com.apple.voice.pt-PT.Joana")
        let formula = VoiceTutorContext(
            transcript: "x0", questionText: "x = x0 + v0*t", pageText: "", subject: "Physics", knownNeedsStrong: true
        )
        #expect(VoiceTutorProvider.localeIdentifier(for: formula, preferred: ["pt-PT"]) == "pt-PT")
        let englishContext = VoiceTutorContext(
            transcript: "I will start with item 2.1", questionText: "Problem 2", pageText: "", subject: "Math", knownNeedsStrong: true
        )
        #expect(VoiceTutorProvider.localeIdentifier(for: englishContext, preferred: ["en-US"]) == VoiceTutorProvider.tutorLocale)

        let json = """
        {"spoken":"The letter a is the coefficient.","drawing":[
          {"op":"circle","term":"a","segment":0,"anchor":"letter a","point":null},
          {"op":"plot","expression":"2*t","variable":"t","xMin":0,"xMax":5,"point":2,"segment":null,"anchor":"curve"}
        ]}
        """
        let reply = try VoiceTutorReply.decode(from: json)
        #expect(reply.drawing[0].segment == 0)
        #expect(reply.drawing[0].anchor == "letter a")
        #expect(reply.drawing[0].term == "a")
        #expect(reply.drawing[1].point == 2)
        #expect(reply.drawing[1].anchor == nil)

        let placeholder = """
        {"spoken":"The letter a is the coefficient.","drawing":[
          {"op":"circle","term":"a","segment":0,"anchor":"mark"},
          {"op":"highlight","term":"z","segment":1,"anchor":"missing phrase"}
        ]}
        """
        let repaired = try VoiceTutorReply.decode(from: placeholder)
        #expect(repaired.drawing[0].anchor == "a")
        #expect(repaired.drawing[1].anchor == nil)
        #expect(repaired.drawing[1].segment == 1)
    }

    @Test func longAnswersSplitIntoLines() {
        let text = "(a) Picard–Lindelöf; (b) 1+t ≤ y(t) ≤ 1+2t (t≥0) ⇒ lim y(t)=+∞"
        let pieces = AnswerTextLayout.pieces(from: text)
        #expect(pieces.count >= 2)
    }

    @Test func aSymbolMarkUsesTheMentionNotTheArticle() throws {
        let spoken = "A força é igual à massa vezes a aceleração. O a é a aceleração."
        let article = try #require(SpeechSync.wordRange(of: "a", in: spoken))
        let symbol = SpeechSync.schedule(
            spoken: spoken,
            marks: [(segment: nil, anchor: "a", term: "a")],
            alignment: nil
        )
        #expect(symbol[0].startUTF16 > article.location)
        #expect(SpeechSync.isNamedSymbol(NSRange(location: symbol[0].startUTF16, length: 1), in: spoken))
        let articlePhrase = SpeechSync.schedule(
            spoken: spoken,
            marks: [(segment: nil, anchor: "A força", term: "a")],
            alignment: nil
        )
        #expect(articlePhrase[0].startUTF16 > article.location)
        let phrase = SpeechSync.schedule(
            spoken: spoken,
            marks: [(segment: nil, anchor: "O a é", term: "a")],
            alignment: nil
        )
        let window = try #require(SpeechSync.wordRange(of: "O a é", in: spoken))
        #expect(phrase[0].startUTF16 >= window.location)
        #expect(phrase[0].startUTF16 < window.location + window.length)
        let english = "A force equals mass times acceleration. The symbol a is next."
        let englishMark = SpeechSync.schedule(
            spoken: english,
            marks: [(segment: nil, anchor: "a", term: "a")],
            alignment: nil
        )
        let englishArticle = try #require(SpeechSync.wordRange(of: "a", in: english))
        #expect(englishMark[0].startUTF16 > englishArticle.location)
    }

    @Test func aPhraseAndASegmentDrawOnTheFormula() {
        let font = 22.0
        let latex = "F = ma"
        let bounds = FormulaTerms.bounds(in: latex, fontSize: font)
        let phrase = SpeechMarkLayout.strokes(
            for: .highlight(term: "força é igual", anchor: "força é igual"),
            latex: latex, text: latex, fontSize: font
        )
        #expect(phrase.count == 1)
        #expect(phrase[0].kind == .underline)
        #expect(phrase[0].onFormula)
        #expect(abs(phrase[0].rect.width - bounds.width) < 0.01)
        let segment = SpeechMarkLayout.strokes(
            for: .highlight(term: "", segment: 0),
            latex: latex, text: latex, fontSize: font
        )
        #expect(segment.count == 1)
        #expect(segment[0].onFormula)
        #expect(abs(segment[0].rect.width - bounds.width) < 0.01)
        let inQuestion = SpeechMarkLayout.strokes(
            for: .highlight(term: "força é igual", anchor: "força é igual"),
            latex: latex, text: "A força é igual à massa.", fontSize: font
        )
        #expect(inQuestion.count == 1)
        #expect(inQuestion[0].onFormula == false)
        #expect(inQuestion[0].rect.x > 0)
    }

    @Test func timingsUseTheAudioDurationRatherThanAShortEstimate() throws {
        var frame = Data([0xFF, 0xFB, 0x90, 0x00])
        frame.append(Data(repeating: 0, count: 413))
        let one = try #require(SpeechClock.mediaDuration(of: frame))
        #expect(abs(one - 1152.0 / 44100.0) < 0.0001)
        let two = try #require(SpeechClock.mediaDuration(of: frame + frame))
        #expect(abs(two - one * 2) < 0.0001)
        var tagged = Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        tagged.append(frame)
        let skipped = try #require(SpeechClock.mediaDuration(of: tagged))
        #expect(abs(skipped - one) < 0.0001)
        let scaled = SpeechClock.playbackClock(reported: 3, media: 8, elapsed: 4, characters: 40, finished: false)
        #expect(abs(scaled.duration - 8) < 0.001)
        #expect(abs(scaled.fraction - 0.5) < 0.001)
        let heard = SpeechClock.playbackClock(reported: 8, media: 8, elapsed: 10.4, characters: 40, finished: true)
        #expect(heard.fraction == 1)
        #expect(abs(heard.duration - 10.4) < 0.001)
        let portugueseFile = SpeechClock.playbackClock(
            reported: 22.46, media: 22.46, decoded: 23.62, elapsed: 22.46, characters: 400, finished: false
        )
        #expect(abs(portugueseFile.duration - 23.62) < 0.001)
        #expect(abs(portugueseFile.fraction - 1) < 0.001)
        let englishFile = SpeechClock.playbackClock(
            reported: 26.65, media: 26.65, decoded: 30.91, elapsed: 13.325, characters: 500, finished: false
        )
        #expect(abs(englishFile.duration - 30.91) < 0.001)
        #expect(abs(englishFile.fraction * englishFile.duration - 15.455) < 0.02)
        let aligned = SpeechAlignment(startTimes: [0, 11.23], endTimes: [11.23, 22.46])
        let fitted = SpeechClock.fit(aligned, to: 23.62)
        #expect(abs((fitted.endTimes.last ?? 0) - 23.62) < 0.01)
        #expect(abs((fitted.startTimes.last ?? 0) - 11.23 * 23.62 / 22.46) < 0.01)
        let framesLonger = SpeechClock.playbackClock(
            reported: 18.99, media: 20.76, decoded: 18.99, elapsed: 18.99, characters: 300, finished: false
        )
        #expect(abs(framesLonger.duration - 20.76) < 0.001)
        #expect(abs(framesLonger.fraction - 1) < 0.001)
        let playerLonger = SpeechClock.playbackClock(
            reported: 20.76, media: 18.99, decoded: 18.99, elapsed: 10.38, characters: 300, finished: false
        )
        #expect(abs(playerLonger.duration - 20.76) < 0.001)
        #expect(abs(playerLonger.fraction * playerLonger.duration - 10.38) < 0.02)
        let portugueseScaled = SpeechClock.scale([4.31, 18.99], to: 20.76)
        #expect(abs((portugueseScaled.last ?? 0) - 20.76) < 0.001)
        let englishScaled = SpeechClock.scale([4.0, 19.33], to: 21.58)
        #expect(abs((englishScaled.last ?? 0) - 21.58) < 0.001)
        let alreadyClose = SpeechClock.scale([4.0, 20.50], to: 20.76)
        #expect(abs((alreadyClose.last ?? 0) - 20.50) < 0.001)
        let tail = [Float](repeating: 0.2, count: 100) + [Float](repeating: 0, count: 50)
        #expect(abs(SpeechClock.trailingSilence(tail, sampleRate: 100) - 0.5) < 0.001)
        let endLine = VoiceCheckPlan.rangeEndLine(seconds: 18.99, audio: 20.76, trailingSilence: 1.77)
        #expect(endLine == "range end 18.990 audible 18.990 audio 20.760")
    }

    @Test func aMarkerTimesTheSymbolNotTheArticle() throws {
        let portuguese = """
        {"spoken":"A aceleração é a rapidez com que a velocidade muda. O mesmo [[1]]a aparece outra vez.","drawing":[
          {"op":"highlight","term":"força é igual","segment":0,"anchor":"a rapidez","point":null},
          {"op":"circle","term":"a","segment":null,"anchor":"a aparece","point":null}
        ]}
        """
        let portugueseReply = try VoiceTutorReply.decode(from: portuguese)
        #expect(!portugueseReply.spoken.contains("[["))
        #expect(portugueseReply.spoken.contains("O mesmo a aparece"))
        #expect(portugueseReply.markerCount == 1)
        #expect(portugueseReply.modelSpoken.contains("[[1]]"))
        let portugueseRaw = VoiceCheckPlan.rawSpokenLine(markers: portugueseReply.markerCount, text: portugueseReply.modelSpoken)
        #expect(portugueseRaw.hasPrefix("markers 1\nspoken raw:"))
        #expect(portugueseRaw.contains("[[1]]a"))
        let symbol = try #require(portugueseReply.drawing[1].mentionUTF16)
        let article = try #require(SpeechSync.wordRange(of: "a", in: portugueseReply.spoken))
        #expect(symbol > article.location)
        let portugueseCues = SpeechSync.schedule(
            spoken: portugueseReply.spoken,
            marks: portugueseReply.drawing.map { (segment: $0.segment, anchor: $0.anchor, term: $0.term, mention: $0.mentionUTF16) },
            alignment: nil
        )
        #expect(portugueseCues[1].startUTF16 == symbol)
        let portugueseText = portugueseReply.spoken as NSString
        let around = portugueseText.substring(with: NSRange(location: symbol - 6, length: 8))
        #expect(around == "mesmo a ")

        let english = """
        {"spoken":"The force on a mass is the push. The same [[0]]a appears in the formula.","drawing":[
          {"op":"circle","term":"a","segment":null,"anchor":"a mass","point":null}
        ]}
        """
        let englishReply = try VoiceTutorReply.decode(from: english)
        #expect(englishReply.markerCount == 1)
        #expect(englishReply.modelSpoken.contains("[[0]]"))
        let englishSymbol = try #require(englishReply.drawing[0].mentionUTF16)
        let englishArticle = try #require(SpeechSync.wordRange(of: "a", in: englishReply.spoken))
        #expect(englishSymbol > englishArticle.location)
        let englishCues = SpeechSync.schedule(
            spoken: englishReply.spoken,
            marks: [(segment: nil, anchor: "a mass", term: "a", mention: englishReply.drawing[0].mentionUTF16)],
            alignment: nil
        )
        #expect(englishCues[0].startUTF16 == englishSymbol)
        let englishText = englishReply.spoken as NSString
        #expect(englishText.substring(with: NSRange(location: englishSymbol - 5, length: 7)) == "same a ")
    }

    @Test func aSymbolMarkCirclesTheGlyphNotTheProduct() throws {
        let font = 22.0
        let latex = "F = ma"
        let letterA = try #require(FormulaTerms.box(for: "a", in: latex, fontSize: font))
        let letterM = try #require(FormulaTerms.box(for: "m", in: latex, fontSize: font))
        let symbol = SpeechMarkLayout.strokes(
            for: .highlight(term: "a", anchor: "a aparece"), latex: latex, text: "F = ma", fontSize: font
        )
        let circled = try #require(symbol.first)
        #expect(circled.kind == .circle)
        #expect(circled.onFormula)
        #expect(circled.rect == letterA)
        #expect(!SpeechMarkLayout.intersects(circled.rect, letterM))
        let product = SpeechMarkLayout.strokes(
            for: .highlight(term: "ma"), latex: latex, text: "F = ma", fontSize: font
        )
        let productStroke = try #require(product.first)
        #expect(productStroke.kind == .circle)
        #expect(productStroke.rect == letterA)
        #expect(!SpeechMarkLayout.intersects(productStroke.rect, letterM))
    }

    @Test func aMarkerOnTheSymbolsNameUnderlinesTheFormulaAndRingsNoGlyph() throws {
        let portuguese = """
        {"spoken":"A [[0]]aceleração é a rapidez com que a velocidade muda.","drawing":[
          {"op":"highlight","term":"aceleração","segment":0,"anchor":"aceleração","point":null}
        ]}
        """
        let portugueseReply = try VoiceTutorReply.decode(from: portuguese)
        #expect(portugueseReply.drawing[0].mentioned == "aceleração")
        let font = 22.0
        let latex = "F = ma"
        let letterA = try #require(FormulaTerms.box(for: "a", in: latex, fontSize: font))
        let named = SpeechMarkLayout.strokes(
            for: portugueseReply.drawing[0], latex: latex, text: latex, fontSize: font
        )
        let bounds = FormulaTerms.bounds(in: latex, fontSize: font)
        let namedStroke = try #require(named.first)
        #expect(named.count == 1)
        #expect(namedStroke.kind == .underline)
        #expect(namedStroke.onFormula)
        #expect(namedStroke.atoms.isEmpty)
        #expect(namedStroke.rect != letterA)
        let english = """
        {"spoken":"The [[0]]acceleration is how quickly the speed changes.","drawing":[
          {"op":"highlight","term":"acceleration","segment":null,"anchor":"acceleration","point":null}
        ]}
        """
        let englishReply = try VoiceTutorReply.decode(from: english)
        #expect(englishReply.drawing[0].mentioned == "acceleration")
        let englishMark = SpeechMarkLayout.strokes(
            for: englishReply.drawing[0], latex: latex, text: latex, fontSize: font
        )
        #expect(englishMark.map(\.kind) == [.underline])
        #expect(englishMark.first?.atoms.isEmpty == true)
        let unknown = """
        {"spoken":"A [[0]]rapidez muda.","drawing":[
          {"op":"highlight","term":"rapidez","segment":null,"anchor":"rapidez","point":null}
        ]}
        """
        let unknownReply = try VoiceTutorReply.decode(from: unknown)
        let fallback = SpeechMarkLayout.strokes(
            for: unknownReply.drawing[0], latex: latex, text: latex, fontSize: font
        )
        let underline = try #require(fallback.first)
        #expect(underline.kind == .underline)
        #expect(underline.onFormula)
        #expect(abs(underline.rect.width - bounds.width) < 0.01)
    }

    @Test func aMarkerBeforeASingleSymbolCirclesThatGlyph() throws {
        let spoken = """
        {"spoken":"The [[0]]a is how quickly the speed changes.","drawing":[
          {"op":"highlight","term":"a is how quickly","segment":null,"anchor":"a is how quickly","point":null}
        ]}
        """
        let reply = try VoiceTutorReply.decode(from: spoken)
        #expect(reply.drawing[0].mentioned == "a")
        let font = 22.0
        let latex = "F = ma"
        let letterA = try #require(FormulaTerms.box(for: "a", in: latex, fontSize: font))
        let bounds = FormulaTerms.bounds(in: latex, fontSize: font)
        let strokes = SpeechMarkLayout.strokes(for: reply.drawing[0], latex: latex, text: latex, fontSize: font)
        let circled = try #require(strokes.first)
        #expect(circled.kind == .circle)
        #expect(circled.rect == letterA)
        #expect(abs(circled.rect.width - bounds.width) > 1)
        let formula = """
        {"spoken":"The [[0]]a is how quickly.","drawing":[
          {"op":"formula","latex":"F = ma","segment":0,"anchor":null,"point":null}
        ]}
        """
        let formulaReply = try VoiceTutorReply.decode(from: formula)
        #expect(formulaReply.drawing[0].mentioned == "a")
        let formulaStrokes = SpeechMarkLayout.strokes(
            for: formulaReply.drawing[0], latex: latex, text: latex, fontSize: font
        )
        #expect(formulaStrokes.first?.kind == .circle)
        #expect(formulaStrokes.first?.rect == letterA)
    }

    @Test func aSymbolAnswerKeepsThePageFormulaWhenTheReplyWritesNone() throws {
        let reply = try VoiceTutorReply.decode(from: """
        {"spoken":"Na tua página, o [[0]]a é a aceleração do carro. Queres que vejamos o termo com [[1]]a na fórmula?","drawing":[
          {"op":"circle","term":"a","segment":null,"anchor":null,"point":null},
          {"op":"highlight","term":"a","segment":null,"anchor":null,"point":null}
        ]}
        """)
        let context = VoiceTutorContext(
            transcript: "o que significa a letra a", questionText: "",
            pageText: "A car speeds up with a constant acceleration a.\nx(t) = x₀ + v₀t + ½at²\nWhen a is positive",
            subject: "Física", knownNeedsStrong: true
        )
        let completed = VoiceTutorProvider.completed(reply, for: context)
        #expect(completed.presentedFormula(question: context.questionText) == "x(t) = x_{0} + v_{0} t + \\frac{1}{2} a t^{2}")
        #expect(completed.drawing == reply.drawing)
    }

    @Test func aPortugueseAnswerWithAFormulaAlwaysDrawsIt() throws {
        let localized = """
        {"spoken":"A [[0]]força é igual à massa vezes a [[1]]a.","drawing":[
          {"op":"circle","term":"F","segment":null,"anchor":"força","point":null},
          {"op":"circle","term":"a","segment":null,"anchor":"a","point":null},
          {"op":"fórmula","term":"F = ma","latex":null,"anchor":null,"point":null}
        ]}
        """
        let reply = try VoiceTutorReply.decode(from: localized)
        #expect(reply.drawing.count == 3)
        let drawn = VoiceCheckPlan.presentedFormula(
            drawing: reply.drawing, question: "Explica a segunda lei de Newton.", spoken: reply.spoken
        )
        #expect(drawn == "F = ma")
        let font = 22.0
        let letterF = try #require(FormulaTerms.box(for: "F", in: drawn ?? "", fontSize: font))
        let letterA = try #require(FormulaTerms.box(for: "a", in: drawn ?? "", fontSize: font))
        let force = SpeechMarkLayout.strokes(for: reply.drawing[0], latex: drawn ?? "", text: "", fontSize: font)
        let acceleration = SpeechMarkLayout.strokes(for: reply.drawing[1], latex: drawn ?? "", text: "", fontSize: font)
        #expect(force.map(\.kind) == [.underline], "a cue on the word força rings no glyph")
        #expect(force.first?.atoms.isEmpty == true)
        #expect(force.first?.rect != letterF)
        #expect(acceleration.first?.kind == .circle)
        #expect(acceleration.first?.rect == letterA)
        let circlesOnly = """
        {"spoken":"A [[0]]força e o [[1]]a.","drawing":[
          {"op":"circle","term":"F","segment":null,"anchor":"força","point":null},
          {"op":"circle","term":"a","segment":null,"anchor":"a","point":null}
        ]}
        """
        let circles = try VoiceTutorReply.decode(from: circlesOnly)
        let question = "Segunda lei de Newton.\nF = ma\nA força é o produto da massa pela aceleração."
        let fromQuestion = VoiceCheckPlan.presentedFormula(
            drawing: circles.drawing, question: question, spoken: circles.spoken
        )
        #expect(fromQuestion == "F = ma")
        let onPage = SpeechMarkLayout.strokes(for: circles.drawing[0], latex: fromQuestion ?? "", text: question, fontSize: font)
        #expect(onPage.map(\.kind) == [.underline])
        #expect(onPage.first?.atoms.isEmpty == true)
        #expect(onPage.first?.rect != letterF)
        let prose = VoiceCheckPlan.presentedFormula(
            drawing: circles.drawing, question: "Explica a segunda lei de Newton.", spoken: circles.spoken
        )
        #expect(prose == nil)
    }

    private func flags(
        code: UInt16, option: Bool = false, function: Bool = false, command: Bool = false, control: Bool = false
    ) -> TalkKeyEvent {
        TalkKeyEvent(kind: .flagsChanged, keyCode: code, option: option, function: function, command: command, control: control, isRepeat: false)
    }
}
