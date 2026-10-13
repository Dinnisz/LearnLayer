//
//  OpenRouterSpeech.swift
//  LearnLayer
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// ElevenLabs through OpenRouter. The key is the OpenRouter key, passed in
/// and never stored here. The response is raw audio, with no character times.
struct OpenRouterSpeech: Sendable {
    var session: URLSession = .shared
    static let endpoint = URL(string: "https://openrouter.ai/api/v1/audio/speech")!

    enum Failure: Error {
        case missingCredentials
        case http(Int)
        case emptyAudio
    }

    /// MP3 bytes. PCM is a valid request format, and AVAudioPlayer needs a
    /// container, so playback asks for MP3.
    func synthesize(
        text: String,
        model: String,
        voiceID: String,
        apiKey: String,
        languageCode: String?
    ) async throws -> Data {
        let voice = voiceID.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = SpeechPrice.modelID(model)
        guard !voice.isEmpty, !key.isEmpty else { throw Failure.missingCredentials }
        let spoken = SpeechPrice.billedText(text, model: model)
        guard !spoken.isEmpty else { throw Failure.emptyAudio }
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 45)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("LearnLayer", forHTTPHeaderField: "X-Title")
        let body = OpenRouterSpeechRequest.json(
            model: model,
            input: spoken,
            voice: voice,
            responseFormat: "mp3",
            languageCode: languageCode,
            voiceSettings: nil
        )
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard let audio = OpenRouterSpeechRequest.audio(from: data, status: status) else {
            #if DEBUG
            print("OpenRouter voice failed (\(status)).")
            #endif
            if !(200..<300).contains(status) { throw Failure.http(status) }
            throw Failure.emptyAudio
        }
        return audio
    }
}

extension SpeechPrice {
    /// One attempt per launch. Unit tests never call the network. A failure
    /// leaves the fallback table in place.
    static func refresh() async {
        if isRunningUnitTests || didAttemptRefresh { return }
        didAttemptRefresh = true
        guard var components = URLComponents(string: "https://openrouter.ai/api/v1/models") else { return }
        components.queryItems = [URLQueryItem(name: "output_modalities", value: "speech")]
        guard let url = components.url else { return }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("LearnLayer", forHTTPHeaderField: "X-Title")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else { return }
        store(catalog: rates(in: data))
    }

    private static var isRunningUnitTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        if environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil {
            return true
        }
        return ProcessInfo.processInfo.arguments.contains { $0.contains(".xctest") }
    }
}

/// The speech body, built without a request so tests can read it.
enum OpenRouterSpeechRequest {
    struct VoiceSettings: Equatable, Sendable {
        var stability: Double?
        var similarityBoost: Double?
        var style: Double?
        var useSpeakerBoost: Bool?
        var speed: Double?
    }

    /// `language_code` and `voice_settings` sit under `provider.options.elevenlabs`.
    /// v4 and v4 Turbo reject `speed`, so that field is left out for them.
    static func json(
        model: String,
        input: String,
        voice: String,
        responseFormat: String,
        languageCode: String?,
        voiceSettings: VoiceSettings?
    ) -> [String: Any] {
        var body: [String: Any] = [
            "model": model,
            "input": input,
            "voice": voice,
            "response_format": responseFormat,
        ]
        var eleven: [String: Any] = [:]
        let language = languageCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !language.isEmpty { eleven["language_code"] = language }
        if let settings = voiceSettingsJSON(voiceSettings, model: model) {
            eleven["voice_settings"] = settings
        }
        if !eleven.isEmpty {
            body["provider"] = ["options": ["elevenlabs": eleven]]
        }
        return body
    }

    /// Audio when the status is success and the body is not a JSON error.
    static func audio(from data: Data, status: Int) -> Data? {
        guard (200..<300).contains(status), !data.isEmpty else { return nil }
        if data.first == UInt8(ascii: "{") { return nil }
        return data
    }

    private static func voiceSettingsJSON(_ settings: VoiceSettings?, model: String) -> [String: Any]? {
        guard let settings else { return nil }
        var payload: [String: Any] = [:]
        if let stability = settings.stability { payload["stability"] = stability }
        if let similarity = settings.similarityBoost { payload["similarity_boost"] = similarity }
        if let style = settings.style { payload["style"] = style }
        if let boost = settings.useSpeakerBoost { payload["use_speaker_boost"] = boost }
        let rejectsSpeed = model.lowercased().contains("eleven-v4")
        if let speed = settings.speed, !rejectsSpeed { payload["speed"] = speed }
        return payload.isEmpty ? nil : payload
    }
}
