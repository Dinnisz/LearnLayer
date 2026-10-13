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
    static let modelKey = "openRouterModel"
    static let figureModelKey = "openRouterFigureModel"
    static let elevenLabsVoiceKey = "elevenLabsVoiceID"
    /// `TalkKey.rawValue`. Empty or unknown keeps Option.
    static let talkKeyStorage = "voiceTalkKey"
    /// Rachel, a public premade ElevenLabs voice. Not a secret; Settings replaces it.
    static let defaultElevenLabsVoiceID = "21m00Tcm4TlvDq8ikWAM"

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

    /// The voice ElevenLabs speaks with. Empty in Settings keeps the public default.
    static var elevenLabsVoiceID: String {
        let stored = UserDefaults.standard.string(forKey: elevenLabsVoiceKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return stored.isEmpty ? defaultElevenLabsVoiceID : stored
    }

    /// The student's own language, so explanations read naturally even before
    /// the interface is translated.
    static var studentLanguage: String {
        let code = Locale.preferredLanguages.first ?? "en"
        return Locale(identifier: "en").localizedString(forIdentifier: code) ?? code
    }
}
