//
//  FolderDetailView.swift
//  LearnLayer
//

import SwiftUI

enum BrainKindFilter: Hashable, Sendable {
    case all, kind(BrainDocumentKind)
}

/// One folder opened: breadcrumb, header, filters and a grid of its documents.
struct FolderDetailView: View {
    let subject: BrainSubject
    @Bindable var nav: BrainNavigator
    let space: Namespace.ID
    @State private var query = ""
    @State private var sort = BrainSort.recent
    @State private var filter = BrainKindFilter.all
    @State private var selected: String?
    @State private var entered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var all: [BrainDocument] { BrainSampleData.documents(in: subject) }

    private var documents: [BrainDocument] {
        let matches = all.filter { doc in
            (query.isEmpty || doc.title.localizedStandardContains(query) || doc.detail.localizedStandardContains(query))
                && (filter == .all || filter == .kind(doc.kind))
        }
        switch sort {
        case .recent: return matches.sorted { $0.addedDaysAgo < $1.addedDaysAgo }
        case .name: return matches.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
        case .due: return matches.sorted { $0.cardsDue > $1.cardsDue }
        }
    }

    var body: some View {
        let summary = BrainSampleData.summary(of: subject)
        VStack(alignment: .leading, spacing: 0) {
            breadcrumb
                .padding(.horizontal, BrainMetrics.pagePadding)
                .padding(.top, 38)
                .padding(.bottom, 18)
            header(summary)
                .padding(.horizontal, BrainMetrics.pagePadding)
                .padding(.bottom, 20)
            if !all.isEmpty { controls.padding(.horizontal, BrainMetrics.pagePadding).padding(.bottom, 18) }

            if all.isEmpty {
                BrainEmptyState(
                    helper: .eco,
                    title: "Nothing here yet",
                    message: "Drop a PDF on this window. Exams you solve show up here with their exercises and review cards.",
                    actionTitle: "Add a PDF…",
                    dropZone: true
                )
            } else if documents.isEmpty {
                BrainEmptyState(
                    helper: .lupa,
                    title: query.isEmpty ? "No documents of this kind" : "No document matches “\(query)”",
                    message: "Try another word, or show everything in this folder.",
                    actionTitle: "Show all"
                ) { query = ""; filter = .all }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 178, maximum: 230), spacing: 20, alignment: .top)], spacing: 26) {
                        ForEach(Array(documents.enumerated()), id: \.element.id) { index, doc in
                            DocumentCard(doc: doc, isSelected: selected == doc.id) {
                                withAnimation(BrainMetrics.quick) { selected = selected == doc.id ? nil : doc.id }
                            }
                            .opacity(entered ? 1 : 0)
                            .offset(y: entered || reduceMotion ? 0 : 10)
                            .animation(.spring(response: 0.42, dampingFraction: 0.86).delay(reduceMotion ? 0 : Double(min(index, 10)) * 0.04), value: entered)
                        }
                    }
                    .padding(.horizontal, BrainMetrics.pagePadding)
                    .padding(.top, 6)
                    .padding(.bottom, 36)
                    .animation(reduceMotion ? nil : BrainMetrics.spring, value: documents.map(\.id))
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear { entered = true }
    }

    private var breadcrumb: some View {
        HStack(spacing: 6) {
            BreadcrumbButton { withAnimation(BrainMetrics.spring) { nav.openFolder = nil } }
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(verbatim: subject.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private func header(_ summary: BrainSampleData.FolderSummary) -> some View {
        HStack(alignment: .center, spacing: 16) {
            SubjectBadge(subject: subject, size: 48)
                .matchedGeometryEffect(id: "badge-\(subject.id)", in: space)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(verbatim: subject.name)
                        .font(.system(size: 22, weight: .semibold))
                        .tracking(-0.3)
                        .accessibilityAddTraits(.isHeader)
                    DevelopmentBadge()
                }
                Group {
                    if all.isEmpty { Text("Empty folder") }
                    else { Text("\(summary.documents) documents · \(summary.exercises) exercises · \(summary.cardsDue) cards to review") }
                }
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            if !all.isEmpty {
                HStack(spacing: 10) {
                    ZStack {
                        MasteryRing(value: summary.mastery, color: subject.color, lineWidth: 3.5)
                        Text(summary.mastery, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    }
                    .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Mastery").font(.system(size: 12, weight: .medium))
                        Text("across all exercises").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            BrainSegmented(
                options: [(BrainKindFilter.all, "All"), (.kind(.exam), "Exams"), (.kind(.worksheet), "Worksheets"), (.kind(.notes), "Notes")],
                selection: $filter
            )
            Spacer()
            BrainSearchField(text: $query, prompt: "Search documents", width: 210)
            BrainSegmented(options: [(BrainSort.recent, "Recent"), (.name, "Name"), (.due, "To review")], selection: $sort)
            Button {} label: { Label("Add PDF", systemImage: "plus") }
                .buttonStyle(.settings)
                .help(Text("Adding PDFs is not available in this prototype."))
        }
    }
}

private struct BreadcrumbButton: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold))
                Text("Folders").font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(hovering ? Color.accentColor : Color.secondary)
            .padding(.vertical, 3)
            .padding(.horizontal, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(BrainMetrics.quick, value: hovering)
        .keyboardShortcut("[", modifiers: .command)
        .help(Text("Back to folders (Esc)"))
    }
}

// MARK: - Document card

struct DocumentCard: View {
    let doc: BrainDocument
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        let lift = hovering && !reduceMotion
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(doc.subject.color.opacity(scheme == .dark ? 0.11 : 0.12))
                    PageThumbnail(subject: doc.subject, kind: doc.kind, seed: doc.id.stableSeed)
                        .padding(.horizontal, 22)
                        .padding(.top, 18)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .shadow(color: .black.opacity(lift ? 0.3 : 0.18), radius: lift ? 10 : 4, y: lift ? 6 : 2)
                        .rotationEffect(.degrees(lift ? -1.2 : 0), anchor: .bottom)
                        .offset(y: lift ? -2 : 0)
                }
                .aspectRatio(0.86, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: doc.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: doc.detail)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(minHeight: 50, alignment: .topLeading)
                HStack(spacing: 6) {
                    CountPill(text: Text(doc.kind.title))
                    CountPill(text: Text("\(doc.exercises) exercises"))
                    if doc.cardsDue > 0 { CountPill(text: Text(verbatim: "\(doc.cardsDue)"), filled: true) }
                }
                .lineLimit(1)
                ProgressBar(value: doc.mastery, color: doc.subject.color)
            }
            .padding(10)
            .background {
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                shape.fill(hovering || isSelected ? palette.cardFillHover : palette.cardFill)
                    .overlay {
                        shape.strokeBorder(
                            isSelected ? Color.accentColor : (hovering ? palette.cardBorderHover : palette.cardBorder),
                            lineWidth: isSelected ? 1.5 : 1
                        )
                    }
            }
            .shadow(color: palette.shadow.opacity(lift ? 0.8 : 0), radius: 14, y: 8)
            .offset(y: lift ? -2 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: hovering)
            .contentShape(Rectangle())
        }
        .buttonStyle(CardPressStyle())
        .onHover { hovering = $0 }
        .accessibilityLabel(Text(verbatim: doc.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct ProgressBar: View {
    let value: Double
    var color: Color
    @Environment(\.colorScheme) private var scheme
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(BrainPalette(scheme: scheme).fieldFill.opacity(1.5))
                Capsule().fill(color).frame(width: max(4, proxy.size.width * shown))
            }
        }
        .frame(height: 4)
        .onAppear {
            if reduceMotion { shown = value } else { withAnimation(.easeOut(duration: 0.6).delay(0.15)) { shown = value } }
        }
        .accessibilityElement()
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}
