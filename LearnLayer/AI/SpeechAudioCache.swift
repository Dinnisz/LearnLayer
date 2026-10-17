//
//  SpeechAudioCache.swift
//  LearnLayer
//

import Foundation

extension DiskCache where Value == Data {
    static let speechAudio = DiskCache(fileName: "speech-audio.json", maxEntries: 80)
}

/// Saved TTS clips so the same card text is not synthesized twice.
enum SpeechAudioCache {
    static let voiceVersion = "1"

    static func key(text: String, voice: String) -> String {
        DiskCache<Data>.key(for: voiceVersion, voice, text)
    }

    static func cached(text: String, voice: String) -> Data? {
        DiskCache<Data>.speechAudio.cachedScript(for: key(text: text, voice: voice))
    }

    static func store(_ audio: Data, text: String, voice: String) {
        DiskCache<Data>.speechAudio.store(audio, for: key(text: text, voice: voice))
    }
}
