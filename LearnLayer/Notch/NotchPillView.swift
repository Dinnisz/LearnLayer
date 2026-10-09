//
//  NotchPillView.swift
//  LearnLayer
//

import SwiftUI

/// Black shape that grows out of the notch: the subject of the PDF being
/// read on the left, today's reviews on the right. Clicking it opens the reviews.
struct NotchPillView: View {
    let store: StudyStore
    let notchWidth: CGFloat
    let earWidth: CGFloat
    let onOpenReviews: () -> Void

    var body: some View {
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
            .help(Text("\(store.reviewsDueToday) reviews today"))
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10, style: .continuous)
                .fill(.black)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpenReviews)
    }
}
