//
//  SolutionCards.swift
//  LearnLayer
//

import SwiftUI

/// A worked solution like a whiteboard, with no boxes: each step numbered,
/// with a short title and note, its equation typeset and centred, and
/// optional side-by-side sub-results; then the answer, larger, under a blue label.
struct SolutionCards: View {
    let cards: [ProblemSolution.Card]
    /// How many cards are showing (they appear one after another).
    let shown: Int
    let answerLatex: String?
    let showsAnswer: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(cards.prefix(shown).enumerated()), id: \.offset) { index, card in
                CardView(number: index + 1, card: card)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if showsAnswer, let answerLatex, !answerLatex.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Answer")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    MathView(latex: answerLatex, fontSize: 24)
                        .frame(maxWidth: .infinity)
                }
                .padding(.leading, 36)
                .padding(.top, 6)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
    }

    private struct CardView: View {
        let number: Int
        let card: ProblemSolution.Card

        var body: some View {
            HStack(alignment: .top, spacing: 12) {
                Text(verbatim: "\(number)")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.accentColor.opacity(0.35)))
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: card.title)
                        .font(.system(size: 15, weight: .semibold))
                    if let note = card.note, !note.isEmpty {
                        ProseAndCode(text: note) { prose in
                            Text(verbatim: prose)
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.6))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    MathView(latex: card.latex)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    if let branches = card.branches, !branches.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(Array(branches.enumerated()), id: \.offset) { _, branch in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(verbatim: branch.title)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.6))
                                    MathView(latex: branch.latex, fontSize: 17)
                                        .frame(maxWidth: .infinity)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }
}
