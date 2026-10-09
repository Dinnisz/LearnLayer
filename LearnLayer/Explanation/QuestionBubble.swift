//
//  QuestionBubble.swift
//  LearnLayer
//

import SwiftUI

/// The tutor's current line: a question, hint or step, plus at most one way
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
                Button("Try Again", action: session.load)
                    .controlSize(.small)
            case .ready:
                steps
            }
        }
        .padding(14)
        .frame(width: 280, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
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

        if let text = session.currentStep?.text {
            Text(verbatim: text)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }

        if let nextTitle {
            Button(nextTitle, action: session.revealNextStep)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
    }

    private var nextTitle: LocalizedStringKey? {
        guard let kind = session.nextStepKind else { return nil }
        switch kind {
        case .question, .step: return "Next step"
        case .hint: return "Show a hint"
        case .animation: return "Show the animation"
        }
    }
}
