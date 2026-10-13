//
//  VoiceTutorSpend.swift
//  LearnLayer
//

import Foundation

/// The spoken reply's character estimate, reserved against `-costCap` before
/// OpenRouter speech is called and added to the same ledger as the model calls.
/// A turn that never leaves the Mac (no key, or the request failed) is not billed.
enum VoiceTutorSpend {
    #if DEBUG
    /// Nil when this utterance would pass the cap. The reservation stays until
    /// `record` or `abandon`.
    static func reserve(text: String, model: String = SpeechPrice.defaultModel) -> OpenRouterClient.CallHold? {
        OpenRouterClient.reserve(estimate: SpeechPrice.estimateDollars(for: text, model: model))
    }

    /// Bills the estimate. The speech response is audio, not a price.
    static func record(text: String, model: String = SpeechPrice.defaultModel, hold: OpenRouterClient.CallHold?) {
        let usage = ReportedUsage(cost: SpeechPrice.estimateDollars(for: text, model: model), totalTokens: 0)
        OpenRouterClient.record(usage, model: SpeechPrice.modelID(model), hold: hold)
    }

    static func abandon(_ hold: OpenRouterClient.CallHold?) {
        OpenRouterClient.abandon(hold)
    }
    #endif
}
