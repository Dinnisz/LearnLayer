//
//  SpeechPlaybackPlan.swift
//  LearnLayer
//

import Foundation

/// OpenRouter speech when that key is saved and the last attempt worked.
/// Otherwise the Mac speaks. The voice id has a public default, so a blank
/// Settings field still uses the paid voice. The choice is made before any request.
enum SpeechEngine: Equatable {
    case openRouter
    case system
}

enum SpeechPlaybackPlan {
    /// `premiumVoice` is the student's opt-in (`AppPreferences.premiumVoiceEnabled`).
    /// Without it the Mac speaks, whatever key is saved, and nothing is billed.
    static func engine(hasAPIKey: Bool, attemptFailed: Bool, premiumVoice: Bool = true) -> SpeechEngine {
        if attemptFailed || !hasAPIKey || !premiumVoice { return .system }
        return .openRouter
    }
}

/// Which ElevenLabs voice OpenRouter should use for this locale.
/// `language_code` is only a language (`pt`), so the accent comes from the voice.
/// Portugal and Brazil therefore get different library voices. Every other locale
/// keeps the configured voice, which defaults to `river`. A voice the student
/// typed in Settings is kept for every locale.
enum SpeechVoicePlan {
    /// ElevenLabs library voice "Joana": European Portuguese, warm and steady.
    /// OpenRouter takes a library voice id in `voice`.
    static let europeanPortugueseVoice = "nJ5NFqyKb8kn9JBPmo6i"
    /// ElevenLabs library voice "Amanda Kelly": Brazilian Portuguese, neutral accent.
    static let brazilianPortugueseVoice = "oi8rgjIfLgJRsQ6rbZh3"

    struct Selection: Equatable, Sendable {
        var model: String
        var voice: String
        /// Sent only when the model accepts it. Nil on v4 and v4 Turbo.
        var languageCode: String?
    }

    static func selection(locale: String, storedVoice: String, model: String) -> Selection {
        let stored = storedVoice.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = SpeechPrice.modelID(model)
        let custom = !stored.isEmpty && stored != AISettings.defaultSpeechVoiceID
        let parts = SpeechLocaleMatch.parts(locale)
        // A bare "pt" is European: the app's Portuguese is pt-PT, and ElevenLabs has no regional language code.
        if !custom, parts.language == "pt", parts.region == "PT" || parts.region == nil {
            return Selection(model: SpeechPrice.flashModel, voice: europeanPortugueseVoice, languageCode: "pt")
        }
        if !custom, parts.language == "pt", parts.region == "BR" {
            return Selection(model: SpeechPrice.flashModel, voice: brazilianPortugueseVoice, languageCode: "pt")
        }
        let voice = stored.isEmpty ? AISettings.defaultSpeechVoiceID : stored
        return Selection(
            model: model,
            voice: voice,
            languageCode: OpenRouterSpeechRequest.languageCode(for: locale, model: model)
        )
    }
}

/// An installed system voice. The Mac fallback uses this so `pt-PT` is Joana
/// when she is installed, and `pt-BR` is never a Portugal voice.
struct SystemVoiceChoice: Equatable, Sendable {
    var name: String
    var language: String
    var identifier: String
}

enum SystemVoicePlan {
    static func pick(locale: String, available: [SystemVoiceChoice]) -> SystemVoiceChoice? {
        let want = SpeechLocaleMatch.parts(locale)
        guard !want.language.isEmpty else { return nil }
        let sameLanguage = available.filter { SpeechLocaleMatch.parts($0.language).language == want.language }
        let regional = sameLanguage.filter { SpeechLocaleMatch.parts($0.language).region == want.region }
        let pool = regional.isEmpty ? sameLanguage : regional
        if want.language == "pt", want.region == "PT" {
            if let joana = pool.first(where: { $0.name.compare("Joana", options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
                return joana
            }
            return pool.first { SpeechLocaleMatch.parts($0.language).region == "PT" }
        }
        if want.language == "pt", want.region == "BR" {
            return pool.first { SpeechLocaleMatch.parts($0.language).region == "BR" }
        }
        return pool.first
    }
}

/// Dollars per character for ElevenLabs voices on OpenRouter. The audio
/// response has no price, so the ledger stores this estimate. A models-API
/// catalog overrides the table when one has been read. The text actually sent
/// is what is counted: Unicode scalars, including spaces and combining marks.
enum SpeechPrice {
    /// Low latency. Half the full character rate.
    static let defaultModel = "elevenlabs/eleven-v4-turbo"
    /// Cheaper and still half rate. Settings can store this id.
    static let flashModel = "elevenlabs/eleven-flash-v2.5"
    /// Full list rate: v4, v3, Multilingual v2. Forty dollars per million characters.
    static let fullDollarsPerCharacter = 40.0 / 1_000_000
    /// Turbo, Flash, and the conversational models. Twenty dollars per million.
    static let halfDollarsPerCharacter = 20.0 / 1_000_000

    private static var loadedRates: [String: Double] = [:]
    /// Set once a models-API read has been started, so a later utterance does not wait on it.
    static var didAttemptRefresh = false

    /// An ElevenLabs model id: a speech call, billed per character, not a text call.
    static func isSpeechModel(_ model: String) -> Bool {
        model.lowercased().hasPrefix("elevenlabs/")
    }

    static func modelID(_ stored: String) -> String {
        let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? defaultModel : trimmed
    }

    /// What that model will accept. A longer string is cut before it is sent.
    static func maxCharacters(model: String) -> Int {
        let id = model.lowercased()
        if id.contains("flash-v2.5") || id.contains("turbo-v2.5") { return 40_000 }
        if id.contains("flash-v2") || id.contains("turbo-v2") { return 30_000 }
        if id.contains("v3") { return 5_000 }
        return 10_000
    }

    static func billedText(_ text: String, model: String = defaultModel) -> String {
        let scalars = text.unicodeScalars.prefix(maxCharacters(model: model))
        return String(String.UnicodeScalarView(scalars))
    }

    static func characters(in text: String, model: String = defaultModel) -> Int {
        billedText(text, model: model).unicodeScalars.count
    }

    /// `catalog` is dollars per character, keyed by model id. Nil uses a catalog
    /// read from the models API when one is already in memory, then this table.
    static func estimateDollars(for text: String, model: String = defaultModel, catalog: [String: Double]? = nil) -> Double {
        let id = modelID(model)
        let rate = catalog?[id] ?? cachedRate(id) ?? dollarsPerCharacter(model: id)
        return Double(characters(in: text, model: id)) * rate
    }

    /// Rates from `GET /api/v1/models`. `pricing.prompt` or `pricing.character`
    /// is dollars per character, or dollars per million when the number is at least 1.
    /// Per-second models, which publish only `pricing.completion`, are skipped.
    static func rates(in modelsJSON: Data) -> [String: Double] {
        guard let object = try? JSONSerialization.jsonObject(with: modelsJSON) as? [String: Any],
              let rows = object["data"] as? [[String: Any]] else { return [:] }
        var rates: [String: Double] = [:]
        for row in rows {
            guard let id = row["id"] as? String, !id.isEmpty,
                  let pricing = row["pricing"] as? [String: Any] else { continue }
            guard let value = number(pricing["character"] ?? pricing["prompt"]), value > 0, value.isFinite else { continue }
            rates[id] = value >= 1 ? value / 1_000_000 : value
        }
        return rates
    }

    /// Stores rates read from the models API. Empty leaves the fallback table.
    static func store(catalog: [String: Double]) {
        guard !catalog.isEmpty else { return }
        loadedRates = catalog
    }

    /// Fallback when the models API has not been read. Turbo and Flash are half
    /// of the full v4 rate. The temporary list-price discount is not stored here.
    static func dollarsPerCharacter(model: String) -> Double {
        halfRate(model) ? halfDollarsPerCharacter : fullDollarsPerCharacter
    }

    private static func halfRate(_ model: String) -> Bool {
        let id = model.lowercased()
        let names = [
            "eleven-v4-turbo",
            "eleven-flash-v2.5",
            "eleven-flash-v2",
            "eleven-turbo-v2.5",
            "eleven-turbo-v2",
            "eleven-v3-conversational",
        ]
        return names.contains { id.contains($0) }
    }

    private static func cachedRate(_ model: String) -> Double? {
        loadedRates[model]
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? Double { return number }
        if let number = value as? Int { return Double(number) }
        if let text = value as? String { return Double(text) }
        if let number = value as? NSNumber { return number.doubleValue }
        return nil
    }
}

/// The Speech locale for the student's languages. Exact identifier first
/// (`pt-PT` and `pt_PT` are the same), then the same language in another
/// country, so a region Apple does not list still matches. A language that
/// is not supported is skipped. Nothing is chosen when none of the preferred
/// languages are supported: the caller says so, instead of speaking English.
enum SpeechLocaleMatch {
    struct Parts: Equatable {
        var language: String
        var script: String?
        var region: String?
        var canonical: String
    }

    static func parts(_ identifier: String) -> Parts {
        let pieces = identifier.replacingOccurrences(of: "_", with: "-").split(separator: "-").map(String.init)
        let language = pieces.first?.lowercased() ?? ""
        var script: String?
        var region: String?
        if pieces.count >= 2 {
            let second = pieces[1]
            if second.count == 4 {
                script = second.lowercased()
                if pieces.count >= 3, pieces[2].count == 2 { region = pieces[2].uppercased() }
            } else if second.count == 2 {
                region = second.uppercased()
            }
        }
        var canonical = language
        if let script { canonical += "-" + script }
        if let region { canonical += "-" + region }
        return Parts(language: language, script: script, region: region, canonical: canonical)
    }

    /// Supported identifiers, best first, for the first preferred language that
    /// has any match. Later preferred languages are used only when an earlier
    /// one is missing entirely.
    static func ranked(preferred: [String], supported: [String]) -> [String] {
        let available = supported.map { (original: $0, parts: parts($0)) }
        for preference in preferred {
            let want = parts(preference)
            guard !want.language.isEmpty else { continue }
            let sameLanguage = available.filter { $0.parts.language == want.language }
            guard !sameLanguage.isEmpty else { continue }
            var ordered: [String] = []
            func add(_ identifier: String) {
                if !ordered.contains(identifier) { ordered.append(identifier) }
            }
            for item in sameLanguage where item.parts.canonical == want.canonical { add(item.original) }
            if let script = want.script, let region = want.region {
                for item in sameLanguage where item.parts.script == script && item.parts.region == region { add(item.original) }
            }
            if let script = want.script {
                for item in sameLanguage where item.parts.script == script { add(item.original) }
            }
            if let region = want.region {
                for item in sameLanguage where item.parts.region == region { add(item.original) }
            }
            for item in sameLanguage { add(item.original) }
            return ordered
        }
        return []
    }

    /// The languages macOS reports, then the current locale, without duplicates.
    static func systemPreferred(languages: [String] = Locale.preferredLanguages, currentIdentifier: String = Locale.current.identifier) -> [String] {
        var seen: Set<String> = []
        return (languages + [currentIdentifier]).filter { identifier in
            let key = parts(identifier).canonical
            guard !key.isEmpty else { return false }
            return seen.insert(key).inserted
        }
    }
}

/// The student's regional variety: `pt-PT` rather than `pt-BR`, `en-GB` rather
/// than `en-US`. The voice prompt is given the identifier, and the Mac voice
/// is chosen from the same tag.
enum VoiceLocale {
    /// `detectedLanguage` is a language code such as `pt`, or nil when the text
    /// has none. The region comes from the first preferred locale of that language.
    /// With nothing detected, the first preferred locale is used whole.
    static func identifier(detectedLanguage: String?, preferred: [String]) -> String {
        let detected = detectedLanguage.map { SpeechLocaleMatch.parts($0).language }?.nilIfEmpty
        let ranked = preferred.map { SpeechLocaleMatch.parts($0) }.filter { !$0.language.isEmpty }
        if let detected {
            if let match = ranked.first(where: { $0.language == detected }) {
                return tag(match)
            }
            return detected
        }
        if let first = ranked.first { return tag(first) }
        return "en"
    }

    /// The name and the identifier, so the model cannot drop the country.
    static func promptLanguage(identifier: String) -> String {
        let shown = tag(SpeechLocaleMatch.parts(identifier))
        let name = Locale(identifier: "en").localizedString(forIdentifier: shown) ?? shown
        return "\(name) [\(shown)]"
    }

    /// An installed voice whose language and region match `preferred`.
    static func speechCode(detectedLanguage: String?, preferred: [String], available: [String]) -> String? {
        let want = identifier(detectedLanguage: detectedLanguage, preferred: preferred)
        return SpeechLocaleMatch.ranked(preferred: [want], supported: available).first
    }

    private static func tag(_ parts: SpeechLocaleMatch.Parts) -> String {
        if parts.region != nil || parts.script != nil { return parts.canonical }
        return parts.language.isEmpty ? "en" : parts.language
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
