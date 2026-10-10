//
//  SolutionCards.swift
//  LearnLayer
//

import SwiftUI

/// A worked solution as cards, like a whiteboard: each card numbered, with
/// a short title and note, its equation typeset and centred, and optional
/// side-by-side sub-results; the final answer set apart in a box.
struct SolutionCards: View {
    let cards: [ProblemSolution.Card]
    /// How many cards are showing (they appear one after another).
    let shown: Int
    let answerLatex: String?
    let showsAnswer: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(cards.prefix(shown).enumerated()), id: \.offset) { index, card in
                CardView(number: index + 1, card: card)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if showsAnswer, let answerLatex, !answerLatex.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Answer")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    MathView(latex: answerLatex, fontSize: 22)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.8), lineWidth: 1))
                        .frame(maxWidth: .infinity)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black.opacity(0.45)))
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.accentColor.opacity(0.18)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.accentColor.opacity(0.35), lineWidth: 1))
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
                        Text(verbatim: note)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.6))
                            .fixedSize(horizontal: false, vertical: true)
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
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.15), lineWidth: 1))
                            }
                        }
                    }
                }
            }
            .padding(14)
            // A dark fill keeps the maths legible over the blurred page.
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black.opacity(0.45)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.white.opacity(0.15), lineWidth: 1))
        }
    }
}
