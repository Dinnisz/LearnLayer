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
    let onOpenReviews: () -> Void
    let onAskAboutSelection: () -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ears
                .frame(height: notchHeight)
            if island.isExpanded {
                options
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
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
            Text(verbatim: store.currentSubject ?? "")
                .lineLimit(1)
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

    /// What opens below the notch.
    private var options: some View {
        VStack(alignment: .leading, spacing: 10) {
            IslandRow(
                title: store.reviewsDueToday > 0 ? "Review today’s cards" : "No reviews due today",
                detail: store.reviewsDueToday > 0 ? "\(store.reviewsDueToday)" : nil,
                systemImage: "rectangle.stack",
                isEnabled: store.reviewsDueToday > 0,
                action: onOpenReviews
            )
            IslandRow(
                title: "Ask about selection",
                detail: nil,
                systemImage: "text.cursor",
                isEnabled: island.reader?.selectionEnd != nil,
                action: onAskAboutSelection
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
    let title: LocalizedStringKey
    let detail: String?
    let systemImage: String
    let isEnabled: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .frame(width: 16)
                    .foregroundStyle(.white.opacity(0.6))
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isHovered && isEnabled ? Color.accentColor : .white)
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
