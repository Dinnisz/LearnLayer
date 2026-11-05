//
//  AISettings.swift
//  LearnLayer
//

import Foundation

enum AISettings {
    /// Fast and cheap; good enough for most equations.
    static let defaultModel = "anthropic/claude-haiku-5.5"
    /// Used for "Explain better", and when the default model's maths fails the checks.
    static let strongModel = "anthropic/claude-sonnet-5.5"
    /// The mascot's lesson on a solved question («Explica-me» and a doubt): cheap, with Sonnet behind it
    /// when its reply cannot be played or skips a step of the solution.
    static let lessonModel = "deepseek/deepseek-v4.1-flash"
    static let modelKey = "openRouterModel"
    static let figureModelKey = "openRouterFigureModel"
    static let speechModelKey = "openRouterSpeechModel"
    /// Kept so a voice id saved before speech moved to OpenRouter still applies.
    static let elevenLabsVoiceKey = "elevenLabsVoiceID"
    /// `TalkKey.rawValue`. Empty or unknown keeps Option.
    static let talkKeyStorage = "voiceTalkKey"
    /// Low-latency ElevenLabs model on OpenRouter. Flash is the cheaper option.
    static let defaultSpeechModel = SpeechPrice.defaultModel
    static let flashSpeechModel = SpeechPrice.flashModel
    /// `river` is the models-API premade voice that is relaxed and gender-neutral, so the tutor stays calm, clear, and mid-pitch.
    static let defaultSpeechVoiceID = "river"

    /// The model for questions that rely on a figure (circuits, diagrams):
    /// it must read images well. Changeable in Settings.
    static var figureModel: String {
        let stored = UserDefaults.standard.string(forKey: figureModelKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return stored.isEmpty ? strongModel : stored
    }

    /// OpenRouter model id, changeable in Settings.
    static var model: String {
        let stored = UserDefaults.standard.string(forKey: modelKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return stored.isEmpty ? defaultModel : stored
    }

    /// Hold this key to talk. The microphone button is the other way in.
    static var talkKey: TalkKey {
        talkKey(stored: UserDefaults.standard.string(forKey: talkKeyStorage))
    }

    static func talkKey(stored: String?) -> TalkKey {
        TalkKey.resolved(stored)
    }

    /// ElevenLabs model id on OpenRouter. Empty in Settings keeps v4 Turbo.
    static var speechModel: String {
        let stored = UserDefaults.standard.string(forKey: speechModelKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return SpeechPrice.modelID(stored)
    }

    /// The ElevenLabs voice id sent as `voice`. Empty in Settings keeps the public default.
    static var speechVoiceID: String {
        let stored = UserDefaults.standard.string(forKey: elevenLabsVoiceKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return stored.isEmpty ? defaultSpeechVoiceID : stored
    }

    /// The student's own language, so explanations read naturally even before
    /// the interface is translated.
    /// Settings › Language (English or European Portuguese).
    static var studentLanguage: String {
        TutorLanguage.current.promptName
    }
}
