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
        enum Source { case block, rendered, statement, focus }

        var image: NSImage
        var frame: CGRect
        var line: CGRect
        var scale: CGFloat = QuoteLoupe.scale
        /// The text it is in, and the quote it is: while it is magnified, that quote is not also
        /// underlined there (one mark per target).
        var source: Source = .focus
        var underline: StatementQuotes.Underline?
    }

    /// The underlines for one text: without the quote the lens already shows, when it is in that text, nor
    /// any the lesson rings or enlarges on this beat.
    private func underlines(_ all: [StatementQuotes.Underline], in source: Datum.Source, magnified datum: Datum?) -> [StatementQuotes.Underline] {
        let evidence = session.lessonRun?.evidenceQuotes ?? []
        let all = all.filter { !StatementQuotes.isEvidence($0.quote, evidence) }
        guard let datum, datum.source == source else { return all }
        return StatementQuotes.excluding(datum.underline, from: all)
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
            return Datum(image: spot.image, frame: spot.frame, line: spot.region, scale: StepFocusGeometry.zoom(for: spot.region, in: spot.frame.size))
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
                    return Datum(image: active.ink, frame: blockFrame, line: fitted, source: .rendered, underline: underline)
                }
            }
        }
        for (source, (equation, image, frame)) in zip([Datum.Source.block, .statement], sources) {
            guard let equation, let image, frame.width > 1, frame.height > 1 else { continue }
            let underlines = StatementQuotes.underlines(steps: steps, step: step, statement: equation.text, colors: colors)
            for underline in underlines {
                if let line = equation.lineRects(ofQuote: underline.quote, in: frame.size).first {
                    return Datum(image: image, frame: frame, line: line, source: source, underline: underline)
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
            let magnified = magnifies ? datum : nil
            // The lens, in stage coordinates: centred on the datum and kept wholly on the stage.
            let lens = magnified.map { QuoteLoupe.lensRect(line: $0.line, scale: $0.scale, frame: $0.frame, bounds: bounds).offsetBy(dx: $0.frame.minX, dy: $0.frame.minY) }
            ZStack(alignment: .topLeading) {
                if let block = active.block {
                    StatementUnderlines(
                        equation: block, frame: blockFrame,
                        underlines: underlines(StatementQuotes.underlines(steps: steps, step: step, spoken: spoken, statement: block.text, colors: colors), in: .block, magnified: magnified)
                    )
                }
                if let rendered = active.rendered {
                    RenderedUnderlines(
                        rendered: rendered, frame: blockFrame,
                        underlines: underlines(StatementQuotes.underlines(steps: steps, step: step, spoken: spoken, statement: rendered.plainText, colors: colors), in: .rendered, magnified: magnified)
                    )
                }
                if let statement = active.statement {
                    StatementUnderlines(
                        equation: statement, frame: statementFrame,
                        underlines: underlines(StatementQuotes.underlines(steps: steps, step: step, spoken: spoken, statement: statement.text, colors: colors), in: .statement, magnified: magnified)
                    )
                }
                if let datum = magnified {
                    QuoteLoupe(image: datum.image, frame: datum.frame, line: datum.line, scale: datum.scale, bounds: bounds)
                        .transition(.opacity)
                }
                if let spot = explainedFocus() {
                    // Magnified, the lens is the spot's one mark and only its label is added, clear of
                    // the lens; else it is ringed (or pointed at) where it is printed.
                    StepFocusMarks(
                        focus: spot.focus, region: lens ?? spot.region.offsetBy(dx: spot.frame.minX, dy: spot.frame.minY), bounds: spot.frame,
                        showsMark: lens == nil, avoiding: lens ?? .null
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
/// text: the same ink, a little larger, in a rounded lens edged in the accent. The lens is
/// its one mark: it is never underlined or ringed as well.
struct QuoteLoupe: View {
    let image: NSImage
    /// Where the lifted text is drawn.
    let frame: CGRect
    /// The datum's line, in the text's own coordinates.
    let line: CGRect

    static let scale: CGFloat = 1.7
    var scale: CGFloat = QuoteLoupe.scale
    /// The stage's size, so the lens is moved inside it rather than cut at its edge.
    var bounds: CGSize = .zero

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// How far the lens keeps from the stage's edges.
    static let stageMargin: CGFloat = 12

    /// The lens in the text's own coordinates: centred on `line`, covering it, inside the stage.
    static func lensRect(line: CGRect, scale: CGFloat, frame: CGRect, bounds: CGSize) -> CGRect {
        let stage = bounds.width > 1 && bounds.height > 1
            ? CGRect(x: -frame.minX, y: -frame.minY, width: bounds.width, height: bounds.height).insetBy(dx: stageMargin, dy: stageMargin)
            : CGRect.null
        return StepFocusGeometry.lens(for: line, scale: scale, in: stage)
    }

    var body: some View {
        let lens = Self.lensRect(line: line, scale: scale, frame: frame, bounds: bounds)
        let point = StepFocusGeometry.zoomAnchor(target: line, lens: lens, scale: scale)
        let anchor = UnitPoint(x: point.x / max(frame.width, 1), y: point.y / max(frame.height, 1))
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        ZStack(alignment: .topLeading) {
            // Hides the ink under the lens, so the datum shows once, larger: a soft material, not a
            // black hole (an opaque dark fill with Reduce Transparency).
            Group {
                if reduceTransparency {
                    shape.fill(Color(white: 0.1))
                } else {
                    shape.fill(.regularMaterial).overlay(shape.fill(Color.black.opacity(0.3)))
                }
            }
            .frame(width: lens.width, height: lens.height)
            .shadow(color: .black.opacity(0.35), radius: 10, y: 3)
            .offset(x: lens.minX, y: lens.minY)
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: frame.width, height: frame.height)
                .scaleEffect(scale, anchor: anchor)
                .mask(alignment: .topLeading) {
                    shape
                        .frame(width: lens.width, height: lens.height)
                        .offset(x: lens.minX, y: lens.minY)
                }
            shape
                .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1.5)
                .frame(width: lens.width, height: lens.height)
                .offset(x: lens.minX, y: lens.minY)
        }
        .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        .position(x: frame.midX, y: frame.midY)
        .allowsHitTesting(false)
    }
}

/// The data a step uses, its letters in the accent as the quoted words are coloured on the question:
/// the same text in the same colour makes the link, with no line under it.
struct StepQuotes: View {
    let quotes: [(quote: String, color: Int)]
    var fontSize: CGFloat = 12

    /// Quotes are coloured, never underlined (the question colours them in place the same way).
    static let underlined = false
    /// The question's own serif face (the questions are set in Times), so the quote reads as the same words.
    static let face = "Times New Roman"

    @Environment(\.stageScale) private var stageScale

    var body: some View {
        if !quotes.isEmpty {
            quotes.enumerated().reduce(Text(verbatim: "")) { line, item in
                let separator = item.offset == 0 ? Text(verbatim: "") : Text(verbatim: "   ")
                let color = QuoteColor.color(item.element.color)
                return line + separator + Text(verbatim: item.element.quote)
                    .foregroundStyle(color)
                    .underline(Self.underlined, color: color)
            }
            .font(.custom(Self.face, size: fontSize * stageScale))
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
