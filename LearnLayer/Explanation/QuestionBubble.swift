//
//  QuestionBubble.swift
//  LearnLayer
//

import SwiftUI

/// The tutor's words under the lifted equation: a question, hint or step, plus at most one way
/// forward. The answer is never shown until the student asks for it.
struct QuestionBubble: View {
    let session: ExplanationSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch session.state {
            case .loading:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Thinking…").foregroundStyle(.secondary)
                }
            case .needsKey:
                Text("Add your OpenRouter API key in Settings to get explanations.")
                    .fixedSize(horizontal: false, vertical: true)
                SettingsLink { Text("Open Settings…") }
                    .controlSize(.small)
            case .failed(let message):
                Text("Couldn’t get an explanation.")
                Text(verbatim: message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try Again") { session.load() }
                    .controlSize(.small)
            case .ready:
                steps
            }
        }
        .padding(.vertical, 4)
        .frame(width: 360, alignment: .leading)
        // No box: white text straight on the dimmed page, like the options before it.
        .font(.system(size: 17))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
    }

    @ViewBuilder
    private var steps: some View {
        switch session.feedback {
        case .correct:
            Label("That’s it!", systemImage: "checkmark")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.tint)
        case .notQuite:
            Text("Not quite. Try another part, or ask for a hint.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case nil:
            EmptyView()
        }

        ForEach(Array(session.currentGroup.enumerated()), id: \.offset) { _, step in
            if let text = step.text {
                Text(verbatim: text)
                    .font(.system(size: 17))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        if session.isUnverified {
            Label("I couldn’t check every step of this. Double-check it.", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        HStack(spacing: 8) {
            if session.canShowHint {
                Button("Hint", action: session.showHint)
            }
            if session.hasMoreSteps {
                Button("Show me", action: session.showAll)
                    .buttonStyle(.borderedProminent)
            } else if session.canExplainBetter {
                Button("Explain Better", action: session.explainBetter)
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .controlSize(.small)
    }
}
