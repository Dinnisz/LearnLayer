//
//  StatementUnderlines.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The colour of the data a solution quotes, in the statement and in the
/// step: the system blue for every piece. The quote reads the same in both
/// places, so the text links them; a colour per datum would break the
/// one-accent rule and fail colour-blind students.
enum QuoteColor {
    static func color(_ index: Int) -> Color {
        .accentColor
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
/// step hovered or open, the one the mascot is explaining, and for what the
/// voice is saying now. While the mascot explains a step that has no part in
/// the figure, it goes beside that step's first datum here, and the datum is
/// magnified in place (not with Reduce Motion, and not while the figure is).
struct QuoteUnderlineLayer: View {
    let session: QuestionSession
    let active: ActiveQuestion
    let blockFrame: CGRect
    let statementFrame: CGRect
    /// The sentence the tutor is saying, if it is speaking.
    var spoken: String?
    /// The stage's origin in the window and its size, for where the mascot waits.
    var origin: CGPoint = .zero
    var bounds: CGSize = .zero

    @Environment(\.mascotController) private var mascotController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The datum the mascot explains, where it is drawn: its text's image and frame, and
    /// its first line in that frame's own coordinates.
    private struct Datum: Equatable {
        var image: NSImage
        var frame: CGRect
        var line: CGRect
    }

    private func explainedDatum(steps: [[String]], colors: [String: Int]) -> Datum? {
        guard let step = session.mascotFocusStep else { return nil }
        let sources: [(Equation?, NSImage?, CGRect)] = [
            (active.block, active.ink, blockFrame),
            (active.statement, active.statement?.image, statementFrame),
        ]
        for (equation, image, frame) in sources {
            guard let equation, let image, frame.width > 1, frame.height > 1 else { continue }
            let underlines = StatementQuotes.underlines(steps: steps, step: step, statement: equation.text, colors: colors)
            for underline in underlines {
                if let line = equation.lineRects(ofQuote: underline.quote, in: frame.size).first {
                    return Datum(image: image, frame: frame, line: line)
                }
            }
        }
        return nil
    }

    var body: some View {
        if let part = session.part, part.stepQuotes.contains(where: { !$0.isEmpty }) {
            let steps = part.stepQuotes
            let colors = session.quoteColors
            let step = session.underlinedStep
            let datum = explainedDatum(steps: steps, colors: colors)
            let magnifies = datum != nil && !reduceMotion && mascotController?.figureHasFocus != true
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
                if magnifies, let datum {
                    QuoteLoupe(image: datum.image, frame: datum.frame, line: datum.line)
                        .transition(.opacity)
                }
            }
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.25), value: magnifies ? datum?.line : nil)
            .onChange(of: datum, initial: true) { _, datum in report(datum) }
            .onDisappear { mascotController?.setDataFocus(nil) }
        }
    }

    /// Tells the mascot where the datum is: it waits beside the text, level with it.
    private func report(_ datum: Datum?) {
        guard let mascotController else { return }
        guard let datum else {
            mascotController.setDataFocus(nil)
            return
        }
        let line = datum.line.offsetBy(dx: datum.frame.minX, dy: datum.frame.minY)
        let spot = MascotGuide.spot(beside: line, text: datum.frame, bounds: bounds, bodySize: VoiceMascot.size)
        let center = MascotPoint(x: Double(spot.x + origin.x), y: Double(spot.y + origin.y))
        let shown = MascotPoint(x: Double(line.midX + origin.x), y: Double(line.midY + origin.y))
        let startedAt = mascotController.dataFocus?.startedAt ?? Date().timeIntervalSinceReferenceDate
        mascotController.setDataFocus(MascotTarget(shape: .orb, center: center, path: [shown], startedAt: startedAt, duration: 0))
    }
}

/// The datum the mascot is explaining, magnified in place like a loupe over the lifted
/// text: the same ink, a little larger, in a rounded lens, underlined in the accent.
struct QuoteLoupe: View {
    let image: NSImage
    /// Where the lifted text is drawn.
    let frame: CGRect
    /// The datum's line, in the text's own coordinates.
    let line: CGRect

    static let scale: CGFloat = 1.7

    var body: some View {
        let scale = Self.scale
        let lens = line.insetBy(dx: -6, dy: -4)
        let lensSize = CGSize(width: lens.width * scale, height: lens.height * scale)
        let lensOrigin = CGPoint(x: line.midX - lensSize.width / 2, y: line.midY - lensSize.height / 2)
        let anchor = UnitPoint(x: line.midX / max(frame.width, 1), y: line.midY / max(frame.height, 1))
        ZStack(alignment: .topLeading) {
            // Hides the ink under the lens, so the datum shows once, larger.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.black.opacity(0.88))
                .frame(width: lensSize.width, height: lensSize.height)
                .offset(x: lensOrigin.x, y: lensOrigin.y)
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: frame.width, height: frame.height)
                .scaleEffect(scale, anchor: anchor)
                .mask(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .frame(width: lensSize.width, height: lensSize.height)
                        .offset(x: lensOrigin.x, y: lensOrigin.y)
                }
            Capsule()
                .fill(Color.accentColor)
                .frame(width: max(line.width * scale, 4), height: 2.5)
                .offset(x: line.midX - line.width * scale / 2, y: line.midY + line.height * scale / 2 + 1)
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1)
                .frame(width: lensSize.width, height: lensSize.height)
                .offset(x: lensOrigin.x, y: lensOrigin.y)
        }
        .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        .position(x: frame.midX, y: frame.midY)
        .allowsHitTesting(false)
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
