//
//  ChoiceList.swift
//  LearnLayer
//

import SwiftUI

/// "What do you want to do?" in plain white text beside the lifted
/// equation: no box, no border, just the options. They turn blue under the
/// pointer and answer to 1, 2, 3 (Return picks the first).
struct ChoiceList: View {
    struct Choice {
        let title: LocalizedStringKey
        let action: () -> Void
    }

    var header: LocalizedStringKey = "What do you want to do?"
    let choices: [Choice]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(header)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.6))
                .padding(.bottom, 2)
            ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                ChoiceRow(
                    title: choice.title, key: KeyEquivalent(Character(String(index + 1))),
                    isDefault: index == 0, action: choice.action
                )
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
    }
}

extension ChoiceList {
    /// The choices for a clicked equation or function on the page (Portuguese).
    static func forStandaloneEquation(
        parsed: ParsedStandaloneMath?,
        onChoose: @escaping (EquationStudyAction) -> Void
    ) -> ChoiceList {
        ChoiceList(
            header: "O que pretende fazer?",
            choices: EquationStudyAction.menuOptions(parsed: parsed).map { action in
                Choice(title: action.titleKey) { onChoose(action) }
            }
        )
    }
}

struct ChoiceRow: View {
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
                    .font(.system(size: 18, weight: .medium))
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
