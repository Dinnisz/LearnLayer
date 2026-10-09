//
//  SolvingView.swift
//  LearnLayer
//

import SwiftUI

/// The equation solved line by line, like a worked solution on paper: each
/// line appears in turn, large, with the move that produced it in blue
/// between them. → shows everything at once.
struct SolvingView: View {
    let lines: [ExplanationScript.SolvingLine]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 1

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(lines.prefix(shown).enumerated()), id: \.offset) { index, line in
                    if index > 0, !line.move.isEmpty {
                        Label {
                            Text(verbatim: line.move)
                        } icon: {
                            Image(systemName: "arrow.down").foregroundStyle(Color.accentColor)
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .tint(Color.accentColor)
                        .padding(.leading, 4)
                        .transition(.opacity)
                    }
                    Text(verbatim: line.line)
                        // STIX Two has proper subscripts (x₀, v₀); system serif leaves gaps.
                        .font(.custom(index == lines.count - 1 ? "STIXTwoText-Italic_SemiBold-Italic" : "STIXTwoText-Italic", size: index == lines.count - 1 ? 32 : 28))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.vertical, 4)
            .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
        }
        .background(Button("") { shown = lines.count }.keyboardShortcut(.rightArrow, modifiers: []).opacity(0))
        .task {
            // One line at a time, like writing it out.
            while shown < lines.count {
                try? await Task.sleep(for: .seconds(reduceMotion ? 0.3 : 0.9))
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { shown += 1 }
            }
        }
    }
}
