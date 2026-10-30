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

    /// `rect` as it looks when it lies in the enlarged part, else as it is.
    func placed(_ rect: CGRect) -> CGRect {
        guard rect.intersects(region.insetBy(dx: -6, dy: -4)) else { return rect }
        return CGRect(
            x: center.x + (rect.minX - region.midX) * scale, y: center.y + (rect.minY - region.midY) * scale,
            width: rect.width * scale, height: rect.height * scale
        )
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

    var body: some View {
        let marks = run.marks
        let size = frame.size
        let absolute: (CGRect) -> CGRect = { share in
            CGRect(x: share.minX * size.width, y: share.minY * size.height, width: share.width * size.width, height: share.height * size.height)
        }
        let stage = CGRect(x: -frame.minX, y: -frame.minY, width: bounds.width, height: bounds.height)
        let taken = occupied.map { $0.offsetBy(dx: -frame.minX, dy: -frame.minY).insetBy(dx: -10, dy: -10) }
        // A lens that would still touch the question's own content, or any other, is left out: the
        // part is then marked where it stands, never covered.
        let lens = run.zoom.map { LessonLens.make(region: absolute($0.rect), in: size, room: lensRoom).clamped(to: stage) }
            .flatMap { lens in taken.contains { $0.intersects(lens.rect) } ? nil : lens }
        ZStack(alignment: .topLeading) {
            if let lens {
                Dim(hole: lens.region, bounds: size, lens: lens, reduceMotion: reduceMotion)
                    .frame(width: size.width, height: size.height)
                    .position(x: frame.midX, y: frame.midY)
                LensView(image: image, frame: frame, lens: lens, sharp: sharp)
            }
            ForEach(marks) { mark in
                if mark.op != "zoom", mark.op != "point", mark.onStatement, let statement, let statementImage {
                    let share = mark.rect
                    let rect = CGRect(x: share.minX * statement.width, y: share.minY * statement.height, width: share.width * statement.width, height: share.height * statement.height)
                    MarkView(mark: mark, rect: rect, frame: statement, ink: Self.inkMap(of: statementImage))
                        .id(mark.id)
                } else if mark.op != "zoom", mark.op != "point", !mark.onStatement {
                    let rect = absolute(mark.rect)
                    MarkView(mark: mark, rect: lens?.placed(rect) ?? rect, frame: frame, ink: Self.inkMap(of: image))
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
                .offset(x: slot.minX, y: max(0, slot.minY - (lens?.detached == true ? 0 : 22)))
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
        // Beside the enlarged part when it stands apart from the question, so it is never covered.
        let stands = lens.flatMap { $0.detached ? $0.rect : nil } ?? region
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

/// The question dims, except the part being enlarged.
private struct Dim: View {
    let hole: CGRect
    let bounds: CGSize
    let lens: LessonLens
    let reduceMotion: Bool

    var body: some View {
        Rectangle()
            .fill(Color.black.opacity(0.55))
            .mask {
                Rectangle()
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .frame(width: lens.size.width, height: lens.size.height)
                            .position(lens.center)
                            .blendMode(.destinationOut)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .frame(width: hole.width + 8, height: hole.height + 4)
                            .position(x: hole.midX, y: hole.midY)
                            .blendMode(.destinationOut)
                    }
                    .compositingGroup()
            }
            .transition(.opacity)
    }
}

/// The enlarged part: the same ink, cropped to the part and drawn larger in a lifted rounded lens
/// with the accent's edge. Beside the question, a thin line ties it to where it came from.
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
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        ZStack(alignment: .topLeading) {
            if lens.detached {
                Path { path in
                    // From the question's edge, not from the part: a line from the part would run
                    // through the words that sit to its right on the same row.
                    let start = max(lens.region.maxX + 4, frame.width + 2)
                    path.move(to: CGPoint(x: start, y: lens.region.midY))
                    path.addLine(to: CGPoint(x: lensRect.minX, y: lensRect.midY))
                }
                .stroke(Color.accentColor.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 5]))
            }
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.92)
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
            .overlay(shape.strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.5), radius: 10, y: 3)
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
        case "circle":
            if mark.note?.isEmpty == false {
                StepFocusMarks(focus: Self.focus(mark, mark: "circle"), region: placed, bounds: frame, overshoot: 60, inkIn: inkIn)
            } else {
                HandDrawnMark(style: .circle, rect: placed.insetBy(dx: -min(3.5, max(1.5, placed.width * 0.035)), dy: -3), color: .accentColor, delay: 0.1)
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
