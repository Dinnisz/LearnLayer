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

    /// The student's own language, so explanations read naturally even before
    /// the interface is translated.
    static var studentLanguage: String {
        let code = Locale.preferredLanguages.first ?? "en"
        return Locale(identifier: "en").localizedString(forIdentifier: code) ?? code
    }
}
