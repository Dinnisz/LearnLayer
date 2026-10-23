//
//  NotchMode.swift
//  LearnLayer
//

import Foundation

/// What the notch shows. One at a time (CLAUDE.md: at most one element open).
enum NotchMode: String, CaseIterable, Sendable {
    case idle, hover, exercise, toast, speaking, listening, prompt

    struct Inputs: Equatable, Sendable {
        /// The compact permission prompt of onboarding.
        var permissionPrompt = false
        /// Push-to-talk is held.
        var listening = false
        /// The tutor's voice is playing.
        var speaking = false
        /// A one-line transient message (a capture error).
        var toast = false
        /// An exam question is open.
        var exerciseOpen = false
        /// The pointer is over the notch.
        var hovering = false
    }

    /// What VoiceOver is told when the notch enters this mode (once per change). The ears draw the same words,
    /// but the waveform beside them is hidden from VoiceOver, so this is how a blind user hears the state.
    var announcement: String? {
        switch self {
        case .listening: String(localized: "Listening…")
        case .speaking: String(localized: "Speaking…")
        case .idle, .hover, .exercise, .toast, .prompt: nil
        }
    }

    /// Priority, highest first: permission prompt, listening, speaking, toast, exercise open,
    /// hover, idle. A hover never replaces an open exercise: the exercise's own options show.
    static func resolve(_ inputs: Inputs) -> NotchMode {
        if inputs.permissionPrompt { return .prompt }
        if inputs.listening { return .listening }
        if inputs.speaking { return .speaking }
        if inputs.toast { return .toast }
        if inputs.exerciseOpen { return .exercise }
        if inputs.hovering { return .hover }
        return .idle
    }
}
