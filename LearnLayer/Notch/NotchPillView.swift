//
//  NotchPillView.swift
//  LearnLayer
//

import SwiftUI

/// Black shape that grows out of the notch: the subject on the left of the
/// notch, today's reviews on the right.
struct NotchPillView: View {
    let today: StudyToday
    let notchWidth: CGFloat
    let earWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Text(verbatim: today.subject)
                .lineLimit(1)
                .frame(width: earWidth - 14, alignment: .leading)
                .padding(.leading, 14)

            Spacer(minLength: notchWidth)

            Label {
                Text(today.reviewsDue, format: .number)
            } icon: {
                Image(systemName: "rectangle.stack")
            }
            .labelStyle(.titleAndIcon)
            .frame(width: earWidth - 14, alignment: .trailing)
            .padding(.trailing, 14)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(today.reviewsDue) reviews today"))
            .help(Text("\(today.reviewsDue) reviews today"))
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10, style: .continuous)
                .fill(.black)
        )
    }
}
