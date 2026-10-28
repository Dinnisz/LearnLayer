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
    /// Longer clips stay in memory for this launch only: the file holds every clip as text and is
    /// read and rewritten whole.
    static let diskLimit = 100_000
    private static let memoryLimit = 24

    static func key(text: String, voice: String) -> String {
        DiskCache<Data>.key(for: voiceVersion, voice, text)
    }

    static func cached(text: String, voice: String) -> Data? {
        let key = key(text: text, voice: voice)
        if let held = recent[key] { return held }
        return DiskCache<Data>.speechAudio.cachedScript(for: key)
    }

    static func store(_ audio: Data, text: String, voice: String) {
        let key = key(text: text, voice: voice)
        if recent.count >= memoryLimit, recent[key] == nil, let oldest = recentOrder.first {
            recent[oldest] = nil
            recentOrder.removeFirst()
        }
        if recent[key] == nil { recentOrder.append(key) }
        recent[key] = audio
        if audio.count <= diskLimit { DiskCache<Data>.speechAudio.store(audio, for: key) }
    }

    /// The clip for `text`: the saved one, or one already being bought, or `fetch` (once). `fresh` is
    /// true only for the caller whose `fetch` ran, so only that one pays and publishes.
    static func audio(
        text: String, voice: String, fetch: @escaping () async throws -> SpeechSynthesis
    ) async throws -> (synthesis: SpeechSynthesis, fresh: Bool) {
        if let saved = cached(text: text, voice: voice) { return (SpeechSynthesis(audio: saved, alignment: nil), false) }
        let key = key(text: text, voice: voice)
        if let running = pending[key] { return (try await running.value, false) }
        let running = Task { try await fetch() }
        pending[key] = running
        defer { pending[key] = nil }
        // The one who asked first still stops the purchase when they stop listening.
        let synthesis = try await withTaskCancellationHandler { try await running.value } onCancel: { running.cancel() }
        store(synthesis.audio, text: text, voice: voice)
        return (synthesis, true)
    }

    private static var recent: [String: Data] = [:]
    private static var recentOrder: [String] = []
    private static var pending: [String: Task<SpeechSynthesis, Error>] = [:]

    #if DEBUG
    static func resetForTesting() {
        recent = [:]
        recentOrder = []
        pending = [:]
        DiskCache<Data>.speechAudio.resetForTesting()
    }
    #endif
}
