//
//  IllustrationStepControls.swift
//  LearnLayer
//

import SwiftUI

/// Previous / play-pause / next and a step counter for interactive premades.
struct IllustrationStepControls: View {
    let stepCount: Int
    @Binding var stepIndex: Int
    @Binding var isPlaying: Bool
    var onStep: () -> Void
    var onPlayPause: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button {
                stepIndex = max(0, stepIndex - 1)
                onStep()
            } label: {
                Image(systemName: "backward.frame.fill")
            }
            .disabled(stepIndex <= 0)

            Button {
                onPlayPause()
            } label: {
                Label(isPlaying ? String(localized: "Pause") : String(localized: "Play"),
                      systemImage: isPlaying ? "pause.fill" : "play.fill")
            }
            .buttonStyle(.plain)

            Button {
                stepIndex = min(stepCount - 1, stepIndex + 1)
                onStep()
            } label: {
                Image(systemName: "forward.frame.fill")
            }
            .disabled(stepIndex >= stepCount - 1)

            Spacer(minLength: 8)

            Text(String(format: String(localized: "Step %lld of %lld"), stepIndex + 1, stepCount))
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.75))
        }
        .font(.system(size: 13))
        .foregroundStyle(.white.opacity(0.85))
        .buttonStyle(.plain)
    }
}

/// Lets the student type their own list for sorting / search premades.
struct PremadeValuesEditor: View {
    let title: String
    @Binding var text: String
    var showsTarget: Bool = false
    @Binding var targetText: String
    let onApply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
            HStack(spacing: 8) {
                TextField(String(localized: "e.g. 5, 1, 4"), text: $text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                if showsTarget {
                    TextField(String(localized: "target"), text: $targetText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(maxWidth: 72)
                }
                Button(String(localized: "Apply")) { onApply() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
    }
}
