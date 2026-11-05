//
//  AppPreferences.swift
//  LearnLayer
//

import Foundation

/// The switches in Settings › General and Permissions. Every one defaults to
/// on, so a fresh install behaves exactly like before Settings existed. The one
/// exception is the premium voice, which costs money per explanation and is opt-in.
struct AppPreferences {
    static let anywhereKey = "anywhereEnabled"
    static let voiceKey = "voiceEnabled"
    static let premiumVoiceKey = "premiumVoiceEnabled"
    static let mascotKey = "mascotEnabled"
    static let languageKey = TutorLanguage.settingKey
    private static let systemLanguagesKey = "AppleLanguages"

    /// What Language offers. Empty follows the Mac.
    enum Language: String, CaseIterable, Identifiable {
        case system = ""
        case english = "en"
        case portuguese = "pt-PT"
        var id: String { rawValue }
    }

    static let standard = AppPreferences(defaults: .standard)

    let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var anywhereEnabled: Bool {
        get { defaults.object(forKey: Self.anywhereKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.anywhereKey) }
    }

    var voiceEnabled: Bool {
        get { defaults.object(forKey: Self.voiceKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.voiceKey) }
    }

    /// On unless the student turns it off: in Portuguese (Portugal) the tutor speaks with the ElevenLabs
    /// pt-PT voice (about $0.024 an explanation); in English Kokoro reads aloud on the Mac, for free.
    var premiumVoiceEnabled: Bool {
        get { defaults.object(forKey: Self.premiumVoiceKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.premiumVoiceKey) }
    }

    var mascotEnabled: Bool {
        get { defaults.object(forKey: Self.mascotKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.mascotKey) }
    }

    var language: Language {
        get { Language(rawValue: defaults.string(forKey: Self.languageKey) ?? "") ?? .system }
        nonmutating set {
            defaults.set(newValue.rawValue, forKey: Self.languageKey)
            // macOS reads this at launch, so the change shows after a restart.
            if newValue == .system {
                defaults.removeObject(forKey: Self.systemLanguagesKey)
            } else {
                defaults.set([newValue.rawValue], forKey: Self.systemLanguagesKey)
            }
        }
    }
}
