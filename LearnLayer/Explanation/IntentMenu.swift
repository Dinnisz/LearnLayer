//
//  IntentMenu.swift
//  LearnLayer
//

import SwiftUI

/// Three small choices at the click: the student says what they want, so
/// nothing is assumed (no quiz unless they ask for one). Return picks Explain.
struct IntentMenu: View {
    let onChoose: (ExplanationSession.Intent) -> Void

    var body: some View {
        HStack(spacing: 2) {
            item("Explain", systemImage: "text.alignleft", intent: .explain)
                .keyboardShortcut(.defaultAction)
            item("Graph", systemImage: "chart.xyaxis.line", intent: .graph)
            item("Let Me Try", systemImage: "pencil", intent: .tryIt)
        }
        .padding(4)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
        .environment(\.colorScheme, .dark)
    }

    private func item(_ title: LocalizedStringKey, systemImage: String, intent: ExplanationSession.Intent) -> some View {
        Button {
            onChoose(intent)
        } label: {
            Label(title, systemImage: systemImage)
                .font(.callout.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .contentShape(Capsule())
        }
        .buttonStyle(IntentButtonStyle())
    }
}

private struct IntentButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(
                Capsule().fill(Color.white.opacity(configuration.isPressed ? 0.25 : isHovered ? 0.14 : 0))
            )
            .onHover { isHovered = $0 }
    }
}
