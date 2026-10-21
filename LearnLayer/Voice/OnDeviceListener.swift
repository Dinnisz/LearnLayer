//
//  OnDeviceListener.swift
//  LearnLayer
//

import AVFoundation
import Foundation
import Speech

enum VoiceTutorFailure: LocalizedError {
    case microphoneDenied
    case speechDenied
    case unsupportedLanguage
    case noMicrophone
    case emptyTranscript

    var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            String(localized: "LearnLayer needs the microphone. Allow it in System Settings › Privacy & Security › Microphone.")
        case .speechDenied:
            String(localized: "LearnLayer needs speech recognition. Allow it in System Settings › Privacy & Security › Speech Recognition.")
        case .unsupportedLanguage:
            String(localized: "Speech recognition isn’t available for your language on this Mac.")
        case .noMicrophone:
            String(localized: "No microphone was found.")
        case .emptyTranscript:
            String(localized: "I didn’t catch that. Try again.")
        }
    }
}

/// On-device speech to text. The locale follows the system languages, including
/// a country Apple only supports under another region of the same language.
@MainActor
final class OnDeviceListener {
    private var sessionID = 0
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var tapInstalled = false
    private var latest = ""
    private var finishWait: CheckedContinuation<Void, Never>?
    private var levelHandler: (Double) -> Void = { _ in }

    /// Invalidates a start that is still asking for permission.
    func invalidate() {
        sessionID += 1
    }

    func start(
        localeIdentifier: String? = nil,
        onPartial: @escaping (String) -> Void,
        onLevel: @escaping (Double) -> Void = { _ in }
    ) async throws {
        sessionID += 1
        let id = sessionID
        latest = ""
        let speech = await Self.speechAuthorization()
        guard id == sessionID else { return }
        guard speech == .authorized else { throw VoiceTutorFailure.speechDenied }
        guard await Self.microphoneAllowed() else { throw VoiceTutorFailure.microphoneDenied }
        guard id == sessionID else { return }
        let preferred = localeIdentifier.map { [$0] } ?? SpeechLocaleMatch.systemPreferred()
        let recognizer = try Self.recognizer(preferred: preferred)
        guard id == sessionID else { return }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        self.request = request

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            self.request = nil
            throw VoiceTutorFailure.noMicrophone
        }
        levelHandler = onLevel
        let session = id
        let forwarder = SpeechBufferForwarder(request) { [weak self] level in
            Task { @MainActor in
                guard let self, session == self.sessionID else { return }
                self.levelHandler(level)
            }
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            forwarder.append(buffer)
        }
        tapInstalled = true
        self.engine = engine
        engine.prepare()
        do {
            try engine.start()
        } catch {
            tearDownEngine()
            throw VoiceTutorFailure.noMicrophone
        }
        guard id == sessionID else {
            tearDownEngine()
            return
        }
        task = recognizer.recognitionTask(with: request) { [weak self] result, _ in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            Task { @MainActor in
                guard let self, id == self.sessionID else { return }
                if let text, !text.isEmpty {
                    self.latest = text
                    onPartial(text)
                }
                if isFinal { self.resumeFinish() }
            }
        }
    }

    /// Ends the utterance and returns the best transcript, including a late final result.
    func stop() async -> String {
        sessionID += 1
        let hadAudio = engine != nil || task != nil
        request?.endAudio()
        tearDownEngine()
        guard hadAudio else {
            task?.cancel()
            task = nil
            request = nil
            return latest
        }
        await waitForFinal()
        task?.cancel()
        task = nil
        request = nil
        return latest
    }

    private func tearDownEngine() {
        if tapInstalled, let engine {
            engine.inputNode.removeTap(onBus: 0)
        }
        tapInstalled = false
        engine?.stop()
        engine = nil
    }

    private func waitForFinal() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            finishWait = continuation
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1200))
                self.resumeFinish()
            }
        }
    }

    private func resumeFinish() {
        finishWait?.resume()
        finishWait = nil
    }

    private static func speechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        let current = SFSpeechRecognizer.authorizationStatus()
        guard current == .notDetermined else { return current }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    private static func microphoneAllowed() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    /// The first on-device locale among the student's languages.
    static func recognizer(
        preferred: [String] = SpeechLocaleMatch.systemPreferred(),
        supported: [String] = SFSpeechRecognizer.supportedLocales().map(\.identifier)
    ) throws -> SFSpeechRecognizer {
        for identifier in SpeechLocaleMatch.ranked(preferred: preferred, supported: supported) {
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier)),
                  recognizer.supportsOnDeviceRecognition
            else { continue }
            return recognizer
        }
        throw VoiceTutorFailure.unsupportedLanguage
    }
}

/// The audio tap is not on the main actor. `append` is safe from that thread.
nonisolated final class SpeechBufferForwarder: @unchecked Sendable {
    private let request: SFSpeechAudioBufferRecognitionRequest
    private let onLevel: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var lastLevelAt = 0.0

    init(_ request: SFSpeechAudioBufferRecognitionRequest, onLevel: @escaping @Sendable (Double) -> Void) {
        self.request = request
        self.onLevel = onLevel
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request.append(buffer)
        let level = AudioLevel.normalized(rms: Self.rms(buffer))
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        let due = now - lastLevelAt >= 0.05
        if due { lastLevelAt = now }
        lock.unlock()
        if due { onLevel(level) }
    }

    private static func rms(_ buffer: AVAudioPCMBuffer) -> Double {
        guard let channel = buffer.floatChannelData?.pointee else { return 0 }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return 0 }
        var sum = 0.0
        for index in 0..<count {
            let sample = Double(channel[index])
            guard sample.isFinite else { continue }
            sum += sample * sample
        }
        return (sum / Double(count)).squareRoot()
    }
}
