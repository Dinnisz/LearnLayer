//
//  ChoiceList.swift
//  LearnLayer
//

import AppKit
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
        .onAppear { token = ChoiceKeys.show(choices.map(\.action)) }
        .onDisappear { ChoiceKeys.hide(token) }
    }

    @State private var token = UUID()
}

/// The number keys of the menu on show, whichever window has the keyboard: 1 picks the first choice, 2 the
/// second… from the row above the letters or the keypad. The buttons' own shortcuts only reach a key window,
/// and the stage over Preview often is not one (nor do they take the keypad's digits).
@MainActor
enum ChoiceKeys {
    private static var shown: (token: UUID, actions: [() -> Void])?

    /// Shows `actions` as the menu the number keys pick from; the token hides it again.
    @discardableResult
    static func show(_ actions: [() -> Void], token: UUID = UUID()) -> UUID {
        shown = (token, actions)
        return token
    }

    static func hide(_ token: UUID) {
        if shown?.token == token { shown = nil }
    }

    static var isShowing: Bool { shown != nil }

    /// The choice (0 for "1") a key press is: a digit 1–9 with no modifier but the keypad's.
    nonisolated static func index(characters: String?, modifiers: NSEvent.ModifierFlags) -> Int? {
        let other = modifiers.intersection([.command, .control, .option, .shift])
        guard other.isEmpty, let characters, characters.count == 1, let digit = Int(characters), (1...9).contains(digit) else { return nil }
        return digit - 1
    }

    /// Picks the choice `event` is a number key for; false when there is none (the event goes on).
    static func handle(_ event: NSEvent) -> Bool {
        guard let shown, let index = index(characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags),
              index < shown.actions.count else { return false }
        // Typing a number into a field (the question box) is typing.
        if NSApp.keyWindow?.firstResponder is NSText { return false }
        shown.actions[index]()
        return true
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
