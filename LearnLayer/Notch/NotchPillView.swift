//
//  NotchPillView.swift
//  LearnLayer
//

import SwiftUI

/// Black shape that grows out of the notch: the subject of the PDF being
/// read on the left, today's reviews on the right. On hover it opens
/// downward with today's reviews and "Ask about selection".
struct NotchPillView: View {
    let store: StudyStore
    let island: IslandState
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let earWidth: CGFloat
    let onOpenToday: () -> Void
    let onOpenReviews: () -> Void
    let onOpenWeakSpots: () -> Void
    let onTurnOnAnywhere: () -> Void
    let onCaptureArea: () -> Void
    let onAskAboutSelection: () -> Void
    let onHover: (Bool) -> Void
    let onCollapse: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            ears
                .frame(height: notchHeight)
            if island.isExpanded {
                options
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        #if DEBUG
        .task {
            if SettingsShotLaunch.isRequested {
                try? await Task.sleep(for: .seconds(1.5))
                showSettings()
            } else if let section = BrainShot.menuTestSection {
                // Fires the same function the "Folders" / "Brain" rows call, after the delay the test script
                // needs to make another app frontmost first.
                try? await Task.sleep(for: .seconds(8))
                openBrain(section)
            } else if let shot = BrainShot.requested {
                try? await Task.sleep(for: .seconds(1.5))
                BrainNavigator.shared.apply(shot)
                showBrainWindow()
            }
        }
        #endif
        .background(
            UnevenRoundedRectangle(
                bottomLeadingRadius: island.isExpanded ? 18 : 10,
                bottomTrailingRadius: island.isExpanded ? 18 : 10,
                style: .continuous
            )
            .fill(.black)
        )
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onHover(perform: onHover)
    }

    private var ears: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                if island.question != nil {
                    // An exercise is open: hover to ask about it.
                    Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                }
                Text(verbatim: store.currentSubject ?? "")
                    .lineLimit(1)
            }
            .frame(width: earWidth - 14, alignment: .leading)
            .padding(.leading, 14)

            Spacer(minLength: notchWidth)

            Group {
                if store.reviewsDueToday > 0 {
                    Label {
                        Text(store.reviewsDueToday, format: .number)
                    } icon: {
                        Image(systemName: "rectangle.stack")
                    }
                    .labelStyle(.titleAndIcon)
                } else {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(width: earWidth - 14, alignment: .trailing)
            .padding(.trailing, 14)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(store.reviewsDueToday) reviews today"))
        }
    }

    /// What opens below the notch: about the open exercise, or the usual options.
    @ViewBuilder
    private var options: some View {
        if let question = island.question {
            VStack(alignment: .leading, spacing: 10) {
                IslandRow(
                    title: "Ask about this exercise", detail: nil, systemImage: "questionmark.bubble",
                    isEnabled: true, highlighted: true, action: question.startAsking
                )
                ForEach(question.followUps.prefix(3), id: \.self) { followUp in
                    IslandRow(
                        verbatim: followUp, systemImage: "arrow.turn.down.right",
                        action: { question.ask(followUp) }
                    )
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            usualOptions
        }
    }

    /// This panel never activates the app, so Settings would open behind other apps:
    /// activate first, open, then raise the window once it exists.
    private func showSettings() {
        onCollapse()
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first { $0.identifier?.rawValue.localizedCaseInsensitiveContains("settings") == true }?
                .makeKeyAndOrderFront(nil)
        }
    }

    /// Same dance as Settings: the panel never activates the app, so activate, open, then raise.
    private func showBrainWindow() {
        onCollapse()
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "brain")
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first { $0.identifier?.rawValue.localizedCaseInsensitiveContains("brain") == true }?
                .makeKeyAndOrderFront(nil)
        }
    }

    private func openBrain(_ section: BrainNavigator.Section) {
        if section == .folders { BrainNavigator.shared.showFolders() } else { BrainNavigator.shared.showBrain() }
        showBrainWindow()
    }

    private var usualOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            IslandRow(
                title: "Today",
                detail: store.todayQueue().isEmpty ? nil : "\(store.todayQueue().count)",
                systemImage: "sun.max",
                isEnabled: true,
                highlighted: !store.todayQueue().isEmpty,
                action: onOpenToday
            )
            IslandRow(
                title: store.reviewsDueToday > 0 ? "Review today’s cards" : "No reviews due today",
                detail: store.reviewsDueToday > 0 ? "\(store.reviewsDueToday)" : nil,
                systemImage: "rectangle.stack",
                isEnabled: store.reviewsDueToday > 0,
                action: onOpenReviews
            )
            IslandRow(
                title: "Weak spots",
                detail: store.weakSpots.isEmpty ? nil : "\(store.weakSpots.count)",
                systemImage: "chart.bar",
                isEnabled: !store.weakSpots.isEmpty,
                action: onOpenWeakSpots
            )
            if island.offersAnywhere {
                IslandRow(
                    title: "Turn on ⌥-click in any app",
                    detail: nil,
                    systemImage: "cursorarrow.click",
                    isEnabled: true,
                    action: onTurnOnAnywhere
                )
            } else {
                IslandRow(
                    title: "Capture an area",
                    detail: nil,
                    systemImage: "viewfinder",
                    isEnabled: true,
                    action: onCaptureArea
                )
            }
            // Text selected here or in any app.
            IslandRow(
                title: "Explain selected text",
                detail: nil,
                systemImage: "text.cursor",
                isEnabled: island.reader?.selectionEnd != nil || !island.offersAnywhere,
                action: onAskAboutSelection
            )
            IslandRow(
                title: "Folders",
                detail: nil,
                systemImage: "folder",
                isEnabled: true,
                action: { openBrain(.folders) }
            )
            IslandRow(
                title: "Brain",
                detail: nil,
                systemImage: "point.3.connected.trianglepath.dotted",
                isEnabled: true,
                action: { openBrain(.brain) }
            )
            IslandRow(
                title: "Settings…",
                detail: nil,
                systemImage: "gearshape",
                isEnabled: true,
                action: showSettings
            )
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One option in the open island: plain white text that turns blue under the pointer.
private struct IslandRow: View {
    let title: Text
    let detail: String?
    let systemImage: String
    let isEnabled: Bool
    /// Shown in blue: the main thing to do right now.
    var highlighted = false
    let action: () -> Void

    @State private var isHovered = false

    init(
        title: LocalizedStringKey, detail: String?, systemImage: String, isEnabled: Bool,
        highlighted: Bool = false, action: @escaping () -> Void
    ) {
        self.title = Text(title)
        self.detail = detail
        self.systemImage = systemImage
        self.isEnabled = isEnabled
        self.highlighted = highlighted
        self.action = action
    }

    /// A row whose text comes from the model (a suggested question).
    init(verbatim: String, systemImage: String, action: @escaping () -> Void) {
        self.title = Text(verbatim: verbatim)
        self.detail = nil
        self.systemImage = systemImage
        self.isEnabled = true
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .frame(width: 16)
                    .foregroundStyle(highlighted ? Color.accentColor : .white.opacity(0.6))
                title
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(isHovered && isEnabled || highlighted ? Color.accentColor : .white)
                Spacer()
                if let detail {
                    Text(verbatim: detail)
                        .font(.system(size: 13).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .onHover { isHovered = $0 }
    }
}
