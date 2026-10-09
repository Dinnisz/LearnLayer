//
//  AISettings.swift
//  LearnLayer
//

import Foundation

enum AISettings {
    static let defaultModel = "anthropic/claude-sonnet-5.5"
    static let modelKey = "openRouterModel"

    /// OpenRouter model id, changeable in Settings.
    static var model: String {
        let stored = UserDefaults.standard.string(forKey: modelKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return stored.isEmpty ? defaultModel : stored
    }

    /// The student's own language, so explanations read naturally even before
    /// the interface is translated.
    static var studentLanguage: String {
        let code = Locale.preferredLanguages.first ?? "en"
        return Locale(identifier: "en").localizedString(forIdentifier: code) ?? code
    }
}
