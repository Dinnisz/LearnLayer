//
//  NotchPillView.swift
//  LearnLayer
//

import SwiftUI

/// Black shape that grows out of the notch: the subject of the PDF being
/// the subject of the open PDF on the left. On hover it opens downward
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
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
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
                showHome(shot.screen == .folders || shot.screen == .folder ? .documents : .memory)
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
                    .truncationMode(.tail)
                    .accessibilityLabel(Text("Subject: \(store.currentSubject ?? "")"))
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
            EmptyView()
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
        HStack(spacing: 4) {
            ForEach(actions) { action in
                if action.id == .documents {
                    Rectangle()
                        .fill(Color.white.opacity(0.18))
                        .frame(width: 1, height: 16)
                        .padding(.horizontal, 3)
                        .accessibilityHidden(true)
                }
                NotchGlyphButton(
                    symbol: action.symbol, labelKey: action.labelKey, isEnabled: action.isEnabled,
                    isPrimary: action.isPrimary, action: action.perform
                )
            }
        }
        .frame(height: NotchLayout.rowHeight)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("LearnLayer actions"))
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
        showHome(section == .folders ? .documents : .memory)
    }

    private var handlers: NotchAction.Handlers {
        NotchAction.Handlers(
            captureScreen: onTurnOnAnywhere,
            captureArea: onCaptureArea,
            explainSelection: onAskAboutSelection,
            openWindow: { showHome(nil) },
            openDocuments: { openBrain(.folders) },
            openMemory: { openBrain(.brain) },
            askAboutExercise: { island.question?.startAsking() }
        )
    }

    /// The rows are data (`NotchAction.catalog`); this view only draws them.
    private var actions: [NotchAction] {
        #if DEBUG
        if let demo = NotchDemo.requested { return NotchAction.catalog(inputs: demo.inputs, handlers: handlers) }
        #endif
        return NotchAction.catalog(island: island, handlers: handlers)
    }
}

/// One glyph of the open notch: a small blue SF Symbol with a tooltip, a spoken label, and a plate that
/// answers the pointer: faint on hover, firmer (and a touch smaller) while pressed.
private struct NotchGlyphButton: View {
    let symbol: String
    /// Key in `Localizable.xcstrings`, used for the tooltip and the accessibility label.
    let labelKey: String
    var isEnabled = true
    var isPrimary = false
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(Color.accentColor)
                .frame(width: 34, height: 32)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(GlyphPressStyle(isHovered: isHovered && isEnabled, isPrimary: isPrimary, reduceMotion: reduceMotion))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .onHover { isHovered = $0 }
        .help(LocalizedStringKey(labelKey))
        .accessibilityLabel(Text(LocalizedStringKey(labelKey)))
    }
}

/// Plate behind a glyph: clear, hovered, pressed. Reduce Motion keeps the plate but drops the scale and easing.
private struct GlyphPressStyle: ButtonStyle {
    let isHovered: Bool
    let isPrimary: Bool
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(plate(pressed: pressed))
            )
            .scaleEffect(pressed && !reduceMotion ? 0.92 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8), value: pressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }

    private func plate(pressed: Bool) -> Color {
        if pressed { return .white.opacity(0.22) }
        if isHovered { return .white.opacity(0.12) }
        return isPrimary ? Color.accentColor.opacity(0.2) : .clear
    }
}

/// A suggested question from the model: text, because it cannot be a glyph.
private struct FollowUpRow: View {
    let text: String
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
