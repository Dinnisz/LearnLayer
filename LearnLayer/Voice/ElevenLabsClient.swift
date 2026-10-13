//
//  ElevenLabsClient.swift
//  LearnLayer
//

import Foundation

/// ElevenLabs text-to-speech. The key is passed in; it is never stored here.
struct ElevenLabsClient: Sendable {
    var session: URLSession = .shared

    enum Failure: Error {
        case missingCredentials
        case badURL
        case http(Int)
        case emptyAudio
    }

    /// MP3 bytes for `text`, plus character times when the timestamps endpoint sends them.
    func synthesize(text: String, voiceID: String, apiKey: String) async throws -> TimestampedSpeech {
        let voice = voiceID.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !voice.isEmpty, !key.isEmpty else { throw Failure.missingCredentials }
        let spoken = ElevenLabsPrice.billedText(text)
        guard !spoken.isEmpty else { throw Failure.emptyAudio }
        guard var components = URLComponents(string: "https://api.elevenlabs.io/v1/text-to-speech/\(voice)/with-timestamps") else {
            throw Failure.badURL
        }
        components.queryItems = [URLQueryItem(name: "output_format", value: "mp3_44100_128")]
        guard let url = components.url else { throw Failure.badURL }
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "text": spoken,
            "model_id": ElevenLabsPrice.modelID,
        ])
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            #if DEBUG
            print("ElevenLabs voice failed (\(status)).")
            #endif
            throw Failure.http(status)
        }
        if let timed = SpeechSync.decodeTimestamps(data, spoken: spoken) {
            return TimestampedSpeech(audio: timed.audio, alignment: timed.alignment)
        }
        // An older response is the MP3 itself. The marks then follow character position.
        guard !data.isEmpty, (data.first ?? 0) != UInt8(ascii: "{") else { throw Failure.emptyAudio }
        return TimestampedSpeech(audio: data, alignment: nil)
    }
}

/// Audio from ElevenLabs, and the character clock when the timestamps endpoint provided one.
struct TimestampedSpeech: Equatable, Sendable {
    var audio: Data
    var alignment: SpeechAlignment?
}
