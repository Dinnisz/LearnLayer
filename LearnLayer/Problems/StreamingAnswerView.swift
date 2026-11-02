//
//  StreamingAnswerView.swift
//  LearnLayer
//

import SwiftUI

/// The solution while it streams in. A text answer: its passage at once,
/// from the PDF, each quote marked as soon as it arrives and is found there
/// (one that isn't found is never shown), its key point beside it, light
/// a spinner row until the first. A worked answer: the answer box as soon as
/// it is complete, a spinner row for the steps.
struct StreamingAnswerView: View {
    let session: QuestionSession
    /// The passage's column, beside the points; nil stacks them.
    let columnWidth: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if session.isSlowToStart, session.streamed == nil {
                // A thinking model writes nothing for a while: the phrase follows the real stage.
                SolveProgressLine(clock: session.solveClock, startedAt: session.solveStartedAt)
            } else if session.expectsTextAnswer, !session.streamedPassage.text.isEmpty {
                textAnswer
            } else {
                workedAnswer
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: session.streamed)
    }

    // MARK: A text answer

    @ViewBuilder
    private var textAnswer: some View {
        let quotes = session.streamedQuotes
        if let columnWidth {
            HStack(alignment: .top, spacing: 32) {
                passage(quotes).frame(width: columnWidth, alignment: .topLeading)
                points(quotes).frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.trailing, MascotClearance.trailing)
                    .padding(.bottom, MascotClearance.bottom)
            }
        } else {
            VStack(alignment: .leading, spacing: 16) {
                passage(quotes)
                points(quotes)
            }
            .padding(.trailing, MascotClearance.trailing)
            .padding(.bottom, MascotClearance.bottom)
        }
    }

    private func passage(_ quotes: [(evidence: StreamedPart.Evidence, range: Range<Int>)]) -> some View {
        let chunk = session.streamedPassage
        var text = AttributedString(chunk.text)
        let length = chunk.text.count
        for quote in quotes where quote.range.upperBound <= length {
            let from = text.index(text.startIndex, offsetByCharacters: quote.range.lowerBound)
            let to = text.index(text.startIndex, offsetByCharacters: quote.range.upperBound)
            text[from..<to].backgroundColor = Color.yellow.opacity(0.38)
        }
        // Footnote marks (small, raised) and line numbers, last first so offsets hold.
        let inserts = (chunk.footnotes.map { ($0, true) } + chunk.markers.map { ($0, false) })
            .filter { $0.0.offset <= length }
            .sorted { $0.0.offset > $1.0.offset || ($0.0.offset == $1.0.offset && $0.1 && !$1.1) }
        for (mark, isFootnote) in inserts {
            var label = AttributedString(isFootnote ? "\(mark.number)" : " \(mark.number) ")
            label.font = .system(size: isFootnote ? 9 : 10).monospacedDigit()
            label.foregroundColor = .white.opacity(0.45)
            label.baselineOffset = isFootnote ? 6 : 4
            text.insert(label, at: text.index(text.startIndex, offsetByCharacters: mark.offset))
        }
        return Text(text)
            .font(.system(size: 15))
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func points(_ quotes: [(evidence: StreamedPart.Evidence, range: Range<Int>)]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Key points")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            // A point shows once its quote is found and the point itself has arrived.
            let ready = quotes.filter { ($0.evidence.point ?? "").isEmpty == false }
            if ready.isEmpty {
                waiting("Reading the passage…")
            } else {
                ForEach(Array(ready.enumerated()), id: \.offset) { number, item in
                    HStack(spacing: 6) {
                        Text(verbatim: "\(number + 1)")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(Color.yellow.opacity(0.75)))
                            .foregroundStyle(.black)
                        Text(verbatim: item.evidence.point ?? "")
                            .font(.system(size: 14, weight: .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.1)))
                    .transition(.opacity)
                }
            }
            if let paragraphs = session.streamed?.paragraphs, !paragraphs.isEmpty {
                Text("Answer")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 8)
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    ProseAndCode(text: paragraph) { Text(verbatim: $0).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true) }
                }
            }
        }
    }

    // MARK: A worked answer

    private var workedAnswer: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Answer")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                if let latex = session.streamed?.answerLatex {
                    MathView(latex: latex, fontSize: 23).frame(maxWidth: .infinity, alignment: .leading)
                } else if let text = session.streamed?.answerText {
                    ProseAndCode(text: text, fontSize: 14) { prose in
                        Text(verbatim: prose).font(.system(size: 17, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    SolveProgressLine(clock: session.solveClock, startedAt: session.solveStartedAt)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            // As tall as a one-line answer, so nothing jumps when it arrives.
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor.opacity(0.55)))
            if session.streamed?.answerText != nil || session.streamed?.answerLatex != nil {
                SolveProgressLine(clock: session.solveClock, startedAt: session.solveStartedAt)
            }
        }
    }

    /// A small spinner row where text is coming. Nothing is drawn outside the panel.
    private func waiting(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(title).foregroundStyle(.white.opacity(0.6))
        }
        .font(.system(size: 14))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
