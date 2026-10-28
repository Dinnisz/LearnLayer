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

/// The same underlines on a question the app typeset from its transcription: the quotes are
/// looked up in the text it drew, so they are under the words the student reads.
struct RenderedUnderlines: View {
    let rendered: RenderedQuestion
    /// Where the typeset question is drawn now.
    let frame: CGRect
    let underlines: [StatementQuotes.Underline]

    private struct Line: Identifiable {
        var id: String
        var rect: CGRect
    }

    var body: some View {
        let scaleX = frame.width / max(1, rendered.image.size.width), scaleY = frame.height / max(1, rendered.image.size.height)
        let lines = underlines.flatMap { underline in
            rendered.rects(ofQuote: underline.quote).enumerated().map { index, rect in
                Line(id: "\(underline.quote)#\(index)", rect: CGRect(x: rect.minX * scaleX, y: rect.minY * scaleY, width: rect.width * scaleX, height: rect.height * scaleY))
            }
        }
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(lines) { line in
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: max(line.rect.width, 4), height: 2.5)
                    .position(x: frame.minX + line.rect.midX, y: frame.minY + line.rect.maxY + 2)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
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
        /// Magnification, and whether the lens underlines the line (a focus box is marked
        /// by `StepFocusMarks` instead).
        var scale: CGFloat = QuoteLoupe.scale
        var underlined = true
    }

    /// The spot the model placed for the explained step, in the crop it is on.
    private func explainedFocus() -> (focus: ProblemSolution.Focus, image: NSImage, frame: CGRect, region: CGRect)? {
        guard let step = session.mascotFocusStep, let part = session.part, part.stepFocus.indices.contains(step),
              let placed = part.stepFocus[step] else { return nil }
        let useStatement = placed.on?.lowercased() == "statement" && active.statement != nil
        let image = useStatement ? active.statement?.image : active.ink
        let frame = useStatement ? statementFrame : blockFrame
        // The box is on the model's picture; the question is drawn typeset now, so it is moved to
        // where that part of the picture went (and dropped if it went nowhere).
        var focus = placed
        if !useStatement, let rendered = active.rendered {
            guard let moved = rendered.focus(focus) else { return nil }
            focus = moved
        }
        guard let image, frame.width > 1, frame.height > 1,
              let region = StepFocusGeometry.rect(focus, in: frame.size) else { return nil }
        return (focus, image, frame, region)
    }

    private func explainedDatum(steps: [[String]], colors: [String: Int]) -> Datum? {
        guard let step = session.mascotFocusStep else { return nil }
        if let spot = explainedFocus() {
            return Datum(
                image: spot.image, frame: spot.frame, line: spot.region,
                scale: StepFocusGeometry.zoom(for: spot.region, in: spot.frame.size), underlined: false
            )
        }
        let sources: [(Equation?, NSImage?, CGRect)] = [
            (active.block, active.ink, blockFrame),
            (active.statement, active.statement?.image, statementFrame),
        ]
        if let rendered = active.rendered, blockFrame.width > 1, blockFrame.height > 1 {
            let scale = CGSize(width: blockFrame.width / max(1, rendered.image.size.width), height: blockFrame.height / max(1, rendered.image.size.height))
            for underline in StatementQuotes.underlines(steps: steps, step: step, statement: rendered.plainText, colors: colors) {
                if let line = rendered.rects(ofQuote: underline.quote).first {
                    let fitted = CGRect(x: line.minX * scale.width, y: line.minY * scale.height, width: line.width * scale.width, height: line.height * scale.height)
                    return Datum(image: active.ink, frame: blockFrame, line: fitted)
                }
            }
        }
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
        if let part = session.part, part.stepMarks.contains(where: { !$0.isEmpty }) || part.stepFocus.contains(where: { $0 != nil }) {
            let steps = part.stepMarks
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
                if let rendered = active.rendered {
                    RenderedUnderlines(
                        rendered: rendered, frame: blockFrame,
                        underlines: StatementQuotes.underlines(steps: steps, step: step, spoken: spoken, statement: rendered.plainText, colors: colors)
                    )
                }
                if let statement = active.statement {
                    StatementUnderlines(
                        equation: statement, frame: statementFrame,
                        underlines: StatementQuotes.underlines(steps: steps, step: step, spoken: spoken, statement: statement.text, colors: colors)
                    )
                }
                if magnifies, let datum {
                    QuoteLoupe(image: datum.image, frame: datum.frame, line: datum.line, scale: datum.scale, underlined: datum.underlined)
                        .transition(.opacity)
                }
                if let spot = explainedFocus() {
                    // On the magnified spot when the lens is out, else where it is printed.
                    let region = magnifies ? StepFocusGeometry.scaled(spot.region, by: datum?.scale ?? 1) : spot.region
                    StepFocusMarks(
                        focus: spot.focus, region: region.offsetBy(dx: spot.frame.minX, dy: spot.frame.minY), bounds: spot.frame
                    )
                    .id("\(session.mascotFocusStep ?? -1)")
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
    var scale: CGFloat = QuoteLoupe.scale
    var underlined = true

    var body: some View {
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
            if underlined {
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: max(line.width * scale, 4), height: 2.5)
                    .offset(x: line.midX - line.width * scale / 2, y: line.midY + line.height * scale / 2 + 1)
            }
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
