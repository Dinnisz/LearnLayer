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
        // Long LaTeX answers split into clauses first (one per line), then each is laid out.
        let pieces = latex?.isEmpty == false
            ? AnswerLines.clauses(latex!).flatMap { AnswerTextLayout.pieces(from: $0) }
            : AnswerTextLayout.pieces(from: text)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                switch piece {
                case .prose(let line):
                    Text(verbatim: line)
                        .font(LatexText.isProsePlain(line)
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
