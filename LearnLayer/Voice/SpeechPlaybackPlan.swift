//
//  SpeechPlaybackPlan.swift
//  LearnLayer
//

import Foundation

/// ElevenLabs when a key and a voice id are saved and the last attempt worked.
/// Otherwise the Mac speaks. The choice is made before any request.
enum SpeechEngine: Equatable {
    case elevenLabs
    case system
}

enum SpeechPlaybackPlan {
    static func engine(hasAPIKey: Bool, voiceID: String, attemptFailed: Bool) -> SpeechEngine {
        let voice = voiceID.trimmingCharacters(in: .whitespacesAndNewlines)
        if attemptFailed || !hasAPIKey || voice.isEmpty { return .system }
        return .elevenLabs
    }
}

/// List price for `eleven_multilingual_v2`, in US dollars per 1 000 characters
/// (ElevenLabs API pricing, October 2026). The audio response has no dollar
/// field, so the ledger stores this estimate. The text actually sent is what
/// is counted: Unicode scalars, including spaces and combining marks.
enum ElevenLabsPrice {
    static let modelID = "eleven_multilingual_v2"
    /// The multilingual model rejects a longer request.
    static let maxCharacters = 10_000
    static let dollarsPerThousandCharacters = 0.08

    static func billedText(_ text: String) -> String {
        String(text.prefix(maxCharacters))
    }

    static func characters(in text: String) -> Int {
        billedText(text).unicodeScalars.count
    }

    static func estimateDollars(for text: String) -> Double {
        Double(characters(in: text)) * dollarsPerThousandCharacters / 1_000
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
