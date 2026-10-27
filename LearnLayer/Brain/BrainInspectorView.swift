//
//  BrainInspectorView.swift
//  LearnLayer
//

import SwiftUI

/// The card beside a concept: the questions that were asked, what it links to, and two quiet actions.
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

            Text("\(concept.questionCount) questions")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .padding(.top, 6)

            section("Questions") {
                if concept.questions.isEmpty {
                    Text("No questions yet.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(concept.questions.sorted { $0.daysAgo < $1.daysAgo }.enumerated()), id: \.offset) { index, question in
                            if index > 0 { Rectangle().fill(palette.divider).frame(height: 1) }
                            HStack(alignment: .top, spacing: 9) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: question.title).font(.system(size: 12.5, weight: .medium)).lineLimit(2)
                                    Text(verbatim: question.source).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                Text(MemoryWhen.label(daysAgo: question.daysAgo))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
            }

            if !neighbours.isEmpty {
                section("Linked to") {
                    ChipFlow(spacing: 6) {
                        ForEach(neighbours.prefix(6)) { other in
                            NeighbourChip(concept: other) { onSelect(other) }
                        }
                    }
                }
            }

            Spacer(minLength: 14)
            VStack(spacing: 8) {
                Button {
                    MemoryStore.shared.addStanding("Explain another way.")
                } label: { Label("Explain another way", systemImage: "arrow.triangle.2.circlepath") }
                    .buttonStyle(SettingsButtonStyle(kind: .secondary, fillsWidth: true))
                    .help(Text("The next explanation tries another way. Nothing is sent now."))
                Button { onOpenFolder(concept.subject) } label: { Label("Open in document", systemImage: "folder") }
                    .buttonStyle(SettingsButtonStyle(kind: .prominent, fillsWidth: true))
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

enum MemoryWhen {
    static func label(daysAgo: Int) -> LocalizedStringKey {
        if daysAgo <= 0 { return "Today" }
        if daysAgo == 1 { return "Yesterday" }
        return "Earlier"
    }
}
