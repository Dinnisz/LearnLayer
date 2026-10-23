//
//  NotchMode.swift
//  LearnLayer
//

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
