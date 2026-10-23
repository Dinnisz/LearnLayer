//
//  TutorSpeaker.swift
//  LearnLayer
//

import AVFoundation
import Foundation
import NaturalLanguage

/// Plays one utterance and reports how far through it we are, so the marks
/// can appear with the words. Mute silences the paid voice without stopping the
/// clock; the Mac voice pauses, because its synthesizer has no live volume.
@MainActor
final class TutorSpeaker {
    private let relay = SpeechProgressRelay()
    private var player: AVAudioPlayer?
    private var synthesizer: AVSpeechSynthesizer?
    private var poll: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var wait: CheckedContinuation<Void, Never>?
    private(set) var isPlaying = false {
        didSet { if isPlaying != oldValue { SpeechActivity.shared.setSpeaking(isPlaying, speaker: self) } }
    }
    private var isMuted = false

    func play(
        mp3 data: Data, muted: Bool, spokenLength: Int = 0, decodedDuration: Double = 0,
        onFraction: @escaping @MainActor (_ fraction: Double, _ duration: Double) -> Void,
        onLevel: @escaping @MainActor (Double) -> Void = { _ in }
    ) async throws {
        stop()
        let player = try AVAudioPlayer(data: data)
        player.volume = muted ? 0 : 1
        player.isMeteringEnabled = true
        player.prepareToPlay()
        self.player = player
        guard player.play() else {
            self.player = nil
            throw OpenRouterSpeech.Failure.emptyAudio
        }
        isPlaying = true
        let started = Date()
        let media = SpeechClock.mediaDuration(of: data) ?? 0
        let decoded = decodedDuration > 0.05 ? decodedDuration : await SpeechFileDuration.measure(data).seconds
        let opening = SpeechClock.playbackClock(
            reported: player.duration, media: media, decoded: decoded, elapsed: 0,
            characters: spokenLength, finished: false
        )
        onFraction(opening.fraction, opening.duration)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            wait = continuation
            poll = Task { [weak self] in
                while let self, !Task.isCancelled, self.player?.isPlaying == true {
                    let file = self.player?.duration ?? 0
                    let current = self.player?.currentTime ?? 0
                    let wall = Date().timeIntervalSince(started)
                    let elapsed = max(current, wall)
                    let clock = SpeechClock.playbackClock(
                        reported: file, media: media, decoded: decoded, elapsed: elapsed,
                        characters: spokenLength, finished: false
                    )
                    onFraction(clock.fraction, clock.duration)
                    self.player?.updateMeters()
                    let decibels = Double(self.player?.averagePower(forChannel: 0) ?? -160)
                    let level = AudioLevel.fromDecibels(decibels)
                    SpeechActivity.shared.push(level)
                    onLevel(level)
                    try? await Task.sleep(for: .milliseconds(50))
                }
                guard !Task.isCancelled else { return }
                self?.resumeWait()
            }
            armTimeout(max(8, opening.duration + 2))
        }
        finishWait()
        let elapsed = max(player.currentTime, Date().timeIntervalSince(started))
        let closing = SpeechClock.playbackClock(
            reported: player.duration, media: media, decoded: decoded, elapsed: elapsed,
            characters: spokenLength, finished: true
        )
        onFraction(closing.fraction, closing.duration)
    }

    func speakLocally(
        _ text: String,
        locale: String = "",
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
        // The Mac voice has no sample tap: this level is the vowel estimate, which is what the waveform shows.
        relay.onLevel = { level in
            onLevel(level)
            Task { @MainActor in SpeechActivity.shared.push(level) }
        }
        relay.onRange = onRange
        isPlaying = true
        let utterance = AVSpeechUtterance(string: spoken)
        utterance.volume = isMuted ? 0 : 1
        utterance.voice = Self.voice(for: spoken, locale: locale)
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
        isMuted = muted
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

    /// A voice for the sentence's language and the student's region, so `pt-PT`
    /// is not read with a `pt-BR` voice. Joana wins among Portugal voices.
    /// Falls back to the Mac's current voice.
    static func voice(for text: String, locale: String = "", preferred: [String] = Locale.preferredLanguages) -> AVSpeechSynthesisVoice? {
        if let choice = systemVoice(for: text, locale: locale, preferred: preferred) {
            if let voice = AVSpeechSynthesisVoice(identifier: choice.identifier) { return voice }
            if let voice = AVSpeechSynthesisVoice(language: choice.language) { return voice }
        }
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        let detected = letters.count >= 8 ? NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue : nil
        if let detected, let voice = AVSpeechSynthesisVoice(language: detected) { return voice }
        return AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
    }

    /// The system voice `-voiceCheck` logs, and the one playback uses.
    static func systemVoice(
        for text: String = "", locale: String, preferred: [String] = Locale.preferredLanguages
    ) -> SystemVoiceChoice? {
        let tag = resolvedLocale(for: text, locale: locale, preferred: preferred)
        let available = AVSpeechSynthesisVoice.speechVoices().map {
            SystemVoiceChoice(name: $0.name, language: $0.language, identifier: $0.identifier)
        }
        return SystemVoicePlan.pick(locale: tag, available: available)
    }

    private static func resolvedLocale(for text: String, locale: String, preferred: [String]) -> String {
        let tag = locale.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tag.isEmpty { return tag }
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        let detected = letters.count >= 8 ? NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue : nil
        return VoiceLocale.identifier(detectedLanguage: detected, preferred: preferred)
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

/// Length of an audio buffer. The longest of the decoded PCM, a precise asset
/// duration, and the MP3 frame walk wins. Quiet samples at the end are counted
/// in `seconds` and also reported as `trailingSilence`; they are not trimmed.
enum SpeechFileDuration {
    struct Measure: Equatable, Sendable {
        var seconds: Double
        var trailingSilence: Double
        /// Where the voice speaks and pauses, from the decoded samples.
        var pauses: SpeechPauses? = nil
    }

    static func measure(_ data: Data) async -> Measure {
        let empty = Measure(seconds: 0, trailingSilence: 0)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("learnlayer-speech-\(UUID().uuidString).mp3")
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            return empty
        }
        defer { try? FileManager.default.removeItem(at: url) }
        let decoded = decodedLength(at: url)
        let asset = await assetLength(at: url)
        let frames = SpeechClock.mediaDuration(of: data) ?? 0
        let seconds = [decoded.seconds, asset, frames].max() ?? 0
        return Measure(seconds: seconds, trailingSilence: decoded.trailingSilence, pauses: decoded.pauses)
    }

    private static func decodedLength(at url: URL) -> Measure {
        let empty = Measure(seconds: 0, trailingSilence: 0)
        guard let file = try? AVAudioFile(forReading: url) else { return empty }
        let rate = file.processingFormat.sampleRate
        guard rate > 0, file.length > 0 else { return empty }
        let seconds = Double(file.length) / rate
        let samples = firstChannel(of: file)
        return Measure(
            seconds: seconds,
            trailingSilence: SpeechClock.trailingSilence(samples, sampleRate: rate),
            pauses: SpeechClock.pauses(samples, sampleRate: rate)
        )
    }

    /// Precise duration. The MP3 header often omits the quiet tail.
    private static func assetLength(at url: URL) async -> Double {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let time = try? await asset.load(.duration) else { return 0 }
        let seconds = time.seconds
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return seconds
    }

    private static func firstChannel(of file: AVAudioFile) -> [Float] {
        guard file.length > 0, file.length <= Int64(AVAudioFrameCount.max) else { return [] }
        let capacity = AVAudioFrameCount(file.length)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity) else { return [] }
        do { try file.read(into: buffer) } catch { return [] }
        guard let channel = buffer.floatChannelData?.pointee else { return [] }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: count))
    }
}
