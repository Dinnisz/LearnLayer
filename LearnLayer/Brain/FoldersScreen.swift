//
//  FoldersScreen.swift
//  LearnLayer
//

import SwiftUI

enum BrainSort: String, CaseIterable, Hashable, Sendable {
    case recent, name, due
}

/// Disciplinas: the library of subject folders, and a folder opened into its documents.
struct FoldersScreen: View {
    @Bindable var nav: BrainNavigator
    @Namespace private var folderSpace

    var body: some View {
        ZStack {
            if let subject = nav.openFolder {
                FolderDetailView(subject: subject, nav: nav, space: folderSpace)
                    .transition(.opacity.combined(with: .offset(y: 8)))
            } else {
                FoldersLibraryView(nav: nav, space: folderSpace)
                    .transition(.opacity.combined(with: .scale(scale: 0.985)))
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Page header shared by both

struct BrainPageHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    let subtitle: Text
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(title)
                        .font(.system(size: 22, weight: .semibold))
                        .tracking(-0.3)
                        .accessibilityAddTraits(.isHeader)
                    DevelopmentBadge()
                }
                subtitle
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            trailing
        }
    }
}

// MARK: - Library

struct FoldersLibraryView: View {
    @Bindable var nav: BrainNavigator
    let space: Namespace.ID
    @State private var query = ""
    @State private var sort = BrainSort.recent
    @State private var entered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var folders: [BrainSubject] {
        let matches = BrainSubject.allCases.filter { query.isEmpty || $0.name.localizedStandardContains(query) }
        switch sort {
        case .recent: return matches.sorted { BrainSampleData.summary(of: $0).lastOpenedDaysAgo < BrainSampleData.summary(of: $1).lastOpenedDaysAgo }
        case .name: return matches.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        case .due: return matches.sorted { BrainSampleData.summary(of: $0).cardsDue > BrainSampleData.summary(of: $1).cardsDue }
        }
    }

    private var totalDue: Int { BrainSubject.allCases.reduce(0) { $0 + BrainSampleData.summary(of: $1).cardsDue } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrainPageHeader(
                title: "Folders",
                subtitle: Text("\(BrainSubject.allCases.count) folders · \(totalDue) cards to review")
            ) {
                HStack(spacing: 10) {
                    BrainSearchField(text: $query, prompt: "Search folders", width: 200)
                    BrainSegmented(
                        options: [(BrainSort.recent, "Recent"), (.name, "Name"), (.due, "To review")],
                        selection: $sort
                    )
                    Button {} label: { Label("New folder", systemImage: "plus") }
                        .buttonStyle(.settingsProminent)
                        .help(Text("Folders cannot be created yet."))
                }
            }
            .padding(.horizontal, BrainMetrics.pagePadding)
            .padding(.top, 40)
            .padding(.bottom, 22)

            if folders.isEmpty {
                BrainEmptyState(
                    helper: .lupa,
                    title: "No folder matches “\(query)”",
                    message: "Try a subject name, like Matemática or Filosofia.",
                    actionTitle: "Clear search"
                ) { query = "" }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 236, maximum: 330), spacing: 20, alignment: .top)], spacing: 22) {
                        ForEach(Array(folders.enumerated()), id: \.element.id) { index, subject in
                            FolderCard(subject: subject, space: space) {
                                withAnimation(BrainMetrics.spring) { nav.open(folder: subject) }
                            }
                            .opacity(entered ? 1 : 0)
                            .offset(y: entered || reduceMotion ? 0 : 12)
                            .animation(.spring(response: 0.45, dampingFraction: 0.86).delay(reduceMotion ? 0 : Double(index) * 0.045), value: entered)
                        }
                    }
                    .padding(.horizontal, BrainMetrics.pagePadding)
                    .padding(.top, 4)
                    .padding(.bottom, 36)
                    .animation(reduceMotion ? nil : BrainMetrics.spring, value: folders.map(\.id))
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear { entered = true }
    }
}

// MARK: - Folder card

struct FolderCard: View {
    let subject: BrainSubject
    let space: Namespace.ID
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        let summary = BrainSampleData.summary(of: subject)
        let docs = BrainSampleData.documents(in: subject)
        let lift = hovering && !reduceMotion
        Button(action: action) {
            ZStack(alignment: .bottom) {
                // Back panel with the tab.
                FolderBackShape()
                    .fill(subject.color.opacity(scheme == .dark ? 0.34 : 0.62))
                    .overlay { FolderBackShape().strokeBorder(Color.white.opacity(scheme == .dark ? 0.10 : 0.35), lineWidth: 1) }

                // Pages peeking out of the folder.
                GeometryReader { proxy in
                    let w = proxy.size.width, h = proxy.size.height
                    ZStack {
                        ForEach(Array(docs.prefix(3).enumerated().reversed()), id: \.element.id) { index, doc in
                            PageThumbnail(subject: subject, kind: doc.kind, seed: doc.id.stableSeed)
                                .frame(width: w * 0.46)
                                .rotationEffect(.degrees(pageAngle(index, lift: lift)), anchor: .bottom)
                                .offset(x: pageOffset(index, width: w, lift: lift), y: h * 0.06 - (lift ? CGFloat(14 - index * 2) : CGFloat(0)) + CGFloat(index) * 5)
                                .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                        }
                    }
                    .frame(width: w, height: h, alignment: .top)
                    .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.72), value: hovering)
                }
                .padding(.top, 20)
                .clipped()

                // Front panel with the facts.
                front(palette, summary: summary)
            }
            .aspectRatio(1.24, contentMode: .fit)
            .shadow(color: palette.shadow.opacity(lift ? 1 : 0.5), radius: lift ? 18 : 6, y: lift ? 10 : 3)
            .offset(y: lift ? -3 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.8), value: hovering)
            .contentShape(Rectangle())
        }
        .buttonStyle(CardPressStyle(scale: 0.98))
        .onHover { hovering = $0 }
        .accessibilityLabel(Text(verbatim: subject.name))
        .accessibilityHint(Text("Opens the folder"))
    }

    private func pageAngle(_ index: Int, lift: Bool) -> Double {
        let base: [Double] = [-3, 2.5, 7]
        let open: [Double] = [-7, 3, 12]
        return lift ? open[index] : base[index]
    }

    private func pageOffset(_ index: Int, width: CGFloat, lift: Bool) -> CGFloat {
        let base: [CGFloat] = [-0.12, 0.02, 0.15]
        let open: [CGFloat] = [-0.17, 0.02, 0.2]
        return width * (lift ? open[index] : base[index])
    }

    private func front(_ palette: BrainPalette, summary: BrainSampleData.FolderSummary) -> some View {
        let isEmpty = summary.documents == 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                SubjectBadge(subject: subject, size: 28)
                    .matchedGeometryEffect(id: "badge-\(subject.id)", in: space)
                Spacer()
                if !isEmpty {
                    ZStack {
                        MasteryRing(value: summary.mastery, color: subject.color, lineWidth: 2.5)
                        Text(summary.mastery, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 8.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 30, height: 30)
                }
            }
            Spacer(minLength: 6)
            Text(verbatim: subject.name)
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.2)
                .lineLimit(1)
            Group {
                if isEmpty {
                    Text("Empty folder")
                } else {
                    Text("\(summary.exams) exams · \(summary.exercises) exercises")
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.top, 2)
            HStack(spacing: 6) {
                if summary.cardsDue > 0 {
                    CountPill(text: Text("\(summary.cardsDue) to review"), filled: true)
                } else if isEmpty {
                    CountPill(text: Text("Drop a PDF here"))
                } else {
                    CountPill(text: Text("All caught up"))
                }
            }
            .padding(.top, 8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: nil)
        .frame(maxHeight: 128)
        .background {
            let shape = RoundedRectangle(cornerRadius: BrainMetrics.cardRadius, style: .continuous)
            shape
                .fill(scheme == .dark ? Color(white: hovering ? 0.185 : 0.155) : Color.white)
                .overlay { shape.fill(subject.color.opacity(scheme == .dark ? 0.05 : 0.05)) }
                .overlay { shape.strokeBorder(hovering ? palette.cardBorderHover : palette.cardBorder, lineWidth: 1) }
        }
    }
}

/// Back of a folder: a rounded body with a small tab on the top left.
struct FolderBackShape: InsettableShape {
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> FolderBackShape { var copy = self; copy.inset = inset + amount; return copy }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let radius: CGFloat = BrainMetrics.cardRadius
        let tabW = min(r.width * 0.36, 96), tabH: CGFloat = 14, tabR: CGFloat = 8
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + tabH + radius))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY + tabH), tangent2End: CGPoint(x: r.minX + radius, y: r.minY + tabH), radius: radius)
        // Up into the tab.
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.minY + tabH))
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.minY + tabR))
        p.addArc(tangent1End: CGPoint(x: r.minX + radius, y: r.minY), tangent2End: CGPoint(x: r.minX + radius + tabR, y: r.minY), radius: tabR)
        p.addLine(to: CGPoint(x: r.minX + tabW - tabR, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.minX + tabW, y: r.minY), tangent2End: CGPoint(x: r.minX + tabW + tabR, y: r.minY + tabR), radius: tabR)
        p.addLine(to: CGPoint(x: r.minX + tabW + tabH * 0.5, y: r.minY + tabH))
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.minY + tabH))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY + tabH), tangent2End: CGPoint(x: r.maxX, y: r.minY + tabH + radius), radius: radius)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - radius))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX - radius, y: r.maxY), radius: radius)
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.maxY))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY - radius), radius: radius)
        p.closeSubpath()
        return p
    }
}

/// The subject's symbol on a tinted rounded square.
struct SubjectBadge: View {
    let subject: BrainSubject
    var size: CGFloat = 28
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Image(systemName: subject.symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(subject.color)
            .frame(width: size, height: size)
            .background(subject.color.opacity(scheme == .dark ? 0.16 : 0.14), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Empty state

struct BrainEmptyState: View {
    let helper: BrainHelper
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var actionTitle: LocalizedStringKey?
    /// A dashed drop zone around the message, for folders that wait for PDFs.
    var dropZone = false
    var action: () -> Void = {}
    @State private var shown = false
    @State private var targeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 6) {
            HelperImage(helper: helper, bodySize: 64)
                .frame(width: 214, height: 150)
                .scaleEffect(shown || reduceMotion ? 1 : 0.9)
                .padding(.bottom, 22)
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .tracking(-0.2)
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
            if let actionTitle {
                Button(action: action) { Text(actionTitle) }
                    .buttonStyle(.settings)
                    .padding(.top, 10)
            }
        }
        .padding(.vertical, 28)
        .frame(width: dropZone ? 560 : nil)
        .background {
            if dropZone {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        targeted ? Color.accentColor : Color.primary.opacity(0.14),
                        style: StrokeStyle(lineWidth: targeted ? 2 : 1.2, dash: [6, 5])
                    )
                    .background(targeted ? Color.accentColor.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
        .dropDestination(for: URL.self) { _, _ in false } isTargeted: { targeted = $0 }
        .animation(BrainMetrics.quick, value: targeted)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 50)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { shown = true } }
    }
}
