//
//  AnswerBodyView.swift
//  LearnLayer
//

import SwiftUI

/// Final answer text: wrapped lines and scaled math so nothing overflows the panel.
struct AnswerBodyView: View {
    let text: String
    let latex: String?
    let language: String

    var body: some View {
        // Code in a written answer keeps its lines; it is never split at `;`.
        if latex?.isEmpty != false, CodeText.containsCode(text) {
            ProseAndCode(text: text, fontSize: 14) { prose in
                laidOut(AnswerTextLayout.pieces(from: prose))
            }
        } else {
            // Long LaTeX answers split into clauses first (one per line), then each is laid out.
            laidOut(latex?.isEmpty == false
                ? AnswerLines.clauses(latex!).flatMap { AnswerTextLayout.pieces(from: $0) }
                : AnswerTextLayout.pieces(from: text))
        }
    }

    private func laidOut(_ pieces: [AnswerTextLayout.Piece]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                switch piece {
                case .prose(let line):
                    Text(verbatim: line)
                        .font(AnswerTextLayout.isProseLine(line)
                              ? .system(size: 17, weight: .medium)
                              : .custom("STIXTwoText-Italic_SemiBold-Italic", size: 22))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .latex(let line):
                    MathView(
                        latex: ExamNotation.trig(inLatex: line, language: language),
                        fontSize: 21, reportsRenderedSize: true
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .minimumScaleFactor(0.55)
                    .lineLimit(nil)
                }
            }
        }
    }
}
