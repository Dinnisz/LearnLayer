//
//  OpenRouterSpeech.swift
//  LearnLayer
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// MP3 bytes, plus character times when the body is the timestamps JSON.
struct SpeechSynthesis: Sendable, Equatable {
    var audio: Data
    var alignment: SpeechAlignment?
}

/// ElevenLabs through OpenRouter. The key is the OpenRouter key, passed in
/// and never stored here. A raw audio body has no character times. A JSON body
/// with `audio_base64` and `alignment` does, and those times are kept.
struct OpenRouterSpeech: Sendable {
    var session: URLSession = .shared
    static let endpoint = URL(string: "https://openrouter.ai/api/v1/audio/speech")!

    enum Failure: Error, CustomStringConvertible {
        case missingCredentials
        case http(Int, String)
        case emptyAudio

        var description: String {
            switch self {
            case .missingCredentials: return "missing credentials"
            case .http(let status, let body): return "http(\(status)) \(body)"
            case .emptyAudio: return "empty audio"
            }
        }
    }

    /// MP3 bytes. PCM is a valid request format, and AVAudioPlayer needs a
    /// container, so playback asks for MP3.
    func synthesize(
        text: String,
        model: String,
        voiceID: String,
        apiKey: String,
        languageCode: String?
    ) async throws -> SpeechSynthesis {
        let voice = voiceID.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = SpeechPrice.modelID(model)
        guard !voice.isEmpty else { throw Failure.missingCredentials }
        let spoken = SpeechPrice.billedText(text, model: model)
        guard !spoken.isEmpty else { throw Failure.emptyAudio }
        var transport = await AIGateway.transport(passedKey: apiKey, purpose: .speech)
        #if DEBUG
        if let forced = OpenRouterClient.transportOverride { transport = forced }
        #endif
        guard !transport.bearer.isEmpty else { throw Failure.missingCredentials }
        APICallLog.note("speech", id: APICallLog.id(for: spoken), detail: "\(model) \(voice)")
        var request = URLRequest(url: transport.url, timeoutInterval: 45)
        request.httpMethod = "POST"
        request.setValue("Bearer \(transport.bearer)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("LearnLayer", forHTTPHeaderField: "X-Title")
        if transport.kind == .backend {
            request.setValue("speech", forHTTPHeaderField: "X-LearnLayer-Purpose")
            if OpenRouterClient.continuesExplanation {
                request.setValue("1", forHTTPHeaderField: "X-LearnLayer-Continuation")
            }
        }
        let body = OpenRouterSpeechRequest.json(
            model: model,
            input: spoken,
            voice: voice,
            responseFormat: "mp3",
            languageCode: languageCode,
            voiceSettings: nil
        )
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        var (data, response) = try await session.data(for: request)
        var status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401, transport.kind == .backend, let token = await AIGateway.forceRefresh() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            (data, response) = try await session.data(for: request)
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        }
        guard let payload = OpenRouterSpeechRequest.payload(from: data, status: status, spoken: spoken) else {
            let message = String(data: data, encoding: .utf8) ?? OpenRouterSpeechRequest.errorText(from: data)
            #if DEBUG
            print("OpenRouter voice failed (\(status)): \(message)")
            #endif
            if !(200..<300).contains(status) { throw Failure.http(status, message) }
            throw Failure.emptyAudio
        }
        return SpeechSynthesis(audio: payload.audio, alignment: payload.alignment)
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
    /// Only Flash v2.5 and Turbo v2.5 accept `language_code`; v4 and v4 Turbo
    /// return HTTP 400 when it is sent. The value is the ISO 639-1 language,
    /// so `pt-PT` becomes `pt`. v4 and v4 Turbo also reject `speed`.
    static func languageCode(for locale: String?, model: String) -> String? {
        let id = model.lowercased()
        guard id.contains("flash-v2.5") || id.contains("turbo-v2.5") else { return nil }
        let trimmed = locale?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let language = SpeechLocaleMatch.parts(trimmed).language
        guard language.count == 2 else { return nil }
        return language
    }

    /// A short message from a JSON error body, for the log when speech is refused.
    static func errorText(from data: Data) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let error = object["error"] as? [String: Any], let message = error["message"] as? String, !message.isEmpty {
                return String(message.prefix(500))
            }
            if let message = object["message"] as? String, !message.isEmpty {
                return String(message.prefix(500))
            }
        }
        let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return String(text.prefix(500))
    }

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
        if let language = Self.languageCode(for: languageCode, model: model) {
            eleven["language_code"] = language
        }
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
        payload(from: data, status: status, spoken: "")?.audio
    }

    /// Raw MP3, or `audio_base64` plus alignment when the body is timestamps JSON.
    static func payload(
        from data: Data, status: Int, spoken: String
    ) -> (audio: Data, alignment: SpeechAlignment?)? {
        guard (200..<300).contains(status), !data.isEmpty else { return nil }
        if data.first == UInt8(ascii: "{") {
            return SpeechSync.decodeTimestamps(data, spoken: spoken)
        }
        return (data, nil)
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
