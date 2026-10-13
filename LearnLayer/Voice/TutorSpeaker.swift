//
//  TutorSpeaker.swift
//  LearnLayer
//

import AVFoundation
import Foundation
import NaturalLanguage

/// Plays one utterance and reports how far through it we are, so the marks
/// can appear with the words. Mute silences ElevenLabs without stopping the
/// clock; the Mac voice pauses, because its synthesizer has no live volume.
@MainActor
final class TutorSpeaker {
    private let relay = SpeechProgressRelay()
    private var player: AVAudioPlayer?
    private var synthesizer: AVSpeechSynthesizer?
    private var poll: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var wait: CheckedContinuation<Void, Never>?
    private(set) var isPlaying = false

    func play(
        mp3 data: Data, muted: Bool,
        onFraction: @escaping (_ fraction: Double, _ duration: Double) -> Void,
        onLevel: @escaping (Double) -> Void = { _ in }
    ) async throws {
        stop()
        let player = try AVAudioPlayer(data: data)
        player.volume = muted ? 0 : 1
        player.isMeteringEnabled = true
        player.prepareToPlay()
        self.player = player
        guard player.play() else {
            self.player = nil
            throw ElevenLabsClient.Failure.emptyAudio
        }
        isPlaying = true
        let duration = player.duration
        onFraction(0, duration)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            wait = continuation
            poll = Task { [weak self] in
                while let self, !Task.isCancelled, self.player?.isPlaying == true {
                    let length = self.player?.duration ?? 0
                    let current = self.player?.currentTime ?? 0
                    if length > 0 { onFraction(min(1, current / length), length) }
                    self.player?.updateMeters()
                    let decibels = Double(self.player?.averagePower(forChannel: 0) ?? -160)
                    onLevel(AudioLevel.fromDecibels(decibels))
                    try? await Task.sleep(for: .milliseconds(50))
                }
                guard !Task.isCancelled else { return }
                self?.resumeWait()
            }
            armTimeout(max(8, duration + 2))
        }
        finishWait()
        onFraction(1, duration)
    }

    func speakLocally(
        _ text: String,
        onFraction: @escaping (_ fraction: Double, _ duration: Double) -> Void,
        onLevel: @escaping (Double) -> Void = { _ in },
        onRange: @escaping (NSRange) -> Void = { _ in }
    ) async {
        let spoken = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spoken.isEmpty else { return }
        stop()
        let synthesizer = AVSpeechSynthesizer()
        self.synthesizer = synthesizer
        relay.reset()
        relay.onFraction = { fraction in onFraction(fraction, 0) }
        relay.onLevel = onLevel
        relay.onRange = onRange
        isPlaying = true
        let utterance = AVSpeechUtterance(string: spoken)
        utterance.voice = Self.voice(for: spoken)
        onFraction(0, 0)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            wait = continuation
            relay.onFinish = { [weak self] in
                Task { @MainActor in self?.resumeWait() }
            }
            synthesizer.delegate = relay
            synthesizer.speak(utterance)
            armTimeout(max(8, Double(spoken.count) / 12))
        }
        finishWait()
        onFraction(1, 0)
    }

    func setMuted(_ muted: Bool) {
        player?.volume = muted ? 0 : 1
        guard let synthesizer else { return }
        if muted {
            synthesizer.pauseSpeaking(at: .immediate)
        } else if synthesizer.isPaused {
            synthesizer.continueSpeaking()
        }
    }

    func stop() {
        poll?.cancel()
        poll = nil
        timeout?.cancel()
        timeout = nil
        player?.stop()
        player = nil
        synthesizer?.stopSpeaking(at: .immediate)
        synthesizer = nil
        isPlaying = false
        relay.finish()
        resumeWait()
    }

    private func armTimeout(_ seconds: Double) {
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    private func finishWait() {
        timeout?.cancel()
        timeout = nil
        poll?.cancel()
        poll = nil
        isPlaying = false
    }

    private func resumeWait() {
        wait?.resume()
        wait = nil
    }

    /// A voice for the language of the sentence, or the Mac's current voice.
    static func voice(for text: String) -> AVSpeechSynthesisVoice? {
        if let code = NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue,
           let voice = AVSpeechSynthesisVoice(language: code) {
            return voice
        }
        return AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
    }
}

/// Delegate callbacks are not on the main actor. The closures hop back.
nonisolated final class SpeechProgressRelay: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    var onFraction: (Double) -> Void = { _ in }
    var onLevel: (Double) -> Void = { _ in }
    var onRange: (NSRange) -> Void = { _ in }
    var onFinish: () -> Void = {}
    private let lock = NSLock()
    private var didFinish = false

    func reset() {
        lock.lock()
        didFinish = false
        lock.unlock()
    }

    func finish() {
        lock.lock()
        let first = !didFinish
        didFinish = true
        lock.unlock()
        if first { onFinish() }
    }

    func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance
    ) {
        let total = utterance.speechString.utf16.count
        guard total > 0 else { return }
        let end = min(total, characterRange.location + characterRange.length)
        onFraction(Double(end) / Double(total))
        onRange(characterRange)
        let string = utterance.speechString as NSString
        guard characterRange.location != NSNotFound, NSMaxRange(characterRange) <= string.length else { return }
        onLevel(AudioLevel.speechEnergy(string.substring(with: characterRange)))
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finish()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finish()
    }
}
