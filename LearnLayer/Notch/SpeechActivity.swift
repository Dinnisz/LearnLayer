//
//  SpeechActivity.swift
//  LearnLayer
//

import Observation
import SwiftUI

/// Whether the tutor's voice is playing and how loud it is right now, for the notch.
/// `TutorSpeaker` pushes the same 0…1 level the orb uses (playback metering for the paid voice,
/// a vowel estimate for the Mac voice), so the waveform follows what is really being said.
@MainActor @Observable
final class SpeechActivity {
    static let shared = SpeechActivity()
    nonisolated static let barCount = 5
    /// Between two sentences the speaker is briefly silent: the notch keeps "Speaking" this long.
    static let grace: Duration = .milliseconds(900)

    private(set) var isSpeaking = false
    private(set) var level: Double = 0
    /// The last `barCount` levels, oldest first.
    private(set) var history = [Double](repeating: 0, count: SpeechActivity.barCount)
    /// Mirrors Settings › Voice, so the mute button shows the right glyph.
    private(set) var isMuted: Bool

    @ObservationIgnored private weak var speaker: TutorSpeaker?
    @ObservationIgnored private var endTask: Task<Void, Never>?
    @ObservationIgnored private let preferences: AppPreferences

    init(preferences: AppPreferences = .standard) {
        self.preferences = preferences
        isMuted = !preferences.voiceEnabled
    }

    func setSpeaking(_ speaking: Bool, speaker: TutorSpeaker? = nil) {
        if speaking {
            endTask?.cancel()
            endTask = nil
            if let speaker { self.speaker = speaker }
            isMuted = !preferences.voiceEnabled
            isSpeaking = true
        } else if isSpeaking, endTask == nil {
            endTask = Task { [weak self] in
                try? await Task.sleep(for: Self.grace)
                guard !Task.isCancelled else { return }
                self?.finish()
            }
        }
    }

    func push(_ newLevel: Double) {
        level = min(1, max(0, newLevel.isFinite ? newLevel : 0))
        history.removeFirst()
        history.append(level)
    }

    /// The notch's stop button: ends the current speech now, with no grace period.
    func stop() {
        speaker?.stop()
        finish()
    }

    /// The notch's mute button: flips the voice switch in Settings and the voice already playing.
    func toggleMute() {
        preferences.voiceEnabled.toggle()
        isMuted = !preferences.voiceEnabled
        speaker?.setMuted(isMuted)
    }

    private func finish() {
        endTask?.cancel()
        endTask = nil
        isSpeaking = false
        level = 0
        history = [Double](repeating: 0, count: Self.barCount)
    }
}

/// Push-to-talk is held: the notch shows the microphone and, when the listener reports it, its level.
@MainActor @Observable
final class ListeningActivity {
    static let shared = ListeningActivity()


    private(set) var isListening = false
    private(set) var history = [Double](repeating: 0, count: SpeechActivity.barCount)

    func setListening(_ listening: Bool) {
        guard isListening != listening else { return }
        isListening = listening
        if !listening { history = [Double](repeating: 0, count: SpeechActivity.barCount) }
    }

    func push(_ level: Double) {
        history.removeFirst()
        history.append(min(1, max(0, level.isFinite ? level : 0)))
    }
}

/// Pure numbers behind the waveform, so they can be tested.
nonisolated enum WaveformLevels {
    static let minHeight: CGFloat = 4
    static let maxHeight: CGFloat = 18
    static let barWidth: CGFloat = 4
    static let barSpacing: CGFloat = 3

    /// Width of the whole waveform for `count` bars.
    static func totalWidth(count: Int = SpeechActivity.barCount) -> CGFloat {
        CGFloat(count) * barWidth + CGFloat(max(0, count - 1)) * barSpacing
    }

    /// Speech playback sits between about 0.4 and 0.9 on the meter and silence at 0, so the curve stretches
    /// that band over the whole bar height: otherwise every bar of a loud clip looks full.
    static func shaped(_ level: Double) -> Double {
        guard level.isFinite else { return 0 }
        return min(1, max(0, (level - 0.15) / 0.75))
    }

    static func height(for level: Double) -> CGFloat {
        minHeight + (maxHeight - minHeight) * CGFloat(shaped(level))
    }

    /// One height per bar, oldest level on the left.
    static func heights(_ history: [Double], count: Int = SpeechActivity.barCount) -> [CGFloat] {
        padded(history, count: count).map(height(for:))
    }

    static func padded(_ history: [Double], count: Int = SpeechActivity.barCount) -> [Double] {
        [Double](repeating: 0, count: max(0, count - history.count)) + history.suffix(count)
    }

    /// With Reduce Motion the bars keep a fixed shape and only their opacity follows the level.
    static let frozenHeights: [CGFloat] = [8, 13, 18, 13, 8]

    static func opacity(for level: Double) -> Double { 0.45 + 0.55 * shaped(level) }
}

/// Five rounded bars that follow the audio level. Reduce Motion: fixed bars whose opacity pulses.
struct WaveformBars: View {
    let levels: [Double]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let heights = reduceMotion ? WaveformLevels.frozenHeights : WaveformLevels.heights(levels)
        let padded = WaveformLevels.padded(levels, count: heights.count)
        HStack(spacing: WaveformLevels.barSpacing) {
            ForEach(Array(heights.enumerated()), id: \.offset) { index, height in
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: WaveformLevels.barWidth, height: height)
                    .opacity(reduceMotion ? WaveformLevels.opacity(for: padded[index]) : 1)
            }
        }
        .frame(height: WaveformLevels.maxHeight)
        .animation(reduceMotion ? nil : .spring(response: 0.12, dampingFraction: 0.8), value: levels)
        .accessibilityHidden(true)
    }
}

/// How tall the open notch is, for each thing it can show.
nonisolated enum NotchLayout {
    static let rowHeight: CGFloat = 40
    static let followUpHeight: CGFloat = 28
    static let followUpPadding: CGFloat = 10

    /// The part that opens below the notch. Listening stays in the ears.
    static func expandedDepth(mode: NotchMode, followUps: Int) -> CGFloat {
        switch mode {
        case .hover, .exercise:
            let extra = min(3, max(0, followUps))
            return rowHeight + (extra > 0 ? followUpPadding + CGFloat(extra) * followUpHeight : 0)
        case .speaking:
            return rowHeight
        case .idle, .toast, .listening, .prompt:
            return 0
        }
    }
}
