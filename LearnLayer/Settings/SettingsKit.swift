//
//  SettingsKit.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The pieces every Settings page is built from: a page header, grouped cards of rows,
/// keycaps, a small badge and three button looks. One blue accent, system materials, nothing else.
enum SettingsMetrics {
    static let cardRadius: CGFloat = 10
    static let rowHorizontal: CGFloat = 16
    static let rowVertical: CGFloat = 12
    static let pageWidth: CGFloat = 640
}

// MARK: - Surfaces

private struct SettingsPalette {
    let scheme: ColorScheme
    var cardFill: Color { scheme == .dark ? Color.white.opacity(0.05) : Color.white }
    var cardBorder: Color { scheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.09) }
    var divider: Color { scheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.07) }
    var sidebarFill: Color { scheme == .dark ? Color.black.opacity(0.22) : Color.black.opacity(0.035) }
    var fieldFill: Color { scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04) }
    var capFill: Color { scheme == .dark ? Color.white.opacity(0.07) : Color.white }
}

private struct PaletteReader<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let content: (SettingsPalette) -> Content
    var body: some View { content(SettingsPalette(scheme: scheme)) }
}

/// The rounded, slightly raised surface behind a group of rows or a custom block.
struct SettingsSurface<Content: View>: View {
    var highlighted = false
    @ViewBuilder var content: Content

    var body: some View {
        PaletteReader { palette in
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.cardFill, in: RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                        .strokeBorder(highlighted ? Color.accentColor : palette.cardBorder, lineWidth: highlighted ? 1.5 : 1)
                }
        }
    }
}

/// A titled group: small heading above, a card of rows (hairlines between them), a quiet note below.
struct SettingsGroup<Content: View>: View {
    var header: LocalizedStringKey?
    var footer: LocalizedStringKey?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let header {
                Text(header)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            SettingsSurface {
                _VariadicView.Tree(DividedColumn()) { content }
            }
            if let footer {
                Text(footer)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// Stacks the rows of a group with a hairline between neighbours, none at the card's edge.
private struct DividedColumn: _VariadicView_UnaryViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        PaletteReader { palette in
            VStack(spacing: 0) {
                ForEach(Array(children.enumerated()), id: \.offset) { index, child in
                    if index > 0 {
                        Rectangle().fill(palette.divider).frame(height: 1)
                    }
                    child
                }
            }
        }
    }
}

// MARK: - Page

/// One page of Settings: title and a muted subtitle on top, groups below, scrolling when tall.
struct SettingsPage<Content: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    var showsPreviewBadge = false
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 10) {
                        Text(title)
                            .font(.system(size: 22, weight: .semibold))
                            .tracking(-0.3)
                            .accessibilityAddTraits(.isHeader)
                        if showsPreviewBadge { SettingsBadge("Preview") }
                    }
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                content
            }
            .frame(maxWidth: SettingsMetrics.pageWidth, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.top, 40)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

// MARK: - Rows

/// A row: title with a muted description on the left, the control on the right.
struct SettingsRow<Control: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    var systemImage: String?
    var titleWeight: Font.Weight = .medium
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: titleWeight))
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.horizontal, SettingsMetrics.rowHorizontal)
        .padding(.vertical, SettingsMetrics.rowVertical)
        .frame(minHeight: 48)
        .frame(maxWidth: .infinity)
    }
}

extension SettingsRow where Control == EmptyView {
    /// A statement with no control, set in regular weight.
    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, systemImage: String? = nil) {
        self.init(title: title, detail: detail, systemImage: systemImage, titleWeight: .regular) { EmptyView() }
    }
}

/// A switch row. The small native switch, blue when on.
struct SettingsToggleRow: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title: title, detail: detail) {
            Toggle(isOn: $isOn) { Text(title) }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}

// MARK: - Small parts

/// A keyboard key drawn as a keycap: soft fill, hairline border, a heavier edge underneath.
struct Keycap: View {
    let label: Text

    init(_ key: String) { label = Text(verbatim: key) }
    init(_ key: LocalizedStringKey) { label = Text(key) }

    var body: some View { KeycapLabel(text: label) }
}

/// Keycaps in a row, with a quiet "+" between those that are pressed together.
struct KeycapCombo: View {
    let keys: [Text]

    init(_ keys: [String]) { self.keys = keys.map { Text(verbatim: $0) } }
    init(literal: [String], lastLocalized: LocalizedStringKey) {
        keys = literal.map { Text(verbatim: $0) } + [Text(lastLocalized)]
    }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                if index > 0 {
                    Text(verbatim: "+").font(.system(size: 11)).foregroundStyle(.tertiary)
                }
                KeycapLabel(text: key)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct KeycapLabel: View {
    let text: Text
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = SettingsPalette(scheme: scheme)
        text
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(.primary.opacity(0.85))
            .padding(.horizontal, 7)
            .frame(minWidth: 24, minHeight: 22)
            .background(palette.capFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(palette.cardBorder, lineWidth: 1)
            }
            .overlay(alignment: .bottom) {
                Capsule().fill(palette.cardBorder).frame(height: 1.5).padding(.horizontal, 3).offset(y: 0.5)
            }
    }
}

/// A small pill: "Preview", "Save 38%". Tinted blue, never louder than the title beside it.
struct SettingsBadge: View {
    let text: LocalizedStringKey
    var filled = false

    init(_ text: LocalizedStringKey, filled: Bool = false) {
        self.text = text
        self.filled = filled
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(filled ? Color.white : Color.accentColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(filled ? Color.accentColor : Color.accentColor.opacity(0.14), in: Capsule())
    }
}

/// A rounded field for the text values (model ids and the like), trailing-aligned.
struct SettingsFieldStyle: TextFieldStyle {
    @Environment(\.colorScheme) private var scheme

    func _body(configuration: TextField<Self._Label>) -> some View {
        let palette = SettingsPalette(scheme: scheme)
        configuration
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .multilineTextAlignment(.trailing)
            .padding(.horizontal, 8)
            .frame(width: 260, height: 26)
            .background(palette.fieldFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(palette.cardBorder, lineWidth: 1)
            }
    }
}

/// A thin progress bar: a track and a blue fill that eases to its value.
struct SettingsProgressBar: View {
    let fraction: Double
    @Environment(\.colorScheme) private var scheme
    @State private var shown = 0.0

    var body: some View {
        let palette = SettingsPalette(scheme: scheme)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.fieldFill)
                Capsule().fill(Color.accentColor)
                    .frame(width: max(8, proxy.size.width * min(max(shown, 0), 1)))
            }
        }
        .frame(height: 8)
        .onAppear { withAnimation(.easeOut(duration: 0.5)) { shown = fraction } }
        .accessibilityElement()
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }
}

// MARK: - Buttons

/// Three looks: a quiet bordered button, a blue prominent one, and a red-text destructive one.
struct SettingsButtonStyle: ButtonStyle {
    enum Kind { case secondary, prominent, destructive }
    var kind: Kind = .secondary
    var fillsWidth = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let palette = SettingsPalette(scheme: scheme)
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .fixedSize(horizontal: !fillsWidth, vertical: false)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .frame(minHeight: 26)
            .background(background(palette, pressed: configuration.isPressed), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay {
                if kind != .prominent {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.cardBorder, lineWidth: 1)
                }
            }
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private var foreground: Color {
        switch kind {
        case .prominent: .white
        case .destructive: .red
        case .secondary: .primary
        }
    }

    private func background(_ palette: SettingsPalette, pressed: Bool) -> Color {
        switch kind {
        case .prominent: Color.accentColor.opacity(pressed ? 0.8 : 1)
        case .secondary, .destructive: palette.fieldFill.opacity(pressed ? 1.8 : 1)
        }
    }
}

extension ButtonStyle where Self == SettingsButtonStyle {
    static var settings: SettingsButtonStyle { SettingsButtonStyle() }
    static var settingsProminent: SettingsButtonStyle { SettingsButtonStyle(kind: .prominent) }
    static var settingsDestructive: SettingsButtonStyle { SettingsButtonStyle(kind: .destructive) }
}

// MARK: - Sidebar

/// The sections of the Settings window, in sidebar order.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general, plan, ai, permissions, data

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .plan: "Plan & usage"
        case .ai: "AI & Usage"
        case .permissions: "Permissions"
        case .data: "Data & Privacy"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .plan: "chart.bar.xaxis"
        case .ai: "sparkles"
        case .permissions: "hand.raised"
        case .data: "lock.shield"
        }
    }

    /// Unknown or old saved ids fall back to General.
    static func resolve(_ id: String) -> SettingsSection { SettingsSection(rawValue: id) ?? .general }
}

struct SettingsSidebar: View {
    @Binding var selection: SettingsSection
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = SettingsPalette(scheme: scheme)
        VStack(alignment: .leading, spacing: 2) {
            ForEach(SettingsSection.allCases) { section in
                SidebarRow(section: section, isSelected: selection == section) {
                    selection = section
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "LearnLayer")
                    .font(.system(size: 12, weight: .medium))
                Text(verbatim: AppInfo.versionString)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 10)
        .padding(.top, 48)
        .padding(.bottom, 14)
        .frame(width: 208)
        .frame(maxHeight: .infinity)
        .background(palette.sidebarFill)
        .overlay(alignment: .trailing) {
            Rectangle().fill(palette.divider).frame(width: 1)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: selection)
    }
}

private struct SidebarRow: View {
    let section: SettingsSection
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: section.systemImage)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(section.title)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.8))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(highlight, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var highlight: Color {
        let base: Color = scheme == .dark ? .white : .black
        if isSelected { return base.opacity(scheme == .dark ? 0.1 : 0.07) }
        return isHovering ? base.opacity(0.05) : .clear
    }
}

// MARK: - Window chrome

/// Lets the sidebar run under the title bar: transparent title bar, no title text, content full size.
struct SettingsWindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ChromeView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class ChromeView: NSView {
        private var didSetSize = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            applyChrome(to: window)
            // SwiftUI restyles the Settings window as it shows it, so apply once more afterwards.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak window] in
                if let window { Self.applyChrome(to: window) }
            }
            guard !didSetSize else { return }
            didSetSize = true
            // First time this window appears in the launch: the designed size.
            window.setContentSize(NSSize(width: 860, height: 600))
        }

        private func applyChrome(to window: NSWindow) { Self.applyChrome(to: window) }

        private static func applyChrome(to window: NSWindow) {
            window.styleMask.insert([.fullSizeContentView, .resizable])
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.titlebarSeparatorStyle = .none
            window.toolbar = nil
        }
    }
}
