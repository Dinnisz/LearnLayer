//
//  ReviewView.swift
//  LearnLayer
//

import SwiftUI

/// Goes through the cards due today: the equation and its question, then the
/// explanation on request, then how well the student remembered it.
struct ReviewView: View {
    let store: StudyStore
    let onClose: () -> Void

    @State private var queue: [ReviewCard] = []
    @State private var position = 0
    @State private var showsAnswer = false
    @State private var didLoad = false

    var body: some View {
        VStack(spacing: 22) {
            if let card = currentCard {
                header(for: card)
                Spacer(minLength: 0)
                equation(for: card)
                Text(verbatim: question(for: card))
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if showsAnswer {
                    VStack(spacing: 8) {
                        ForEach(Array(answer(for: card).enumerated()), id: \.offset) { _, text in
                            Text(verbatim: text)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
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
        .frame(width: 560, height: 420)
        .background(.ultraThinMaterial)
        .foregroundStyle(.white)
        .background(Button("", action: onClose).keyboardShortcut(.cancelAction).opacity(0))
        .onAppear {
            guard !didLoad else { return }
            queue = store.dueCards
            didLoad = true
        }
    }

    private var currentCard: ReviewCard? {
        queue.indices.contains(position) ? queue[position] : nil
    }

    private func header(for card: ReviewCard) -> some View {
        HStack {
            Text(verbatim: card.subject)
            Spacer()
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
                .frame(maxHeight: 70)
        } else {
            Text(verbatim: card.equationText)
                .font(.system(size: 26, design: .serif).italic())
        }
    }

    private func question(for card: ReviewCard) -> String {
        if let question = card.script.steps.first(where: { $0.kind == .question })?.text {
            return question
        }
        return String(localized: "What does this equation tell you?")
    }

    private func answer(for card: ReviewCard) -> [String] {
        card.script.steps.filter { $0.kind == .step }.compactMap(\.text)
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
            Button("Show Answer") {
                withAnimation(.easeInOut(duration: 0.2)) { showsAnswer = true }
            }
            .keyboardShortcut(.space, modifiers: [])
            .controlSize(.large)
        }
    }

    private func gradeButton(_ title: LocalizedStringKey, _ grade: ReviewCard.Grade, key: KeyEquivalent, card: ReviewCard) -> some View {
        Button(title) {
            store.grade(card.id, grade)
            withAnimation(.easeInOut(duration: 0.2)) {
                showsAnswer = false
                position += 1
            }
        }
        .keyboardShortcut(key, modifiers: [])
    }
}
