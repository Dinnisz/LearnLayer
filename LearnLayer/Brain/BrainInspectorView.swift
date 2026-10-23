//
//  BrainInspectorView.swift
//  LearnLayer
//

import SwiftUI

/// The card that opens beside the map when a node is clicked: topic, mastery, linked exercises,
/// connected topics and the two things you can do next.
struct BrainInspectorView: View {
    let concept: BrainConcept
    let neighbours: [BrainConcept]
    let onSelect: (BrainConcept) -> Void
    let onClose: () -> Void
    let onOpenFolder: (BrainSubject) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(concept.subject.color).frame(width: 9, height: 9)
                Text(verbatim: concept.subject.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                CloseButton(action: onClose)
            }
            Text(verbatim: concept.title)
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 14) {
                ZStack {
                    MasteryRing(value: concept.mastery, color: concept.subject.color, lineWidth: 5)
                    Text(concept.mastery, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 15, weight: .semibold).monospacedDigit())
                }
                .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(concept.state.title).font(.system(size: 13, weight: .semibold))
                    Text("\(concept.practice) exercises done")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 16)

            if concept.practice > 0 {
                section("Last weeks") {
                    MasterySparkline(values: concept.history, color: concept.subject.color)
                        .frame(height: 56)
                }
            }

            section("Linked exercises") {
                if concept.exercises.isEmpty {
                    Text("No exercises linked yet.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(concept.exercises.prefix(3).enumerated()), id: \.offset) { index, exercise in
                            if index > 0 { Rectangle().fill(palette.divider).frame(height: 1) }
                            HStack(alignment: .top, spacing: 9) {
                                Image(systemName: exercise.solved ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 13))
                                    .foregroundStyle(exercise.solved ? Color.accentColor : Color.secondary.opacity(0.7))
                                    .padding(.top, 1)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: exercise.title).font(.system(size: 12.5, weight: .medium)).lineLimit(2)
                                    Text(verbatim: exercise.source).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
            }

            if !neighbours.isEmpty {
                section("Connected concepts") {
                    ChipFlow(spacing: 6) {
                        ForEach(neighbours.prefix(6)) { other in
                            NeighbourChip(concept: other) { onSelect(other) }
                        }
                    }
                }
            }

            Spacer(minLength: 14)
            VStack(spacing: 8) {
                Button {} label: { Label("Review now", systemImage: "arrow.clockwise") }
                    .buttonStyle(SettingsButtonStyle(kind: .prominent, fillsWidth: true))
                    .disabled(concept.practice == 0)
                    .help(Text("Reviews are not connected in this prototype."))
                Button { onOpenFolder(concept.subject) } label: { Label("Open in topic", systemImage: "folder") }
                    .buttonStyle(SettingsButtonStyle(kind: .secondary, fillsWidth: true))
            }
        }
        .padding(18)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            shape.fill(.ultraThinMaterial)
                .overlay { shape.fill(scheme == .dark ? Color.black.opacity(0.22) : Color.white.opacity(0.35)) }
                .overlay { shape.strokeBorder(palette.cardBorderHover, lineWidth: 1) }
                .shadow(color: palette.shadow, radius: 24, y: 10)
        }
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.top, 20)
    }
}

private struct CloseButton: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(hovering ? Color.primary : Color.secondary)
                .frame(width: 22, height: 22)
                .background(hovering ? Color.primary.opacity(0.1) : .clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(CardPressStyle(scale: 0.9))
        .onHover { hovering = $0 }
        .animation(BrainMetrics.quick, value: hovering)
        .help(Text("Close (Esc)"))
        .accessibilityLabel(Text("Close"))
    }
}

private struct NeighbourChip: View {
    let concept: BrainConcept
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        Button(action: action) {
            HStack(spacing: 5) {
                Circle().fill(concept.subject.color).frame(width: 6, height: 6)
                Text(verbatim: concept.title).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(hovering ? palette.cardBorder : palette.fieldFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(CardPressStyle(scale: 0.95))
        .onHover { hovering = $0 }
        .animation(BrainMetrics.quick, value: hovering)
    }
}

/// Chips that wrap onto new lines.
struct ChipFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? 280, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (i, origin) in result.origins.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (CGSize(width: maxX, height: y + rowHeight), origins)
    }
}

/// Mastery over the last weeks, drawn like a pen stroke the first time it appears.
private struct MasterySparkline: View {
    let values: [Double]
    let color: Color
    @State private var progress = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let points = values.enumerated().map { i, v in
                CGPoint(
                    x: proxy.size.width * CGFloat(i) / CGFloat(max(values.count - 1, 1)),
                    y: proxy.size.height * (1 - 0.08 - 0.84 * CGFloat(v))
                )
            }
            ZStack {
                Path { p in
                    guard let first = points.first, let last = points.last else { return }
                    p.move(to: CGPoint(x: first.x, y: proxy.size.height))
                    p.addLine(to: first)
                    for q in points.dropFirst() { p.addLine(to: q) }
                    p.addLine(to: CGPoint(x: last.x, y: proxy.size.height))
                    p.closeSubpath()
                }
                .fill(color.opacity(0.14))
                .mask(alignment: .leading) { Rectangle().frame(width: proxy.size.width * progress) }
                Path { p in
                    guard let first = points.first else { return }
                    p.move(to: first)
                    for q in points.dropFirst() { p.addLine(to: q) }
                }
                .trim(from: 0, to: progress)
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let last = points.last {
                    Circle().fill(color).frame(width: 7, height: 7)
                        .position(last)
                        .opacity(progress >= 1 ? 1 : 0)
                }
            }
        }
        .onAppear {
            if reduceMotion { progress = 1 } else { withAnimation(.easeOut(duration: 0.8).delay(0.2)) { progress = 1 } }
        }
        .accessibilityHidden(true)
    }
}
