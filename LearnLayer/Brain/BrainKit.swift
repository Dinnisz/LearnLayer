//
//  BrainKit.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Surfaces for the Folders and Brain screens. Same values as Settings v3: soft fills, hairline
/// borders, one blue accent. The subject colours are data colours and never used for chrome.
struct BrainPalette {
    let scheme: ColorScheme
    var isDark: Bool { scheme == .dark }
    var cardFill: Color { isDark ? Color.white.opacity(0.05) : Color.white }
    var cardFillHover: Color { isDark ? Color.white.opacity(0.085) : Color.white }
    var cardBorder: Color { isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.09) }
    var cardBorderHover: Color { isDark ? Color.white.opacity(0.17) : Color.black.opacity(0.16) }
    var divider: Color { isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.07) }
    var sidebarFill: Color { isDark ? Color.black.opacity(0.22) : Color.black.opacity(0.035) }
    var fieldFill: Color { isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.04) }
    var paper: Color { isDark ? Color(white: 0.93) : Color.white }
    var paperInk: Color { Color(white: 0.16) }
    var shadow: Color { Color.black.opacity(isDark ? 0.45 : 0.14) }
}

enum BrainMetrics {
    static let cardRadius: CGFloat = 14
    static let pagePadding: CGFloat = 32
    static let spring = Animation.spring(response: 0.34, dampingFraction: 0.82)
    static let quick = Animation.easeOut(duration: 0.15)
}

/// "In development": the badge that marks these screens as a prototype on sample data.
struct DevelopmentBadge: View {
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(Color.accentColor).frame(width: 5, height: 5)
            Text("In development")
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(Color.accentColor.opacity(0.14), in: Capsule())
        .help(Text("A prototype with sample data. Nothing here is saved yet."))
        .accessibilityLabel(Text("In development"))
    }
}

/// A search field in the Settings field look, with a clear button and ⌘F to focus it.
struct BrainSearchField: View {
    @Binding var text: String
    var prompt: LocalizedStringKey
    var width: CGFloat = 220
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($focused)
                .onExitCommand { if text.isEmpty { focused = false } else { text = "" } }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear search"))
            }
        }
        .padding(.horizontal, 9)
        .frame(width: width, height: 28)
        .background(palette.fieldFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(focused ? Color.accentColor.opacity(0.8) : palette.cardBorder, lineWidth: focused ? 1.5 : 1)
        }
        .animation(BrainMetrics.quick, value: focused)
        .background {
            Button("") { focused = true }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0).allowsHitTesting(false)
        }
    }
}

/// A segmented control: the selected segment is a raised pill that slides between options.
struct BrainSegmented<Value: Hashable>: View {
    let options: [(value: Value, title: LocalizedStringKey)]
    @Binding var selection: Value
    @Namespace private var pill
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let isSelected = option.value == selection
                Button {
                    withAnimation(reduceMotion ? .easeOut(duration: 0.12) : BrainMetrics.spring) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 11)
                        .frame(height: 22)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(scheme == .dark ? Color.white.opacity(0.13) : Color.white)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(palette.cardBorder, lineWidth: 1)
                                    }
                                    .shadow(color: palette.shadow.opacity(scheme == .dark ? 0.3 : 0.5), radius: 1.5, y: 0.5)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .fixedSize()
        .background(palette.fieldFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.cardBorder, lineWidth: 1) }
    }
}

/// A thin ring that draws itself to its value. Used for mastery.
struct MasteryRing: View {
    let value: Double
    var color: Color = .accentColor
    var lineWidth: CGFloat = 3
    @State private var shown = 0.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(BrainPalette(scheme: scheme).fieldFill.opacity(1.6), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(shown, value > 0 ? 0.02 : 0))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .onAppear {
            if reduceMotion { shown = value } else { withAnimation(.easeOut(duration: 0.7).delay(0.1)) { shown = value } }
        }
        .onChange(of: value) { _, new in
            if reduceMotion { shown = new } else { withAnimation(.easeOut(duration: 0.5)) { shown = new } }
        }
        .accessibilityElement()
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}

/// A small counted pill: "4 to review".
struct CountPill: View {
    let text: Text
    var tint: Color = .secondary
    var filled = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        text
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(filled ? Color.accentColor : tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                filled ? Color.accentColor.opacity(0.14) : BrainPalette(scheme: scheme).fieldFill,
                in: Capsule()
            )
    }
}

/// The press feel shared by cards: instant scale on mouse-down, quick release.
struct CardPressStyle: ButtonStyle {
    var scale: CGFloat = 0.985
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The four helpers. Their images are cut out and share one body size (see the asset catalog).
enum BrainHelper: String, CaseIterable, Identifiable, Sendable {
    case lupa, compasso, eco, voz

    var id: String { rawValue }
    var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    var imageName: String { "Helper-\(rawValue)" }

    var role: LocalizedStringKey {
        switch self {
        case .lupa: "Looks closer"
        case .compasso: "Draws it out"
        case .eco: "Brings it back"
        case .voz: "Says it aloud"
        }
    }

    var summary: LocalizedStringKey {
        switch self {
        case .lupa: "Click any symbol or step and Lupa explains it, one small piece at a time."
        case .compasso: "Compasso sketches the graph or the figure while you watch, so you can see why it works."
        case .eco: "Eco returns to what is fading. Topics you half-know come back just before you forget them."
        case .voz: "Voz talks you through a solution at your pace, so you can listen with your eyes on the page."
        }
    }

    var gesture: LocalizedStringKey {
        switch self {
        case .lupa: "Click an equation"
        case .compasso: "Ask for a graph"
        case .eco: "Reviews from the notch"
        case .voz: "Turn on the voice"
        }
    }
}

/// A helper's cut-out drawn so its blue body is `bodySize` points wide whatever the accessory around it.
struct HelperImage: View {
    let helper: BrainHelper
    var bodySize: CGFloat = 48

    var body: some View {
        // The asset is an 800 px canvas; the four bodies were normalised to about 240 px.
        let canvas = bodySize * (800.0 / 240.0)
        Image(helper.imageName)
            .resizable()
            .interpolation(.high)
            .frame(width: canvas, height: canvas)
            .accessibilityHidden(true)
    }
}
