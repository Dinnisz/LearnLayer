//
//  StatementUnderlines.swift
//  LearnLayer
//

import SwiftUI

/// The colours of the data a solution quotes: the system blue first, then a
/// few muted system colours, the same in the statement and in the step.
enum QuoteColor {
    static func color(_ index: Int) -> Color {
        let colors: [Color] = [.accentColor, .orange, .green, .pink, .purple, .teal]
        return colors[((index % colors.count) + colors.count) % colors.count]
    }
}

/// Lines under the data of the open (or hovered, or spoken) step, where the
/// lifted text prints it. They fade in and out in place; nothing moves.
struct StatementUnderlines: View {
    let equation: Equation
    /// Where the lifted text is drawn now.
    let frame: CGRect
    let underlines: [StatementQuotes.Underline]

    private struct Line: Identifiable {
        var id: String
        var rect: CGRect
        var color: Int
    }

    var body: some View {
        let lines = underlines.flatMap { underline in
            equation.lineRects(ofQuote: underline.quote, in: frame.size).enumerated().map { index, rect in
                Line(id: "\(underline.quote)#\(index)", rect: rect, color: underline.color)
            }
        }
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(lines) { line in
                Capsule()
                    .fill(QuoteColor.color(line.color))
                    .frame(width: max(line.rect.width, 4), height: 2.5)
                    .position(x: frame.minX + line.rect.midX, y: frame.minY + line.rect.maxY + 2)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        // A fade, also with Reduce Motion: the lines never travel.
        .animation(.easeInOut(duration: 0.2), value: underlines)
    }
}

/// The underlines on the lifted part and on its group statement, for the
/// step hovered or open and for what the voice is saying now.
struct QuoteUnderlineLayer: View {
    let session: QuestionSession
    let active: ActiveQuestion
    let blockFrame: CGRect
    let statementFrame: CGRect
    /// The sentence the tutor is saying, if it is speaking.
    var spoken: String?

    var body: some View {
        if let part = session.part, part.stepQuotes.contains(where: { !$0.isEmpty }) {
            let steps = part.stepQuotes
            let colors = session.quoteColors
            let step = session.underlinedStep
            ZStack(alignment: .topLeading) {
                if let block = active.block {
                    StatementUnderlines(
                        equation: block, frame: blockFrame,
                        underlines: StatementQuotes.underlines(steps: steps, step: step, spoken: spoken, statement: block.text, colors: colors)
                    )
                }
                if let statement = active.statement {
                    StatementUnderlines(
                        equation: statement, frame: statementFrame,
                        underlines: StatementQuotes.underlines(steps: steps, step: step, spoken: spoken, statement: statement.text, colors: colors)
                    )
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// The data a step uses, each in its colour and underlined like the statement.
struct StepQuotes: View {
    let quotes: [(quote: String, color: Int)]
    var fontSize: CGFloat = 12

    var body: some View {
        if !quotes.isEmpty {
            quotes.enumerated().reduce(Text(verbatim: "")) { line, item in
                let separator = item.offset == 0 ? Text(verbatim: "") : Text(verbatim: "   ")
                let color = QuoteColor.color(item.element.color)
                return line + separator + Text(verbatim: item.element.quote)
                    .foregroundStyle(color)
                    .underline(true, color: color)
            }
            .font(.system(size: fontSize, weight: .medium))
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
