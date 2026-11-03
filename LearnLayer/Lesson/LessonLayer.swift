//
//  LessonLayer.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Where a magnified part sits: a rounded lens over the question, in the question's own
/// coordinates, and how a point of the question is moved by it.
struct LessonLens: Equatable {
    var region: CGRect
    var scale: CGFloat
    /// Where the lens is, centred, in the question's frame.
    var center: CGPoint
    /// True when the lens sits in the free room beside the question instead of over it.
    var detached = false

    /// Air round the enlarged part: a line's box is as tight as its letters, so a little more shows
    /// the ascenders and the next row is not let in.
    static let padX: CGFloat = 8
    static let padY: CGFloat = 4
    /// How far a line's box sits below the ink of its words, in the question's own units.
    static let inkLift: CGFloat = 1

    var size: CGSize { CGSize(width: (region.width + 16) * scale, height: (region.height + 2 * Self.padY) * scale) }

    /// How big to enlarge `region` in a question drawn in `bounds`: its width up to about half of the
    /// question's, but between 1.5 and 2.6 times, and never more than fits.
    static func make(region: CGRect, in bounds: CGSize) -> LessonLens {
        let fits = min((bounds.width - 12) / max(region.width + 16, 1), (bounds.height - 8) / max(region.height + 2 * padY, 1))
        let wanted = 0.8 * bounds.width / max(region.width, 1)
        let scale = max(1, min(2.4, max(1.8, wanted), fits))
        let half = CGSize(width: (region.width + 16) * scale / 2, height: (region.height + 2 * Self.padY) * scale / 2)
        // Kept inside the question, so it grows toward the room there is.
        let x = min(max(region.midX, half.width + 4), max(half.width + 4, bounds.width - half.width - 4))
        let y = min(max(region.midY, half.height + 2), max(half.height + 2, bounds.height - half.height - 2))
        return LessonLens(region: region, scale: scale, center: CGPoint(x: x, y: y))
    }

    var rect: CGRect { CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height) }

    /// The lens in the free room to the right of the question, so it never covers the question's own
    /// words, and never leaves the stage. `room` is that free strip in the question's coordinates;
    /// nil, or too narrow to read from, falls back to `make(region:in:)`.
    static func make(region: CGRect, in bounds: CGSize, room: CGRect?) -> LessonLens {
        guard let room, room.width >= 200, room.height >= 60 else { return make(region: region, in: bounds) }
        let across = max(region.width + 16, 1), down = max(region.height + 2 * padY, 1)
        let fits = min(room.width / across, room.height / down)
        let scale = max(1, min(3, max(1.6, 300 / across), fits))
        let size = CGSize(width: across * scale, height: down * scale)
        let x = room.minX + size.width / 2
        let y = min(max(region.midY, room.minY + size.height / 2), max(room.minY + size.height / 2, room.maxY - size.height / 2))
        return LessonLens(region: region, scale: scale, center: CGPoint(x: x, y: y), detached: true)
    }

    /// The lens moved, if need be, so it lies wholly inside the window (`stage`, in the question's own
    /// coordinates) with a margin, and is never cut at an edge.
    func clamped(to stage: CGRect, margin: CGFloat = 14) -> LessonLens {
        guard stage.width > 0 else { return self }
        let half = CGSize(width: size.width / 2, height: size.height / 2)
        var moved = self
        moved.center = CGPoint(
            x: min(max(center.x, stage.minX + margin + half.width), max(stage.minX + margin + half.width, stage.maxX - margin - half.width)),
            y: min(max(center.y, stage.minY + margin + half.height), max(stage.minY + margin + half.height, stage.maxY - margin - half.height))
        )
        return moved
    }

    /// `room` cut down so it touches none of `occupied`: for each rect that overlaps it, the largest of the
    /// four pieces left beside, above or below that rect is kept. Nil when what is left is too small to read from.
    static func free(_ room: CGRect, avoiding occupied: [CGRect], minimum: CGSize = CGSize(width: 200, height: 60)) -> CGRect? {
        var room = room
        for block in occupied where block.intersects(room) {
            // (A CGRect's width and height are absolute, so a piece with nothing left is dropped by its extent.)
            let left = block.minX - room.minX, right = room.maxX - block.maxX
            let above = block.minY - room.minY, below = room.maxY - block.maxY
            var pieces: [CGRect] = []
            if left >= minimum.width { pieces.append(CGRect(x: room.minX, y: room.minY, width: left, height: room.height)) }
            if right >= minimum.width { pieces.append(CGRect(x: block.maxX, y: room.minY, width: right, height: room.height)) }
            if above >= minimum.height { pieces.append(CGRect(x: room.minX, y: room.minY, width: room.width, height: above)) }
            if below >= minimum.height { pieces.append(CGRect(x: room.minX, y: block.maxY, width: room.width, height: below)) }
            pieces = pieces.filter { $0.width >= minimum.width && $0.height >= minimum.height }
            guard let best = pieces.max(by: { $0.width * $0.height < $1.width * $1.height }) else { return nil }
            room = best
        }
        return room
    }

    /// A lens centred exactly on `region` (the question's own coordinates), covering it whole with its
    /// padding, as large as `stage` allows round that centre without being cut, and touching none of
    /// `occupied`. Nil when even the smallest useful lens would not fit there: the part is then marked in place.
    static func centered(
        on region: CGRect, stage: CGRect, avoiding occupied: [CGRect] = [], margin: CGFloat = 8,
        preferred: CGFloat = 2.2, minimum: CGFloat = 1.4
    ) -> LessonLens? {
        guard region.width > 0, region.height > 0 else { return nil }
        let across = region.width + 2 * padX, down = region.height + 2 * padY
        let center = CGPoint(x: region.midX, y: region.midY)
        var scale = preferred
        if stage.width > 0, stage.height > 0 {
            let halfX = min(center.x - stage.minX, stage.maxX - center.x) - margin
            let halfY = min(center.y - stage.minY, stage.maxY - center.y) - margin
            scale = min(scale, 2 * halfX / across, 2 * halfY / down)
        }
        while scale >= minimum {
            let lens = LessonLens(region: region, scale: scale, center: center)
            if !occupied.contains(where: { $0.intersects(lens.rect) }) { return lens }
            scale -= 0.1
        }
        return nil
    }

    /// `card` moved, if need be, so it does not touch the lens: below it, else beside or above it,
    /// whichever first lies inside `stage` (a stage of no size takes the first).
    static func clear(_ card: CGRect, of lens: CGRect, within stage: CGRect, gap: CGFloat = 12) -> CGRect {
        guard card.intersects(lens.insetBy(dx: -gap / 2, dy: -gap / 2)) else { return card }
        let size = card.size
        let candidates = [
            CGRect(origin: CGPoint(x: card.minX, y: lens.maxY + gap), size: size),
            CGRect(origin: CGPoint(x: lens.maxX + gap, y: card.minY), size: size),
            CGRect(origin: CGPoint(x: card.minX, y: lens.minY - gap - size.height), size: size),
            CGRect(origin: CGPoint(x: lens.minX - gap - size.width, y: card.minY), size: size),
        ]
        guard stage.width > 0, stage.height > 0 else { return candidates[0] }
        return candidates.first { stage.contains($0) } ?? candidates[0]
    }

    /// `rect` as it looks when it lies in the enlarged part, else as it is.
    func placed(_ rect: CGRect) -> CGRect {
        guard rect.intersects(region.insetBy(dx: -6, dy: -4)) else { return rect }
        return CGRect(
            x: center.x + (rect.minX - region.midX) * scale, y: center.y + (rect.minY - region.midY) * scale,
            width: rect.width * scale, height: rect.height * scale
        )
    }
}

/// How the lesson shows the part it talks about. Exactly one kind per part: the part enlarged in a
/// lens, or underlined / ringed where it stands, never both on the same words.
enum LessonEvidence: Equatable {
    /// The whole question is enlarged as a click on it does (`Stage` at its reading size) and marked in place.
    case enlargeQuestion
    /// The question keeps its size; the one part is enlarged in a lens.
    case lens

    /// Body text at least this large reads clearly without a lens. (`Stage.readingSize`, 17 pt, is the
    /// most a click enlarges the question to.)
    static let legibleSize: CGFloat = 16

    /// The whole question when, enlarged as a click enlarges it, its body text is `enlargedPointSize`
    /// points, at least `legibleSize`, and it lies wholly on `stage`; else the lens.
    static func choose(enlargedPointSize: CGFloat, enlargedQuestion: CGRect, stage: CGRect) -> LessonEvidence {
        guard enlargedPointSize >= legibleSize, !enlargedQuestion.isNull, !enlargedQuestion.isEmpty,
              stage.insetBy(dx: -0.5, dy: -0.5).contains(enlargedQuestion) else { return .lens }
        return .enlargeQuestion
    }

    /// How far round a mark its note's chip may stand (`StepFocusMarks`' overshoot).
    static let chipReach: CGFloat = 60

    /// The marks drawn on the question (shares of a picture of `size`) beside `lens`:
    /// - with a lens, nothing else is drawn where the lens stands, and a mark whose note's chip could
    ///   land on the lens keeps its ring without the chip;
    /// - without one, the part that would have been enlarged is underlined (words) or ringed (a figure)
    ///   in place, unless another mark already marks it.
    /// - `legible`: the whole question is enlarged and reads clearly (`enlargeQuestion`): quoted words are
    ///   coloured in place (`inPlaceOp`).
    static func marks(_ marks: [LessonRun.Mark], lens: LessonLens?, size: CGSize, legible: Bool = false) -> [LessonRun.Mark] {
        func absolute(_ share: CGRect) -> CGRect {
            CGRect(x: share.minX * size.width, y: share.minY * size.height, width: share.width * size.width, height: share.height * size.height)
        }
        func inPlace(_ mark: LessonRun.Mark) -> LessonRun.Mark {
            var placed = mark
            placed.op = inPlaceOp(mark, legible: legible)
            return placed
        }
        guard let lens else {
            return marks.compactMap { mark in
                guard mark.op == "zoom" else { return inPlace(mark) }
                let marked = marks.contains { other in
                    other.op != "zoom" && !other.onStatement && overlaps(other.rect, mark.rect)
                }
                if marked { return nil }
                return inPlace(mark)
            }
        }
        return marks.compactMap { mark in
            guard mark.op != "zoom", !mark.onStatement else { return mark }
            let rect = absolute(mark.rect)
            if rect.intersects(lens.rect) { return nil }
            var kept = inPlace(mark)
            if mark.note?.isEmpty == false, rect.insetBy(dx: -chipReach, dy: -chipReach).intersects(lens.rect) { kept.note = nil }
            return kept
        }
    }

    /// How a part is marked where it stands (`zoom`, `underline` and `circle`; any other verb is kept):
    /// - a part of a figure, a lone value ("5%", "1000 €", "x") or a ring with a note: ringed;
    /// - words on a question that reads clearly: their own letters coloured in the accent (`tint`);
    /// - words on one that does not: underlined, never ringed, since a loop round a run of words runs
    ///   through the letters either side of it.
    static func inPlaceOp(_ mark: LessonRun.Mark, legible: Bool) -> String {
        guard ["zoom", "underline", "circle"].contains(mark.op), !mark.onStatement else { return mark.op }
        if mark.onFigure { return "circle" }
        let words = legible ? "tint" : "underline"
        guard let quote = mark.quote else {
            // A box the model drew: a ring stays a ring (it may be on a drawing), anything else is words.
            return mark.op == "circle" ? "circle" : words
        }
        if isSingleValue(quote) { return "circle" }
        if mark.op == "circle", mark.note?.isEmpty == false { return "circle" }
        return words
    }

    /// One number with at most its unit ("5%", "1000 €", "3 mA", "x³") or one short symbol ("x", "R2",
    /// "f(x)"): a value a ring goes round, not a run of words.
    static func isSingleValue(_ quote: String) -> Bool {
        let tokens = quote.split(whereSeparator: \.isWhitespace)
        guard !tokens.isEmpty, tokens.count <= 2 else { return false }
        if tokens.joined().contains(where: \.isNumber) { return true }
        guard tokens.count == 1 else { return false }
        // No word in it: no run of three letters or more.
        var run = 0, longest = 0
        for character in tokens[0] {
            run = character.isLetter ? run + 1 : 0
            longest = max(longest, run)
        }
        return longest < 3
    }

    /// What a `tint` colours, as shares of the picture: each run of the quote (`pieces`, else the mark's
    /// box) grown to its whole line, since a found line is trimmed to about its letters' middle (the tops of
    /// "l" and "f", a superscript, fall outside it), then cut to the ink that is really there, so no
    /// neighbouring line is coloured. A run with no ink under it is left out; without an ink map, the line.
    static func tintAreas(_ mark: LessonRun.Mark, ink: QuestionInkMap?) -> [CGRect] {
        (mark.pieces.isEmpty ? [mark.rect] : mark.pieces).compactMap { piece in
            let line = CGRect(
                x: piece.minX, y: piece.minY - piece.height * tintReach,
                width: piece.width, height: piece.height * (1 + 2 * tintReach)
            ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard !line.isNull, !line.isEmpty else { return nil }
            guard let ink else { return line }
            guard let letters = ink.tightBounds(in: line) else { return nil }
            return CGRect(x: line.minX, y: letters.minY, width: line.width, height: letters.height).intersection(line)
        }
    }

    /// How far above and below a found run its line reaches, as a share of the run's height.
    static let tintReach: CGFloat = 0.25

    /// What the `tint`s among `marks` recolour, in the question's own coordinates (`size` its size): each
    /// run's letters with a hair of air, so their antialiased edges are taken in too. The question's
    /// picture leaves these out while the accent's letters stand in them, so no white edge shows round
    /// the blue (a pale rim that read as a bolder weight and a glow).
    static func tintCuts(_ marks: [LessonRun.Mark], ink: QuestionInkMap?, size: CGSize) -> [CGRect] {
        marks.filter { $0.op == "tint" && !$0.onStatement }.flatMap { mark in
            tintAreas(mark, ink: ink).map { share in
                CGRect(x: share.minX * size.width, y: share.minY * size.height, width: share.width * size.width, height: share.height * size.height)
                    .insetBy(dx: -0.5, dy: -1)
            }
        }
    }

    /// A `tint` with no ink under any of its runs would colour nothing and leave the part unmarked: it
    /// is underlined instead, so a gesture always shows something.
    static func visible(_ marks: [LessonRun.Mark], ink: QuestionInkMap?) -> [LessonRun.Mark] {
        guard let ink else { return marks }
        return marks.map { mark in
            guard mark.op == "tint", tintAreas(mark, ink: ink).isEmpty else { return mark }
            var underlined = mark
            underlined.op = "underline"
            return underlined
        }
    }

    /// The box to ring `quote` with in place. The inside of the pen's loop (`PenRing`, at its narrowest
    /// wobble, less half the stroke) goes round the whole quote, its corners `corner` points clear and its
    /// ends at least `reach` points clear, so no letter at either end is cut. An ellipse round a long line
    /// must be taller or wider than it; of the ellipses that fit, the one that grows least, height counting
    /// double since it runs into the lines above and below.
    static func ringBox(for quote: CGRect, reach: CGFloat = 4, corner: CGFloat = 2) -> CGRect {
        guard quote.width > 0, quote.height > 0 else { return quote }
        let halfWidth = quote.width / 2 + corner, halfHeight = quote.height / 2 + corner
        var best: (cost: CGFloat, x: CGFloat, y: CGFloat)?
        // (halfWidth / x)² + (halfHeight / y)² = 1: `share` is the corner's part on the vertical axis.
        for step in 5...95 {
            let share = CGFloat(step) / 100
            let x = max(halfWidth / (1 - share).squareRoot(), quote.width / 2 + reach)
            let y = halfHeight / share.squareRoot()
            let cost = (x - quote.width / 2) + 2 * (y - quote.height / 2)
            if best == nil || cost < best!.cost { best = (cost, x, y) }
        }
        guard let inner = best else { return quote }
        // From the inside of the stroke to the loop's centre line at its narrowest wobble, with room
        // for the chords between its samples, then to the box `PenRing` grows its ellipse from.
        let pad = PenRing.ellipse(of: MarkRect(x: 0, y: 0, width: 0, height: 0))
        let stroke = CGFloat(PenRing.lineWidth) / 2 + 0.5
        let radiusX = (inner.x + stroke) / narrowestWobble, radiusY = (inner.y + stroke) / narrowestWobble
        let width = max(1, 2 * (radiusX - CGFloat(pad.radiusX))), height = max(1, 2 * (radiusY - CGFloat(pad.radiusY)))
        return CGRect(x: quote.midX - width / 2, y: quote.midY - height / 2, width: width, height: height)
    }

    /// The least the pen's loop reaches, as a share of its ellipse (`PenRing.points`).
    private static let narrowestWobble: CGFloat = 0.955

    /// Two boxes that are the same part: they share at least a third of the smaller one.
    static func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let common = a.intersection(b)
        guard !common.isNull, !common.isEmpty else { return false }
        let smaller = min(a.width * a.height, b.width * b.height)
        return smaller > 0 && common.width * common.height >= smaller / 3
    }
}

/// What the mascot draws on the question while it speaks (`LessonRun`): it enlarges, highlights,
/// underlines, rings, strikes out and points at the exact option, value or part of the figure it
/// is talking about, then the arithmetic card, the check and the closing sentence.
struct LessonLayer: View {
    let run: LessonRun
    let image: NSImage
    /// Where the question is drawn.
    let frame: CGRect
    var origin: CGPoint = .zero
    var bounds: CGSize = .zero
    /// The statement's frame, when it is drawn beside the question: the lens stays clear of it too.
    var statement: CGRect?
    /// The statement's picture, for marks the mascot draws on its figure.
    var statementImage: NSImage?
    /// The written solution stands under the question: the lens and the card keep out of that column.
    var solutionBelow = false
    /// Everything else on the stage, in window coordinates (the written solution and its Answer box, the
    /// buttons, the side column): the lens only stands in room none of it takes.
    var occupied: [CGRect] = []
    /// Draws part of the question again from its page, sharp enough for the lens (area, pixels per unit).
    var sharp: ((CGRect, CGFloat) -> CGImage?)?
    /// False when the whole question is already enlarged (`LessonEvidence.enlargeQuestion`): no lens, the
    /// part is marked where it stands.
    var magnifies = true

    @Environment(\.mascotController) private var mascotController

    /// The coarse ink map of the question's picture, kept for the picture it was made from.
    @MainActor private static var inkMaps: [ObjectIdentifier: QuestionInkMap] = [:]

    @MainActor private static func inkMap(of image: NSImage) -> QuestionInkMap? {
        let key = ObjectIdentifier(image)
        if let kept = inkMaps[key] { return kept }
        guard let map = QuestionInkMap(image) else { return nil }
        if inkMaps.count > 4 { inkMaps.removeAll() }
        inkMaps[key] = map
        return map
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// The runs of the question its picture leaves out on this beat, for the `tint`s that colour them
    /// (`QuoteTintCutout`), in the picture's own coordinates (`size`). Only a question marked where it
    /// stands (`magnifies` false) is tinted, so there is no lens to reckon with.
    @MainActor static func tintCuts(_ run: LessonRun, image: NSImage, size: CGSize) -> [CGRect] {
        let ink = inkMap(of: image)
        let marks = LessonEvidence.visible(LessonEvidence.marks(run.pictureMarks, lens: nil, size: size, legible: true), ink: ink)
        return LessonEvidence.tintCuts(marks, ink: ink, size: size)
    }

    var body: some View {
        let size = frame.size
        let absolute: (CGRect) -> CGRect = { share in
            CGRect(x: share.minX * size.width, y: share.minY * size.height, width: share.width * size.width, height: share.height * size.height)
        }
        let stage = CGRect(x: -frame.minX, y: -frame.minY, width: bounds.width, height: bounds.height).insetBy(dx: 6, dy: 6)
        let taken = occupied.map { $0.offsetBy(dx: -frame.minX, dy: -frame.minY).insetBy(dx: -10, dy: -10) }
        let ink = Self.inkMap(of: image)
        // Centred on the part, never cut and clear of everything else on the stage. A part with next to
        // no ink (an empty stretch of a figure) would only show a dark box: it is ringed in place instead.
        let lens = magnifies ? run.zoom.flatMap { zoom -> LessonLens? in
            guard let ink, ink.coverage(of: zoom.rect) >= 0.01 else { return nil }
            return LessonLens.centered(on: absolute(zoom.rect), stage: stage, avoiding: taken)
        } : nil
        // One kind of evidence per part: what the lens shows is not also underlined or ringed.
        let marks = LessonEvidence.visible(LessonEvidence.marks(run.pictureMarks, lens: lens, size: size, legible: !magnifies), ink: ink)
        let lensOnStage = lens.map { $0.rect.offsetBy(dx: frame.minX, dy: frame.minY) }
        ZStack(alignment: .topLeading) {
            if let lens {
                LensView(image: image, frame: frame, lens: lens, sharp: sharp)
            }
            ForEach(marks) { mark in
                if mark.op != "zoom", mark.op != "point", mark.onStatement, let statement, let statementImage {
                    let share = mark.rect
                    let rect = CGRect(x: share.minX * statement.width, y: share.minY * statement.height, width: share.width * statement.width, height: share.height * statement.height)
                    if lensOnStage.map({ !$0.intersects(rect.offsetBy(dx: statement.minX, dy: statement.minY)) }) ?? true {
                        MarkView(mark: mark, rect: rect, frame: statement, ink: Self.inkMap(of: statementImage))
                            .id(mark.id)
                    }
                } else if mark.op != "zoom", mark.op != "point", !mark.onStatement {
                    MarkView(mark: mark, rect: absolute(mark.rect), frame: frame, ink: ink, image: image)
                        .id(mark.id)
                }
            }
            if let flight = run.flight, !run.calcLines.isEmpty {
                FlyingDatum(text: flight.text, from: absolute(flight.from), frame: frame, cardSlot: cardFrame(lens: lens))
                    .id(flight.id)
            }
            card(lens: lens)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(run.check != nil)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.86), value: run.beat)
        .onChange(of: run.primary, initial: true) { _, share in report(primaryRegion(share, lens: lens, absolute: absolute), lens: lens) }
        .onChange(of: run.beat) { report(primaryRegion(run.primary, lens: lens, absolute: absolute), lens: lens) }
        .onDisappear { mascotController?.setDataFocus(nil) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(run.saying)
    }

    /// The free strip beside the question, in the question's own coordinates: clear of the formulas
    /// column and of the mascot's lane, and above the Dock. Nil when the stage is unknown.
    private var lensRoom: CGRect? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let left = max(frame.width, (statement?.maxX ?? 0) - frame.minX) + 28
        let right = bounds.width * 0.62 - frame.minX
        let top = 12 - frame.minY
        let bottom = bounds.height - 120 - frame.minY
        let taken = occupied.map { $0.offsetBy(dx: -frame.minX, dy: -frame.minY).insetBy(dx: -10, dy: -10) }
        if right - left >= 200, bottom - top >= 60,
           let beside = LessonLens.free(CGRect(x: left, y: top, width: right - left, height: bottom - top), avoiding: taken) {
            return beside
        }
        // A question as wide as the stage leaves nothing beside it: the strip under it (below the
        // "Stop Explaining" pill) is free, so the enlarged part still stands clear of the words.
        let under = frame.height + 56
        guard !solutionBelow, bottom - under >= 90 else { return nil }
        return LessonLens.free(CGRect(x: 0, y: under, width: min(max(frame.width, 360), bounds.width * 0.7), height: bottom - under), avoiding: taken)
    }

    /// The card under the question that holds the arithmetic, the check or the closing sentence.
    private func cardFrame(lens: LessonLens?) -> CGRect {
        let slot = freeCardFrame(lens: lens)
        guard let lens, !lens.detached else { return slot }
        // Never on the lens: tested as tall as the tallest card (the check), then moved clear of it.
        let tall = CGRect(x: slot.minX, y: slot.minY, width: slot.width, height: 130)
        let moved = LessonLens.clear(tall, of: lens.rect.offsetBy(dx: frame.minX, dy: frame.minY), within: CGRect(origin: .zero, size: bounds))
        return CGRect(x: moved.minX, y: moved.minY, width: slot.width, height: slot.height)
    }

    private func freeCardFrame(lens: LessonLens?) -> CGRect {
        let width: CGFloat = 320
        // Under a lens that stands beside the question, so the two never overlap.
        if let lens, lens.detached {
            return CGRect(x: frame.minX + lens.rect.minX, y: frame.minY + lens.rect.maxY + 14, width: width, height: 60)
        }
        // In the same free strip the lens uses, so the card never lands on the rows under the question.
        if let room = lensRoom {
            // Level with the top of the question, where the eye already is, not at the top of the window.
            return CGRect(x: frame.minX + room.minX, y: frame.minY + max(room.minY, 0) + 8, width: width, height: 60)
        }
        // Beside the question when the stage has room there (the mascot steps aside, see `clearOfCard`),
        // else under it, where the pill and the written steps already sit.
        let right = frame.maxX + 28
        if bounds.width > 0, right + width <= bounds.width - 24 {
            return CGRect(x: right, y: frame.minY + 8, width: width, height: 60)
        }
        // The written solution fills the strip under the question: the chip goes in its top corner, over
        // the window's free right side, level with the question.
        if solutionBelow, bounds.width > 0 {
            return CGRect(x: max(frame.minX, bounds.width - width - 24), y: frame.minY + 8, width: width, height: 60)
        }
        return CGRect(x: frame.minX, y: frame.maxY + 14, width: min(max(frame.width, 280), 460), height: 60)
    }

    @ViewBuilder private func card(lens: LessonLens?) -> some View {
        let slot = cardFrame(lens: lens)
        if let check = run.check {
            CheckCard(check: check, material: !reduceTransparency) { run.answerCheck($0) }
                .frame(width: slot.width, alignment: .leading)
                // Taller than the arithmetic card (question, two buttons): start a little higher so it
                // ends before the caption of the figure that sits at its right.
                .offset(x: slot.minX, y: max(0, slot.minY - (lens == nil ? 22 : 0)))
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
        } else if let closing = run.closing {
            CaptionCard(summary: closing, material: !reduceTransparency)
                .frame(width: slot.width, alignment: .leading)
                .offset(x: slot.minX, y: slot.minY)
                .transition(.opacity)
        } else if !run.calcLines.isEmpty {
            CalcCard(lines: run.calcLines, material: !reduceTransparency)
                .frame(width: slot.width, alignment: .leading)
                .offset(x: slot.minX, y: slot.minY)
                .transition(.opacity)
        }
    }

    /// The mascot's spot, moved to the other side of the thing it points at when it would sit on the card.
    private func clearOfCard(_ spot: CGPoint, line: CGRect, lens: LessonLens?) -> CGPoint {
        let half = CGFloat(VoiceMascot.size / 2)
        let card = cardFrame(lens: lens).insetBy(dx: -8, dy: -8)
        func box(_ point: CGPoint) -> CGRect { CGRect(x: point.x - half, y: point.y - half, width: half * 2, height: half * 2) }
        guard box(spot).intersects(card) else { return spot }
        // Stay in the same lane (clear of the question's words), just below or above the card.
        let candidates = [
            CGPoint(x: spot.x, y: card.maxY + half),
            CGPoint(x: spot.x, y: card.minY - half),
            CGPoint(x: line.maxX + 10 + half, y: spot.y),
        ]
        let inside = CGRect(x: half, y: half, width: max(0, bounds.width - 2 * half), height: max(0, bounds.height - 2 * half))
        return candidates.first { inside.contains($0) && !box($0).intersects(card) } ?? spot
    }

    /// The first mark's place in the question's coordinates (a mark on the statement is shifted by where the statement stands).
    private func primaryRegion(_ share: CGRect?, lens: LessonLens?, absolute: (CGRect) -> CGRect) -> CGRect? {
        guard let share else { return nil }
        guard run.primaryOnStatement, let statement else { return absolute(share) }
        return CGRect(
            x: share.minX * statement.width + statement.minX - frame.minX, y: share.minY * statement.height + statement.minY - frame.minY,
            width: share.width * statement.width, height: share.height * statement.height
        )
    }

    /// Tells the mascot where to wait: beside the thing this beat is about, level with it.
    private func report(_ region: CGRect?, lens: LessonLens?) {
        guard let mascotController else { return }
        guard let region else {
            mascotController.setDataFocus(nil)
            return
        }
        // Beside the lens when there is one, so it never sits on the enlarged part.
        let stands = lens?.rect ?? region
        let line = stands.offsetBy(dx: frame.minX, dy: frame.minY)
        // Past both the question and the statement drawn beside it, so the sphere never sits on the statement's words.
        var spot = MascotGuide.spot(beside: line, text: statement.map { frame.union($0) } ?? frame, bounds: bounds, bodySize: VoiceMascot.size)
        if lens?.detached == true {
            let half = CGFloat(VoiceMascot.size / 2)
            let right = line.maxX + 10 + half
            spot.x = right + half <= bounds.width ? right : max(half, line.minX - 10 - half)
        }
        spot = clearOfCard(spot, line: line, lens: lens)
        let center = MascotPoint(x: Double(spot.x + origin.x), y: Double(spot.y + origin.y))
        let shown = MascotPoint(x: Double(line.midX + origin.x), y: Double(line.midY + origin.y))
        let startedAt = Date().timeIntervalSinceReferenceDate
        mascotController.setDataFocus(MascotTarget(shape: .orb, center: center, path: [shown], startedAt: startedAt, duration: 0))
    }
}

/// The enlarged part: the same ink, cropped to the part and drawn larger in a lifted rounded lens
/// with the accent's edge, centred on the part itself. The rest of the question is never dimmed.
private struct LensView: View {
    let image: NSImage
    let frame: CGRect
    let lens: LessonLens
    var sharp: ((CGRect, CGFloat) -> CGImage?)?

    /// The part of the picture that lies in `area` (the question's frame units), cut in pixels, and the
    /// part of `area` it really covers: near the picture's edge there is less than was asked for.
    static func crop(_ image: NSImage, frame: CGRect, area: CGRect) -> (piece: CGImage, covers: CGRect)? {
        guard frame.width > 1, frame.height > 1, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let covers = area.intersection(CGRect(x: 0, y: 0, width: frame.width, height: frame.height))
        guard !covers.isNull, covers.width > 0.5, covers.height > 0.5 else { return nil }
        let px = CGFloat(cg.width) / frame.width, py = CGFloat(cg.height) / frame.height
        let rect = CGRect(x: covers.minX * px, y: covers.minY * py, width: covers.width * px, height: covers.height * py).integral
            .intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        guard !rect.isEmpty, let piece = cg.cropping(to: rect) else { return nil }
        return (piece, covers)
    }

    var body: some View {
        let lensRect = lens.rect
        // A line's box sits a little below the ink of its words: the picture is read that much higher.
        let area = CGRect(
            x: lens.region.minX - LessonLens.padX, y: lens.region.minY - LessonLens.padY - LessonLens.inkLift,
            width: lens.region.width + 2 * LessonLens.padX, height: lens.region.height + 2 * LessonLens.padY
        )
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                // Opaque, so the words under the lens do not show through, but a soft dark grey with
                // the accent's tint rather than black.
                Color(white: 0.13)
                Color.accentColor.opacity(0.1)
                if let cut = Self.crop(image, frame: frame, area: area) {
                    // At twice the lens' scale: crisp on a Retina screen, where the stored ink is only 4x the page.
                    Image(decorative: sharp?(cut.covers, lens.scale * 2) ?? cut.piece, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: cut.covers.width * lens.scale, height: cut.covers.height * lens.scale)
                        .offset(x: (cut.covers.minX - area.minX) * lens.scale, y: (cut.covers.minY - area.minY) * lens.scale)
                        // The air either side is only there for ascenders: a neighbour's half-letter fades out instead of being cut.
                        .mask(alignment: .topLeading) {
                            let edge = min(0.45, LessonLens.padX / max(area.width, 1))
                            LinearGradient(
                                stops: [.init(color: .clear, location: 0), .init(color: .clear, location: edge * 0.35), .init(color: .black, location: edge),
                                        .init(color: .black, location: 1 - edge), .init(color: .clear, location: 1 - edge * 0.35), .init(color: .clear, location: 1)],
                                startPoint: .leading, endPoint: .trailing
                            )
                            .frame(width: lensRect.width, height: lensRect.height)
                            .offset(x: -(cut.covers.minX - area.minX) * lens.scale, y: -(cut.covers.minY - area.minY) * lens.scale)
                        }
                        // Likewise above and below: the next row's ascenders are not let in.
                        .mask(alignment: .topLeading) {
                            let edge = min(0.4, LessonLens.padY / max(area.height, 1))
                            LinearGradient(
                                stops: [.init(color: .clear, location: 0), .init(color: .clear, location: edge * 0.35), .init(color: .black, location: edge),
                                        .init(color: .black, location: 1 - edge), .init(color: .clear, location: 1 - edge * 0.35), .init(color: .clear, location: 1)],
                                startPoint: .top, endPoint: .bottom
                            )
                            .frame(width: lensRect.width, height: lensRect.height)
                            .offset(x: -(cut.covers.minX - area.minX) * lens.scale, y: -(cut.covers.minY - area.minY) * lens.scale)
                        }
                }
            }
            .frame(width: lensRect.width, height: lensRect.height, alignment: .topLeading)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1))
            .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
            .offset(x: lensRect.minX, y: lensRect.minY)
        }
        .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        .position(x: frame.midX, y: frame.midY)
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
    }
}

/// One verb drawn at `rect` (in the question's coordinates), in the one accent.
private struct MarkView: View {
    let mark: LessonRun.Mark
    let rect: CGRect
    let frame: CGRect
    var ink: QuestionInkMap?
    /// The question's picture, whose letters a `tint` colours.
    var image: NSImage?

    /// Ink of the question in a box in stage coordinates.
    private var inkIn: ((CGRect) -> Double)? {
        guard let ink, frame.width > 1, frame.height > 1 else { return nil }
        return { box in
            let local = CGRect(x: (box.minX - frame.minX) / frame.width, y: (box.minY - frame.minY) / frame.height,
                               width: box.width / frame.width, height: box.height / frame.height)
            return ink.coverage(of: local)
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let placed = rect.offsetBy(dx: frame.minX, dy: frame.minY)
        switch mark.op {
        case "highlight":
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.accentColor.opacity(0.28))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 1.5))
                .frame(width: placed.width + 8, height: placed.height + 4)
                .position(x: placed.midX, y: placed.midY)
                .transition(.opacity)
        case "underline":
            HandDrawnMark(style: .underline, rect: placed.insetBy(dx: -2, dy: 0), color: .accentColor, delay: 0.05)
        case "tint":
            if let image {
                // The quote's own runs (a mark without them, a box or the closing's words, its box), to their letters' ink.
                QuoteTint(image: image, frame: frame, pieces: LessonEvidence.tintCuts([mark], ink: ink, size: frame.size))
            }
        case "circle":
            if mark.note?.isEmpty == false {
                StepFocusMarks(focus: Self.focus(mark, mark: "circle"), region: placed, bounds: frame, overshoot: 60, inkIn: inkIn)
            } else {
                HandDrawnMark(style: .circle, rect: LessonEvidence.ringBox(for: placed), color: .accentColor, delay: 0.1)
            }
        case "arrow":
            StepFocusMarks(focus: Self.focus(mark, mark: "arrow"), region: placed, bounds: frame, overshoot: 60, inkIn: inkIn)
        case "crossOut":
            StrikeOut(rect: placed)
        default:
            EmptyView()
        }
    }

    private static func focus(_ mark: LessonRun.Mark, mark kind: String) -> ProblemSolution.Focus {
        ProblemSolution.Focus(x: 0, y: 0, w: 0, h: 0, mark: kind, note: mark.note, on: nil)
    }
}

/// A part that does not hold: dimmed, with a line drawn through it as by hand.
private struct StrikeOut: View {
    let rect: CGRect

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.black.opacity(0.35))
                .frame(width: rect.width + 8, height: rect.height + 4)
                .position(x: rect.midX, y: rect.midY)
            // One line through the words, never a cross: the struck part must stay readable.
            Path { path in
                let overhang = max(3, rect.height * 0.15)
                path.move(to: CGPoint(x: rect.minX - overhang, y: rect.midY + rect.height * 0.06))
                path.addLine(to: CGPoint(x: rect.maxX + overhang, y: rect.midY - rect.height * 0.06))
            }
            .trim(from: 0, to: reduceMotion ? 1 : progress)
            .stroke(Color.white, style: StrokeStyle(lineWidth: max(2, min(3, rect.height * 0.14)), lineCap: .round))
            .opacity(reduceMotion ? progress : 1)
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(reduceMotion ? .easeIn(duration: 0.25) : .easeInOut(duration: 0.5).delay(0.15)) { progress = 1 }
        }
    }
}

/// Quoted words coloured in place: the accent poured through the question's own letters inside each
/// run of the quote, so exactly its glyphs turn blue, crisp, with nothing drawn round them. The
/// question's picture leaves the same runs out (`QuoteTintCutout`), so no white edge shows round the blue.
private struct QuoteTint: View {
    let image: NSImage
    /// Where the question is drawn.
    let frame: CGRect
    /// The quote's runs (`LessonEvidence.tintCuts`), in the question's own coordinates.
    let pieces: [CGRect]

    var body: some View {
        // The whole picture, sized as the question draws it, so the blue letters lie exactly on its own.
        Color.accentColor
            .frame(width: frame.width, height: frame.height)
            .mask { Image(nsImage: image).resizable().interpolation(.high) }
            .mask {
                Canvas { context, _ in
                    for piece in pieces { context.fill(Path(piece), with: .color(.black)) }
                }
            }
            .position(x: frame.midX, y: frame.midY)
            .allowsHitTesting(false)
    }
}

/// The question's picture with the runs a `tint` recolours left out (`LessonEvidence.tintCuts`), as a
/// mask: the blue letters stand there alone, with no white edge of the letters under them.
struct QuoteTintCutout: View {
    /// The runs left out, in the picture's own coordinates.
    let cuts: [CGRect]

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            // Cleared, not even-odd: two runs that touch leave both out.
            context.blendMode = .clear
            for cut in cuts { context.fill(Path(cut), with: .color(.black)) }
        }
    }
}

/// A number from the question travelling to the calculation it goes into.
private struct FlyingDatum: View {
    let text: String
    let from: CGRect
    let frame: CGRect
    let cardSlot: CGRect

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    var body: some View {
        let start = CGPoint(x: frame.minX + from.midX, y: frame.minY + from.midY)
        let end = CGPoint(x: cardSlot.minX + 40, y: cardSlot.minY + 24)
        Text(verbatim: text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.accentColor, in: Capsule())
            .fixedSize()
            .position(arrived ? end : start)
            .opacity(arrived ? 0 : 1)
            .allowsHitTesting(false)
            .onAppear {
                if reduceMotion { arrived = true; return }
                withAnimation(.easeInOut(duration: 1.1).delay(0.25)) { arrived = true }
            }
    }
}

private struct CardBackground: ViewModifier {
    let material: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                if material {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.regularMaterial)
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.45)))
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
    }
}

/// The arithmetic the mascot builds up, one line per step.
private struct CalcCard: View {
    let lines: [String]
    let material: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(verbatim: line)
                    .font(.custom("STIXTwoText", size: 21))
                    .foregroundStyle(.white)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .modifier(CardBackground(material: material))
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Two answers to tap, to keep the student in the lesson.
private struct CheckCard: View {
    let check: LessonRun.PendingCheck
    let material: Bool
    let tap: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: check.ask)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
            HStack(spacing: 8) {
                ForEach(Array(check.options.enumerated()), id: \.offset) { index, option in
                    Button { tap(index) } label: {
                        Text(verbatim: option)
                            .font(.system(size: 14, weight: .medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.accentColor.opacity(0.85), in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .modifier(CardBackground(material: material))
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The one-sentence summary, with the idea it turns on underlined.
private struct CaptionCard: View {
    let summary: MascotLesson.Summary
    let material: Bool

    var body: some View {
        Text(attributed)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.white)
            .modifier(CardBackground(material: material))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var attributed: AttributedString {
        var text = AttributedString(summary.say)
        if let key = summary.key, let range = text.range(of: key, options: .caseInsensitive) {
            text[range].underlineStyle = .single
            text[range].underlineColor = NSColor.controlAccentColor
            text[range].foregroundColor = Color.white
            text[range].font = .system(size: 16, weight: .bold)
        }
        return text
    }
}
