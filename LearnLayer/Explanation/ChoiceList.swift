//
//  ChoiceList.swift
//  LearnLayer
//

import SwiftUI

/// "What do you want to do?" in plain white text beside the lifted
/// equation: no box, no border, just the options. They turn blue under the
/// pointer and answer to 1, 2, 3 (Return picks the first).
struct ChoiceList: View {
    let onChoose: (ExplanationSession.Intent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What do you want to do?")
                .font(.callout)
                .foregroundStyle(.white.opacity(0.6))
                .padding(.bottom, 2)
            ChoiceRow(title: "Explain it", key: "1", isDefault: true) { onChoose(.explain) }
            ChoiceRow(title: "Show the graph", key: "2") { onChoose(.graph) }
            ChoiceRow(title: "Let me try", key: "3") { onChoose(.tryIt) }
        }
        .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
    }
}

private struct ChoiceRow: View {
    let title: LocalizedStringKey
    let key: KeyEquivalent
    var isDefault = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(String(key.character))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.45))
                Text(title)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(isHovered ? Color.accentColor : .white)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(key, modifiers: [])
        .background {
            if isDefault {
                Button("", action: action).keyboardShortcut(.defaultAction).opacity(0)
            }
        }
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}
