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

    @Test func paidVoiceNeedsAKeyAVoiceAndASuccessfulAttempt() {
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: false, voiceID: "voice", attemptFailed: false) == .system)
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: true, voiceID: "voice", attemptFailed: false) == .elevenLabs)
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: true, voiceID: "voice", attemptFailed: true) == .system)
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: true, voiceID: "  ", attemptFailed: false) == .system)
        #expect(SpeechPlaybackPlan.engine(hasAPIKey: false, voiceID: "", attemptFailed: true) == .system)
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

    @Test func characterEstimateUsesTheMultilingualRate() {
        #expect(ElevenLabsPrice.estimateDollars(for: "") == 0)
        #expect(ElevenLabsPrice.characters(in: "a b") == 3)
        #expect(ElevenLabsPrice.characters(in: "e\u{0301}") == 2)
        let thousand = String(repeating: "a", count: 1_000)
        #expect(abs(ElevenLabsPrice.estimateDollars(for: thousand) - 0.08) < 1e-12)
        let over = String(repeating: "b", count: 10_050)
        #expect(ElevenLabsPrice.characters(in: over) == 10_000)
        #expect(abs(ElevenLabsPrice.estimateDollars(for: over) - 0.8) < 1e-12)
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
        #expect(abs(OpenRouterClient.ledger.cost - 0.08) < 1e-12)
        #expect(abs(OpenRouterClient.spentThisRun - 0.08) < 1e-12)
        #expect(OpenRouterClient.callsThisRun == 1)
        #expect(!OpenRouterClient.costCapExceeded)
    }
    #endif
}
