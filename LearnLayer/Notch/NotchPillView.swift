//
//  NotchPillView.swift
//  LearnLayer
//

import SwiftUI

/// Black shape that grows out of the notch: the subject of the PDF being
/// read on the left, today's reviews on the right. On hover it opens downward
/// with one compact row of glyphs. While the tutor speaks or listens, the ears
/// show that instead (`NotchMode.resolve` picks one).
struct NotchPillView: View {
    let store: StudyStore
    let island: IslandState
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let earWidth: CGFloat
    let onTurnOnAnywhere: () -> Void
    let onCaptureArea: () -> Void
    let onAskAboutSelection: () -> Void
    let onHover: (Bool) -> Void
    let onCollapse: () -> Void
    var speech = SpeechActivity.shared
    var listening = ListeningActivity.shared
    var onLayoutChange: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    private var mode: NotchMode { island.mode }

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
            if let route = HomeLaunch.requestedRoute {
                try? await Task.sleep(for: .seconds(1.5))
                showHome(route)
            } else if let section = BrainShot.menuTestSection {
                // Fires the same function the "Topics" / "Brain" rows call, after the delay the test script
                // needs to make another app frontmost first.
                try? await Task.sleep(for: .seconds(8))
                openBrain(section)
            } else if let shot = BrainShot.requested {
                try? await Task.sleep(for: .seconds(1.5))
                showHome(shot.screen == .folders || shot.screen == .folder ? .topics : .brain)
                BrainNavigator.shared.apply(shot)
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
        .onChange(of: mode) { _, newMode in
            onLayoutChange()
            if let text = newMode.announcement { AccessibilityNotification.Announcement(text).post() }
        }
        .onChange(of: island.question?.followUps.count) { onLayoutChange() }
    }

    private var ears: some View {
        HStack(spacing: 0) {
            leftEar
                .frame(width: earWidth - 14, alignment: .leading)
                .padding(.leading, 14)

            Spacer(minLength: notchWidth)

            rightEar
                .frame(width: earWidth - 14, alignment: .trailing)
                .padding(.trailing, 14)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.85), value: mode)
    }

    @ViewBuilder
    private var leftEar: some View {
        switch mode {
        case .listening:
            HStack(spacing: 6) {
                Image(systemName: "mic.fill").foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text("Listening…").foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
        case .speaking:
            Text("Speaking…").foregroundStyle(.white.opacity(0.7)).lineLimit(1)
        default:
            HStack(spacing: 6) {
                if island.question != nil {
                    // An exercise is open: hover to ask about it.
                    Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                }
                Text(verbatim: store.currentSubject ?? "")
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var rightEar: some View {
        switch mode {
        case .listening:
            WaveformBars(levels: listening.history)
        case .speaking:
            WaveformBars(levels: speech.history)
        default:
            Group {
                if reviewsDue > 0 {
                    Label {
                        Text(reviewsDue, format: .number)
                    } icon: {
                        Image(systemName: "rectangle.stack")
                    }
                    .labelStyle(.titleAndIcon)
                } else {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(reviewsDue) reviews today"))
        }
    }

    /// What opens below the notch. One state at a time: `mode` decides.
    @ViewBuilder
    private var options: some View {
        switch mode {
        case .hover, .exercise:
            VStack(spacing: 6) {
                glyphRow
                if let question = island.question, !question.followUps.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(question.followUps.prefix(3), id: \.self) { followUp in
                            FollowUpRow(text: followUp) { question.ask(followUp) }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, NotchLayout.followUpPadding - 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        case .speaking:
            HStack(spacing: 4) {
                NotchGlyphButton(
                    symbol: speech.isMuted ? "speaker.slash" : "speaker.wave.2",
                    labelKey: speech.isMuted ? "Unmute" : "Mute", action: speech.toggleMute
                )
                NotchGlyphButton(symbol: "stop.fill", labelKey: "Stop", action: speech.stop)
            }
            .frame(height: NotchLayout.rowHeight)
            .frame(maxWidth: .infinity)
        case .idle, .toast, .listening, .prompt:
            EmptyView()
        }
    }

    /// The compact row of glyphs: the rows of `NotchAction.catalog`, drawn small and blue.
    private var glyphRow: some View {
        HStack(spacing: 5) {
            ForEach(actions) { action in
                NotchGlyphButton(
                    symbol: action.symbol, labelKey: action.labelKey, isEnabled: action.isEnabled,
                    isPrimary: action.isPrimary, badge: action.badge, action: action.perform
                )
            }
        }
        .frame(height: NotchLayout.rowHeight)
        .frame(maxWidth: .infinity)
    }

    private var openers: WindowRouter.Openers {
        WindowRouter.Openers(home: { openWindow(id: WindowRouter.homeWindowID) })
    }

    /// Opens the LearnLayer window on `route`; with none, on the section it was last showing.
    private func showHome(_ route: HomeRoute?) {
        onCollapse()
        WindowRouter.showHome(route, openers: openers)
    }

    private func openBrain(_ section: BrainNavigator.Section) {
        showHome(section == .folders ? .topics : .brain)
    }

    private func openReviews(_ tab: HomeNavigator.ReviewsTab) {
        HomeNavigator.shared.reviewsTab = tab
        showHome(.reviews)
    }

    private var handlers: NotchAction.Handlers {
        NotchAction.Handlers(
            today: { showHome(.today) },
            reviews: { openReviews(.due) },
            weakSpots: { openReviews(.weakSpots) },
            turnOnAnywhere: onTurnOnAnywhere,
            captureArea: onCaptureArea,
            explainSelection: onAskAboutSelection,
            openTopics: { openBrain(.folders) },
            openBrain: { openBrain(.brain) },
            openSettings: { showHome(nil) },
            askAboutExercise: { island.question?.startAsking() }
        )
    }

    /// The rows are data (`NotchAction.catalog`); this view only draws them.
    private var actions: [NotchAction] {
        #if DEBUG
        if let demo = NotchDemo.requested { return NotchAction.catalog(inputs: demo.inputs, handlers: handlers) }
        #endif
        return NotchAction.catalog(store: store, island: island, handlers: handlers)
    }

    private var reviewsDue: Int {
        #if DEBUG
        if let demo = NotchDemo.requested { return demo.inputs.reviewsDue }
        #endif
        return store.reviewsDueToday
    }
}

/// One glyph of the open notch: a small blue SF Symbol with a tooltip, a spoken label and a hover plate.
private struct NotchGlyphButton: View {
    let symbol: String
    /// Key in `Localizable.xcstrings`, used for the tooltip and the accessibility label.
    let labelKey: String
    var isEnabled = true
    var isPrimary = false
    var badge: Int?
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(Color.accentColor)
                .frame(width: 32, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(plate)
                )
                .overlay(alignment: .topTrailing) {
                    if let badge { NotchBadge(count: badge) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .onHover { isHovered = $0 }
        .help(LocalizedStringKey(labelKey))
        .accessibilityLabel(Text(LocalizedStringKey(labelKey)))
        .accessibilityValue(badge.map { Text("\($0)") } ?? Text(verbatim: ""))
    }

    private var plate: Color {
        if isHovered && isEnabled { return .white.opacity(0.12) }
        return isPrimary ? Color.accentColor.opacity(0.2) : .clear
    }
}

/// A count on a glyph: white on a blue capsule.
private struct NotchBadge: View {
    let count: Int

    var body: some View {
        Text(verbatim: count > 99 ? "99+" : "\(count)")
            .font(.system(size: 9, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .frame(minWidth: 14, minHeight: 14)
            .background(Capsule().fill(Color.accentColor))
            .offset(x: 3, y: -3)
            .accessibilityHidden(true)
    }
}

/// A suggested question from the model: text, because it cannot be a glyph.
private struct FollowUpRow: View {
    let text: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.turn.down.right")
                    .frame(width: 16)
                    .foregroundStyle(.white.opacity(0.6))
                    .accessibilityHidden(true)
                Text(verbatim: text)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(isHovered ? Color.accentColor : .white)
                Spacer(minLength: 0)
            }
            .frame(height: NotchLayout.followUpHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
