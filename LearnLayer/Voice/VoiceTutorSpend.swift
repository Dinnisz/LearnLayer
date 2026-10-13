//
//  VoiceTutorSpend.swift
//  LearnLayer
//

import Foundation

/// The spoken reply's character estimate, reserved against `-costCap` before
/// ElevenLabs is called and added to the same ledger as the model calls.
/// A turn that never leaves the Mac (no key, or the request failed) is not billed.
enum VoiceTutorSpend {
    #if DEBUG
    /// Nil when this utterance would pass the cap. The reservation stays until
    /// `record` or `abandon`.
    static func reserve(text: String) -> OpenRouterClient.CallHold? {
        OpenRouterClient.reserve(estimate: ElevenLabsPrice.estimateDollars(for: text))
    }

    /// Bills the estimate. ElevenLabs returns audio, not a price.
    static func record(text: String, hold: OpenRouterClient.CallHold?) {
        let usage = ReportedUsage(cost: ElevenLabsPrice.estimateDollars(for: text), totalTokens: 0)
        OpenRouterClient.record(usage, model: "elevenlabs/" + ElevenLabsPrice.modelID, hold: hold)
    }

    static func abandon(_ hold: OpenRouterClient.CallHold?) {
        OpenRouterClient.abandon(hold)
    }
    #endif
}
