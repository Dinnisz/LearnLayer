//
//  IslandState.swift
//  LearnLayer
//

import Observation
import SwiftUI

/// What the notch island knows: whether it is open, and the window the
/// student is reading in (for "Ask about selection").
@Observable
final class IslandState {
    var isExpanded = false
    weak var reader: ReaderModel?
    /// The exam question open right now, if any: the island then offers to ask about it.
    weak var question: QuestionSession?
    /// ⌥-click in other apps isn't on yet: the island offers to turn it on.
    var offersAnywhere = true

    /// Where the voice and the microphone report in; replaceable so tests don't share the app's.
    var speech = SpeechActivity.shared
    var listening = ListeningActivity.shared

    /// What the island shows right now: one thing at a time, by `NotchMode.resolve` priority.
    var mode: NotchMode {
        NotchMode.resolve(.init(
            listening: listening.isListening,
            speaking: speech.isSpeaking,
            exerciseOpen: question != nil,
            hovering: isExpanded
        ))
    }

    /// Height of the part that opens below the notch, for the current mode.
    var expandedDepth: CGFloat {
        NotchLayout.expandedDepth(mode: mode, followUps: question?.followUps.count ?? 0)
    }
}
