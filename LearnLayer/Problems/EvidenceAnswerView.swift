//
//  EvidenceAnswerView.swift
//  LearnLayer
//

import SwiftUI

/// Room the answer text keeps free for the tutor mascot, which rests at the bottom-right
/// of the stage. The side inset keeps lines from running under it while they scroll past;
/// the bottom one clears the end of the content.
enum MascotClearance {
    static let trailing: CGFloat = 88
    static let bottom: CGFloat = 72
}

/// A text answer built from the passage: a marker sweeps across each quote in
/// turn, its key point flies into a list beside it once, then the answer's
/// paragraphs appear, each marked with the points it uses. Hovering a point
/// brightens its quote once. With Reduce Motion everything is simply there.
struct EvidenceAnswerView: View {
    let answer: EvidenceAnswer
    /// The passage's column, beside the points and the answer; nil stacks them.
    let columnWidth: CGFloat?
    /// The stage check: a fixed moment of the sequence instead of playing it.
    var frozen: Moment?

    /// How far the sequence has got.
    struct Moment: Equatable {
        /// Quotes fully marked.
        var marked: Int
        /// How much of the next quote is marked (0–1).
        var marking: Double
        /// Key points in the list.
        var flown: Int
        var showsAnswer: Bool
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var flight
    @State private var moment = Moment(marked: 0, marking: 0, flown: 0, showsAnswer: false)
    @State private var hovered: Int?
    @State private var pulse = false
    /// The quote whose point is flying across, so the flight runs once and then stops.
    @State private var flying: Int?
    /// The passage this view already played, so a refresh doesn't play it again.
    @State private var playedFor: EvidenceAnswer?

    private var now: Moment { frozen ?? moment }
    private var marker: Color { Color.yellow.opacity(0.38) }

    var body: some View {
        Group {
            if let columnWidth {
                HStack(alignment: .top, spacing: 32) {
                    passage.frame(width: columnWidth, alignment: .topLeading)
                    VStack(alignment: .leading, spacing: 18) {
                        keyPoints
                        paragraphs
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.trailing, MascotClearance.trailing)
                    .padding(.bottom, MascotClearance.bottom)
                }
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    passage
                    keyPoints
                    paragraphs
                }
                .padding(.trailing, MascotClearance.trailing)
                .padding(.bottom, MascotClearance.bottom)
            }
        }
        .task(id: answer) { await play() }
    }

    // MARK: The sequence

    private func play() async {
        guard frozen == nil else { return }
        if playedFor == answer { return }
        playedFor = answer
        let count = answer.located.count
        if reduceMotion {
            moment = Moment(marked: count, marking: 0, flown: count, showsAnswer: true)
            return
        }
        moment = Moment(marked: 0, marking: 0, flown: 0, showsAnswer: false)
        try? await Task.sleep(for: .seconds(0.4))
        for index in 0..<count {
            guard !Task.isCancelled else { return }
            // The marker runs along the quote, about as fast as it is read.
            let length = answer.located[index].range.count
            let frames = max(12, min(48, length / 3))
            let duration = min(1.6, max(0.6, Double(length) * 0.018))
            for frame in 1...frames {
                guard !Task.isCancelled else { return }
                moment.marking = Double(frame) / Double(frames)
                try? await Task.sleep(for: .seconds(duration / Double(frames)))
            }
            moment.marked = index + 1
            moment.marking = 0
            try? await Task.sleep(for: .seconds(0.25))
            guard !Task.isCancelled else { return }
            // One frame with the point in place, then it flies across once.
            flying = answer.located[index].index
            try? await Task.sleep(for: .seconds(0.05))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) { moment.flown = index + 1 }
            try? await Task.sleep(for: .seconds(0.55))
            flying = nil
        }
        withAnimation(.easeOut(duration: 0.4)) { moment.showsAnswer = true }
    }

    // MARK: The passage

    private var passage: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(answer.chunks.enumerated()), id: \.offset) { number, chunk in
                if number > 0 {
                    Text(verbatim: "[…]").font(.system(size: 13)).foregroundStyle(.white.opacity(0.45))
                }
                // Where the piece comes from ("Documento 2"), from its first quote's source.
                if let source = answer.located.first(where: { $0.chunk == number })?.evidence.source,
                   let name = source.split(separator: ",").first.map(String.init), !name.isEmpty,
                   answer.chunks.count > 1 {
                    Text(verbatim: name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Text(attributed(chunk, number: number))
                    .font(.system(size: 15))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            launchpad
        }
    }

    /// The piece with the exam's line numbers and the marker over the parts of
    /// quotes reached so far.
    private func attributed(_ chunk: PassageChunk, number: Int) -> AttributedString {
        var text = AttributedString(chunk.text)
        let length = chunk.text.count
        for (position, item) in answer.located.enumerated() where item.chunk == number {
            let reached: Double = position < now.marked ? 1 : (position == now.marked ? now.marking : 0)
            guard reached > 0 else { continue }
            let end = min(length, item.range.lowerBound + Int((Double(item.range.count) * reached).rounded()))
            guard item.range.lowerBound < end else { continue }
            let from = text.index(text.startIndex, offsetByCharacters: item.range.lowerBound)
            let to = text.index(text.startIndex, offsetByCharacters: end)
            text[from..<to].backgroundColor = hovered == item.index && pulse ? Color.yellow.opacity(0.7) : marker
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
        return text
    }

    /// The key point about to fly, waiting under the passage.
    @ViewBuilder
    private var launchpad: some View {
        let next = now.flown
        if next < answer.located.count, next < now.marked {
            flyingChip(answer.located[next], number: next + 1, source: true)
        }
    }

    // MARK: Key points

    private var keyPoints: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Key points")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            ForEach(Array(answer.located.prefix(now.flown).enumerated()), id: \.element.index) { number, item in
                VStack(alignment: .leading, spacing: 4) {
                    flyingChip(item, number: number + 1, source: false)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: item.evidence.why)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                        if let source = item.evidence.source, !source.isEmpty {
                            Text(verbatim: source).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                        }
                    }
                    .padding(.leading, 12)
                }
                .onHover { inside in
                    if inside {
                        guard hovered != item.index else { return }
                        hovered = item.index
                        guard !reduceMotion else { return }
                        pulse = true
                        withAnimation(.easeInOut(duration: 0.45).delay(0.35)) { pulse = false }
                    } else if hovered == item.index {
                        hovered = nil
                        pulse = false
                    }
                }
            }
        }
    }

    /// The chip, matched to its landing spot only while it is the one in flight.
    @ViewBuilder
    private func flyingChip(_ item: LocatedEvidence, number: Int, source: Bool) -> some View {
        let view = chip(item, number: number)
        if flying == item.index {
            view.matchedGeometryEffect(id: item.index, in: flight, isSource: source)
        } else {
            view
        }
    }

    private func chip(_ item: LocatedEvidence, number: Int) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: "\(number)")
                .font(.system(size: 11, weight: .bold).monospacedDigit())
                .frame(width: 18, height: 18)
                .background(Circle().fill(Color.yellow.opacity(0.75)))
                .foregroundStyle(.black)
            Text(verbatim: item.evidence.point)
                .font(.system(size: 14, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.1)))
        .frame(maxWidth: 300, alignment: .leading)
    }

    // MARK: The answer

    @ViewBuilder
    private var paragraphs: some View {
        if now.showsAnswer {
            VStack(alignment: .leading, spacing: 10) {
                Text("Answer")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                ForEach(Array(answer.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: paragraph.text)
                            .font(.system(size: 15))
                            .fixedSize(horizontal: false, vertical: true)
                        // Which key points this paragraph uses.
                        HStack(spacing: 3) {
                            ForEach(paragraph.uses.compactMap(listNumber), id: \.self) { number in
                                Text(verbatim: "\(number)")
                                    .font(.system(size: 9, weight: .bold).monospacedDigit())
                                    .frame(width: 14, height: 14)
                                    .background(Circle().fill(Color.yellow.opacity(0.75)))
                                    .foregroundStyle(.black)
                            }
                        }
                    }
                }
            }
            .transition(.opacity)
        }
    }

    /// The number a piece of evidence has in the key points list.
    private func listNumber(_ evidenceIndex: Int) -> Int? {
        answer.located.firstIndex { $0.index == evidenceIndex }.map { $0 + 1 }
    }
}
