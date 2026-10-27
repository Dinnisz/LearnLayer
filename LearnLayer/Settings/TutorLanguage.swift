//
//  TutorLanguage.swift
//  LearnLayer
//

import Foundation

/// The language the tutor explains and speaks in: Settings › Language decides. "Follow the Mac"
/// takes the Mac's first language: English for an English Mac, European Portuguese otherwise.
/// It covers the opener, the voice answer, the step readout, a step's expansion, the written
/// explanations and the voice that says them.
nonisolated enum TutorLanguage: String, Sendable, CaseIterable {
    case pt, en

    /// `AppPreferences.languageKey`, read here without the main actor.
    static let settingKey = "appLanguage"

    /// `setting` is the stored Settings value ("", "en", "pt-PT").
    static func resolve(setting: String?, preferred: [String]) -> TutorLanguage {
        switch setting ?? "" {
        case "en": return .en
        case "pt-PT": return .pt
        default:
            let first = (preferred.first ?? "pt-PT").lowercased()
            if first.hasPrefix("en") { return .en }
            return .pt
        }
    }

    static var current: TutorLanguage {
        resolve(setting: UserDefaults.standard.string(forKey: settingKey), preferred: Locale.preferredLanguages)
    }

    /// Speech recognition and the voice.
    var locale: String { self == .pt ? "pt-PT" : "en-US" }

    /// How a prompt names it.
    var promptName: String { self == .pt ? "Portuguese (Portugal)" : "English" }
}
