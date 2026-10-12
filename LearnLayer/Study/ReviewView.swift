//
//  ReviewView.swift
//  LearnLayer
//

import SwiftUI

/// Goes through the cards due today: the equation and its question, then the
/// explanation on request, then how well the student remembered it.
struct ReviewView: View {
    let store: StudyStore
    /// The cards to go through; today's due cards when nil.
    var cards: [ReviewCard]? = nil
    /// Opens the card's PDF at its question; nil when no window can show it.
    var onOpen: ((ReviewCard) -> Void)? = nil
    let onClose: () -> Void

    @State private var queue: [ReviewCard] = []
    @State private var position = 0
    @State private var showsAnswer = false
    @State private var didLoad = false
    @State private var showsHint = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 22) {
            if let card = currentCard {
                header(for: card)
                Spacer(minLength: 0)
                equation(for: card)
                // An exam question's picture already says what it asks.
                if card.solution == nil {
                    Text(verbatim: question(for: card))
                        .font(.title3)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if showsHint, !showsAnswer, let hint = card.solution?.hint, !hint.isEmpty {
                    Text(verbatim: hint)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
                if showsAnswer {
                    answerView(for: card)
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
                controls(for: card)
            } else {
                Spacer()
                Image(systemName: "checkmark")
                    .font(.system(size: 28, weight: .light))
                Text("All done for today.")
                    .font(.title3)
                Spacer()
                Button("Close", action: onClose)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 36)
        .padding(.top, 34)
        .padding(.bottom, 24)
        .frame(width: 620, height: 540)
        .background(.ultraThinMaterial)
        .foregroundStyle(.white)
        .background(Button("", action: onClose).keyboardShortcut(.cancelAction).opacity(0))
        .onAppear {
            guard !didLoad else { return }
            queue = cards ?? store.dueCards
            didLoad = true
        }
    }

    private var currentCard: ReviewCard? {
        queue.indices.contains(position) ? queue[position] : nil
    }

    private func header(for card: ReviewCard) -> some View {
        HStack {
            Text(verbatim: card.topic.map { $0.isEmpty || $0 == card.subject ? card.subject : card.subject + " · " + $0 } ?? card.subject)
            Spacer()
            if let onOpen, card.questionLabel != nil {
                Button("Open in PDF") { onOpen(card) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .keyboardShortcut("o", modifiers: [])
                    .padding(.trailing, 12)
            }
            Text("\(position + 1) of \(queue.count)")
                .monospacedDigit()
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func equation(for card: ReviewCard) -> some View {
        if let image = store.image(for: card) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(maxHeight: card.solution == nil ? 70 : (showsAnswer ? 90 : 170))
        } else {
            Text(verbatim: card.equationText)
                .font(.system(size: 26, design: .serif).italic())
        }
    }

    private func question(for card: ReviewCard) -> String {
        if let question = card.script?.steps.first(where: { $0.kind == .question })?.text {
            return question
        }
        return String(localized: "What does this equation tell you?")
    }

    private func answer(for card: ReviewCard) -> [String] {
        if let part = card.solution { return part.steps + [part.answer.text] }
        return (card.script?.steps ?? []).filter { $0.kind == .step }.compactMap(\.text)
    }

    /// An exam question's solution as its cards; otherwise the explanation's lines.
    @ViewBuilder
    private func answerView(for card: ReviewCard) -> some View {
        if let part = card.solution, let cards = part.cards, !cards.isEmpty {
            ScrollView(.vertical, showsIndicators: false) {
                SolutionCards(cards: cards, shown: cards.count, answerLatex: part.answerLatex ?? part.answer.text, showsAnswer: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 8) {
                    ForEach(Array(answer(for: card).enumerated()), id: \.offset) { _, text in
                        Text(verbatim: text)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func controls(for card: ReviewCard) -> some View {
        if showsAnswer {
            HStack(spacing: 10) {
                gradeButton("Again", .again, key: "1", card: card)
                gradeButton("Hard", .hard, key: "2", card: card)
                gradeButton("Good", .good, key: "3", card: card)
                    .buttonStyle(.borderedProminent)
                gradeButton("Easy", .easy, key: "4", card: card)
            }
            .controlSize(.large)
        } else {
            HStack(spacing: 10) {
                if let hint = card.solution?.hint, !hint.isEmpty, !showsHint {
                    Button("Hint") {
                        motion { showsHint = true }
                    }
                    .keyboardShortcut("h", modifiers: [])
                }
                Button("Show Answer") {
                    motion { showsAnswer = true }
                }
                .keyboardShortcut(.space, modifiers: [])
            }
            .controlSize(.large)
        }
    }

    private func gradeButton(_ title: LocalizedStringKey, _ grade: ReviewCard.Grade, key: KeyEquivalent, card: ReviewCard) -> some View {
        Button(title) {
            store.grade(card.id, grade)
            motion {
                showsAnswer = false
                showsHint = false
                position += 1
            }
        }
        .keyboardShortcut(key, modifiers: [])
    }

    private func motion(_ change: () -> Void) {
        if reduceMotion {
            change()
        } else {
            withAnimation(.easeInOut(duration: 0.2), change)
        }
    }
}
