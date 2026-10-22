//
//  BrainCompanions.swift
//  LearnLayer
//

import SwiftUI

/// The four helpers as companions in the corner of the map: a guide card that says what the chosen
/// helper does, over a small dock to switch between them. Same body size for all four.
struct BrainCompanions: View {
    @State private var active: BrainHelper? = .lupa
    @State private var direction = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let helper = active {
                GuideCard(helper: helper) { withAnimation(BrainMetrics.spring) { active = nil } }
                    .id(helper)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .opacity.combined(with: .offset(x: -10 * CGFloat(direction))).combined(with: .scale(scale: 0.98, anchor: .bottomLeading)),
                        removal: .opacity
                    ))
            }
            HStack(spacing: 8) {
                ForEach(BrainHelper.allCases) { helper in
                    DockTile(helper: helper, isActive: active == helper) {
                        let order = BrainHelper.allCases
                        direction = (order.firstIndex(of: helper) ?? 0) >= (active.flatMap { order.firstIndex(of: $0) } ?? 0) ? 1 : -1
                        withAnimation(BrainMetrics.spring) { active = active == helper ? nil : helper }
                    }
                }
            }
        }
    }
}

private struct GuideCard: View {
    let helper: BrainHelper
    let onClose: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(palette.fieldFill)
                HelperImage(helper: helper, bodySize: 44)
            }
            .frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(verbatim: helper.name)
                        .font(.system(size: 15, weight: .semibold))
                        .tracking(-0.2)
                    Text(helper.role)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                    Spacer(minLength: 0)
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                            .frame(width: 18, height: 18).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Close"))
                }
                Text(helper.summary)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1.5)
                Text(helper.gesture)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.8))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.fieldFill, in: Capsule())
                    .padding(.top, 4)
            }
        }
        .padding(12)
        .frame(width: 316, alignment: .leading)
        .glassPanel(cornerRadius: 16)
    }
}

private struct DockTile: View {
    let helper: BrainHelper
    let isActive: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            ZStack {
                HelperImage(helper: helper, bodySize: 30)
                    .offset(y: hovering && !reduceMotion ? -2 : 0)
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .glassPanel(cornerRadius: 13, fillBoost: hovering ? 0.06 : 0)
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(isActive ? Color.accentColor : Color.clear, lineWidth: 1.5)
            }
            .scaleEffect(hovering && !reduceMotion ? 1.05 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(CardPressStyle(scale: 0.94))
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.7), value: hovering)
        .help(Text(verbatim: helper.name))
        .accessibilityLabel(Text(verbatim: helper.name))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}
