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

    var size: CGSize { CGSize(width: (region.width + 16) * scale, height: (region.height + 3) * scale) }

    /// How big to enlarge `region` in a question drawn in `bounds`: its width up to about half of the
    /// question's, but between 1.5 and 2.6 times, and never more than fits.
    static func make(region: CGRect, in bounds: CGSize) -> LessonLens {
        let fits = min((bounds.width - 12) / max(region.width + 16, 1), (bounds.height - 8) / max(region.height + 3, 1))
        let wanted = 0.8 * bounds.width / max(region.width, 1)
        let scale = max(1, min(2.4, max(1.8, wanted), fits))
        let half = CGSize(width: (region.width + 16) * scale / 2, height: (region.height + 3) * scale / 2)
        // Kept inside the question, so it grows toward the room there is.
        let x = min(max(region.midX, half.width + 4), max(half.width + 4, bounds.width - half.width - 4))
        let y = min(max(region.midY, half.height + 2), max(half.height + 2, bounds.height - half.height - 2))
        return LessonLens(region: region, scale: scale, center: CGPoint(x: x, y: y))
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

    @Environment(\.mascotController) private var mascotController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let marks = run.marks
        let size = frame.size
        let absolute: (CGRect) -> CGRect = { share in
            CGRect(x: share.minX * size.width, y: share.minY * size.height, width: share.width * size.width, height: share.height * size.height)
        }
        let lens = run.zoom.map { LessonLens.make(region: absolute($0.rect), in: size) }
        ZStack(alignment: .topLeading) {
            if let lens {
                Dim(hole: lens.region, bounds: size, lens: lens, reduceMotion: reduceMotion)
                    .frame(width: size.width, height: size.height)
                    .position(x: frame.midX, y: frame.midY)
                LensView(image: image, frame: frame, lens: lens)
            }
            ForEach(marks) { mark in
                if mark.op != "zoom", mark.op != "point" {
                    let rect = absolute(mark.rect)
                    MarkView(mark: mark, rect: lens?.placed(rect) ?? rect, frame: frame)
                        .id(mark.id)
                }
            }
            if let flight = run.flight, !run.calcLines.isEmpty {
                FlyingDatum(text: flight.text, from: absolute(flight.from), frame: frame, cardSlot: cardFrame)
                    .id(flight.id)
            }
            card
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(run.check != nil)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.86), value: run.beat)
        .onChange(of: run.primary, initial: true) { _, share in report(share.map(absolute)) }
        .onDisappear { mascotController?.setDataFocus(nil) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(run.saying)
    }

    /// The card under the question that holds the arithmetic, the check or the closing sentence.
    private var cardFrame: CGRect {
        let width: CGFloat = 320
        // Beside the question when the stage has room there (clear of the mascot's lane), else under it.
        let right = frame.maxX + 150
        if bounds.width > 0, right + width <= bounds.width * 0.66 {
            return CGRect(x: right, y: frame.minY + 8, width: width, height: 60)
        }
        return CGRect(x: frame.minX, y: frame.maxY + 14, width: min(max(frame.width, 280), 460), height: 60)
    }

    @ViewBuilder private var card: some View {
        if let check = run.check {
            CheckCard(check: check, material: !reduceTransparency) { run.answerCheck($0) }
                .frame(width: cardFrame.width, alignment: .leading)
                .offset(x: cardFrame.minX, y: cardFrame.minY)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
        } else if let closing = run.closing {
            CaptionCard(summary: closing, material: !reduceTransparency)
                .frame(width: cardFrame.width, alignment: .leading)
                .offset(x: cardFrame.minX, y: cardFrame.minY)
                .transition(.opacity)
        } else if !run.calcLines.isEmpty {
            CalcCard(lines: run.calcLines, material: !reduceTransparency)
                .frame(width: cardFrame.width, alignment: .leading)
                .offset(x: cardFrame.minX, y: cardFrame.minY)
                .transition(.opacity)
        }
    }

    /// Tells the mascot where to wait: beside the thing this beat is about, level with it.
    private func report(_ region: CGRect?) {
        guard let mascotController else { return }
        guard let region else {
            mascotController.setDataFocus(nil)
            return
        }
        let line = region.offsetBy(dx: frame.minX, dy: frame.minY)
        let spot = MascotGuide.spot(beside: line, text: frame, bounds: bounds, bodySize: VoiceMascot.size)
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
                    .compositingGroup()
            }
            .transition(.opacity)
    }
}

/// The enlarged part: the same ink, larger, in a lifted rounded lens with the accent's edge.
private struct LensView: View {
    let image: NSImage
    let frame: CGRect
    let lens: LessonLens

    var body: some View {
        let lensRect = CGRect(
            x: lens.center.x - lens.size.width / 2, y: lens.center.y - lens.size.height / 2, width: lens.size.width, height: lens.size.height
        )
        let anchor = UnitPoint(x: lens.region.midX / max(frame.width, 1), y: lens.region.midY / max(frame.height, 1))
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.black.opacity(0.92))
                .frame(width: lensRect.width, height: lensRect.height)
                .offset(x: lensRect.minX, y: lensRect.minY)
                .shadow(color: .black.opacity(0.5), radius: 10, y: 3)
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: frame.width, height: frame.height)
                .scaleEffect(lens.scale, anchor: anchor)
                .offset(x: lens.center.x - lens.region.midX, y: lens.center.y - lens.region.midY)
                .mask(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .frame(width: lensRect.width, height: lensRect.height)
                        .offset(x: lensRect.minX, y: lensRect.minY)
                }
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1.5)
                .frame(width: lensRect.width, height: lensRect.height)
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
                StepFocusMarks(focus: Self.focus(mark, mark: "circle"), region: placed, bounds: frame)
            } else {
                HandDrawnMark(style: .circle, rect: placed.insetBy(dx: -6, dy: -4), color: .accentColor, delay: 0.1)
            }
        case "arrow":
            StepFocusMarks(focus: Self.focus(mark, mark: "arrow"), region: placed, bounds: frame)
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
                .fill(Color.black.opacity(0.5))
                .frame(width: rect.width + 8, height: rect.height + 4)
                .position(x: rect.midX, y: rect.midY)
            Path { path in
                if rect.width / max(rect.height, 1) > 2.6 {
                    path.move(to: CGPoint(x: rect.minX - 3, y: rect.midY + 1.5))
                    path.addLine(to: CGPoint(x: rect.maxX + 3, y: rect.midY - 1.5))
                } else {
                    path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                    path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
                    path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                }
            }
            .trim(from: 0, to: reduceMotion ? 1 : progress)
            .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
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
                    .font(.system(size: 17, weight: .medium, design: .rounded))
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
