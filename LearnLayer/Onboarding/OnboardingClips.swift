//
//  OnboardingClips.swift
//  LearnLayer
//

import AVFoundation
import Observation

/// The pre-recorded line each onboarding screen speaks. Bundled as AAC (`onboarding_<id>_<lang>.m4a`),
/// so the flow talks with no network and no API key. pt-PT is ElevenLabs "Joana", EN is Kokoro "af_heart";
/// both were made once by Tools/OnboardingClips/generate.py.
nonisolated enum OnboardingClips {
    enum Language: String, CaseIterable, Sendable {
        case pt, en
    }

    /// One clip per step, plus the reply the talk demo gives when the keys are let go.
    static let talkReply = "talkReply"

    static var clipIDs: [String] { OnboardingStep.allCases.map(\.rawValue) + [talkReply] }

    static func fileName(_ id: String, _ language: Language) -> String { "onboarding_\(id)_\(language.rawValue)" }

    static func url(_ id: String, _ language: Language, bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: fileName(id, language), withExtension: "m4a")
    }

    /// `pt-PT`, `pt`, … → pt. Anything else is English.
    static func language(forLocale identifier: String) -> Language {
        identifier.lowercased().hasPrefix("pt") ? .pt : .en
    }
}

/// Plays the clips and reports their loudness (0…1) so the mascot's mouth follows the real audio.
@MainActor @Observable
final class OnboardingVoice {
    static let mutedKey = "onboarding.muted"

    private(set) var level: Double = 0
    private(set) var isSpeaking = false
    var isMuted: Bool {
        didSet {
            defaults.set(isMuted, forKey: Self.mutedKey)
            if isMuted { stop() }
        }
    }

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var meter: Task<Void, Never>?
    @ObservationIgnored private var pendingStart: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isMuted = defaults.bool(forKey: Self.mutedKey)
    }

    /// Plays one clip after a short beat (so the screen has settled). Ignored when muted
    /// or when voice is switched off in Settings.
    func play(_ id: String, language: OnboardingClips.Language, delay: Duration = .milliseconds(450)) {
        stop()
        guard !isMuted, AppPreferences.standard.voiceEnabled,
              let url = OnboardingClips.url(id, language) else { return }
        pendingStart = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            guard let player = try? AVAudioPlayer(contentsOf: url) else { return }
            player.isMeteringEnabled = true
            guard player.play() else { return }
            self.player = player
            self.isSpeaking = true
            SpeechActivity.shared.setSpeaking(true)
            self.meter = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self, let player = self.player, player.isPlaying else { break }
                    player.updateMeters()
                    self.level = AudioLevel.fromDecibels(Double(player.averagePower(forChannel: 0)))
                    SpeechActivity.shared.push(self.level)
                    try? await Task.sleep(for: .milliseconds(50))
                }
                self?.finish()
            }
        }
    }

    func stop() {
        pendingStart?.cancel()
        pendingStart = nil
        meter?.cancel()
        meter = nil
        player?.stop()
        finish()
    }

    private func finish() {
        player = nil
        if isSpeaking { SpeechActivity.shared.setSpeaking(false) }
        isSpeaking = false
        level = 0
    }
}
