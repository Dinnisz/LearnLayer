//
//  NotchDemo.swift
//  LearnLayer
//

#if DEBUG
import AVFoundation
import Foundation

/// `-notchDemo hover|speaking|listening` forces a notch state for screenshots. Speaking plays a bundled
/// onboarding clip through `TutorSpeaker`, so the waveform follows real audio. Listening has no microphone
/// to read in a capture, so its level is a gentle synthetic pulse. Debug builds only.
enum NotchDemo: String {
    case hover, speaking, listening

    private static var started = false

    static var requested: NotchDemo? {
        UserDefaults.standard.string(forKey: "notchDemo").flatMap(NotchDemo.init(rawValue:))
    }

    /// Counts the glyph row shows in a capture, so the badges and enabled states are visible.
    var inputs: NotchAction.Inputs {
        NotchAction.Inputs(todayCount: 3, reviewsDue: 12, weakSpotCount: 2, offersAnywhere: false, hasReaderSelection: true)
    }

    @MainActor
    static func startIfRequested(island: IslandState) {
        guard let demo = requested, !started else { return }
        started = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            switch demo {
            case .hover:
                island.isExpanded = true
            case .speaking:
                island.isExpanded = true
                await speakClips()
            case .listening:
                ListeningActivity.shared.setListening(true)
                var tick = 0.0
                while true {
                    tick += 0.35
                    ListeningActivity.shared.push(0.35 + 0.3 * sin(tick) + 0.2 * sin(tick * 2.7))
                    try? await Task.sleep(for: .milliseconds(60))
                }
            }
        }
    }

    @MainActor
    private static func speakClips() async {
        let language = OnboardingClips.language(forLocale: Locale.preferredLanguages.first ?? "en")
        let speaker = TutorSpeaker()
        for id in OnboardingStep.allCases.map(\.rawValue) {
            guard let url = OnboardingClips.url(id, language), let data = try? Data(contentsOf: url) else { continue }
            try? await speaker.play(mp3: data, muted: false, onFraction: { _, _ in })
        }
    }
}
#endif
