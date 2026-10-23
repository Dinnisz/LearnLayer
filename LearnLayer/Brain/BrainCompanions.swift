//
//  BrainCompanions.swift
//  LearnLayer
//

import SwiftUI

/// The four helpers as a small dock at the bottom of the map. Collapsed by default; clicking one opens a
/// compact guide card above the dock (one at a time), clicking it again or the × closes it.
struct BrainCompanions: View {
    @Binding var active: BrainHelper?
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
            HStack(spacing: 6) {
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
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.fieldFill)
                HelperImage(helper: helper, bodySize: 22)
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: helper.name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .tracking(-0.1)
                    Text(helper.role)
                        .font(.system(size: 11.5, weight: .medium))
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
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1)
            }
        }
        .padding(10)
        .frame(width: 322, alignment: .leading)
        .glassPanel(cornerRadius: 14)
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
                HelperImage(helper: helper, bodySize: 24)
                    .offset(y: hovering && !reduceMotion ? -2 : 0)
            }
            .frame(width: 42, height: 42)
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
