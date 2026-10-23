import SwiftUI

/// Today's three next actions and a quiet list of subjects, opened from the notch.
struct TodayOverviewView: View {
    let store: StudyStore
    let onReview: () -> Void
    let onWeakSpots: () -> Void
    let onOpenDocument: (String) -> Void
    var embedded = false
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if embedded {
            // In the LearnLayer window the list can be long: scroll it, starting at the top.
            ScrollView {
                content
                    .padding(.horizontal, 36)
                    .padding(.top, 44)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 680, alignment: .topLeading)
                    .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.automatic)
        } else {
            content
                .studyPanel(embedded: false, alignment: .topLeading, onClose: onClose)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            if store.todayQueue().isEmpty, store.subjectStats.isEmpty {
                Spacer(minLength: 0)
                Text("Open a PDF or explain a question.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            } else {
                queue
                if !store.subjectStats.isEmpty {
                    subjects
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Today")
                .font(.title2.weight(.semibold))
            Text(summary)
                .font(.callout)
                .foregroundStyle(.secondary)
            if let days = store.daysUntilExam() {
                Text(examCountdown(days))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var queue: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(store.todayQueue()) { item in
                row(item)
            }
        }
    }

    @ViewBuilder
    private func row(_ item: StudyStore.TodayItem) -> some View {
        switch item {
        case .review:
            actionRow(
                title: String(localized: "Review today’s cards"),
                detail: store.reviewsDueToday > 0 ? "\(store.reviewsDueToday)" : nil,
                systemImage: "rectangle.stack",
                action: onReview
            )
        case .weakSpot(let standing):
            actionRow(
                title: String(localized: "Weak spots"),
                detail: standing.topic,
                systemImage: "chart.bar",
                action: onWeakSpots
            )
        case .document(let name, let subject):
            actionRow(
                title: subject ?? name,
                detail: name,
                systemImage: "doc",
                action: { onOpenDocument(name) }
            )
        }
    }

    private func actionRow(title: String, detail: String?, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .frame(width: 16)
                    .foregroundStyle(Color.accentColor)
                Text(verbatim: title)
                    .font(.system(size: 16, weight: .medium))
                    .lineLimit(1)
                Spacer()
                if let detail {
                    Text(verbatim: detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: store.reviewsDueToday)
    }

    private var subjects: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Subjects")
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(store.subjectStats) { stats in
                HStack {
                    Text(verbatim: stats.name)
                        .font(.system(size: 15, weight: .medium))
                    Spacer()
                    Text("\(stats.dueCount) due · \(stats.cardCount) cards")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var summary: LocalizedStringKey {
        let due = store.reviewsDueToday
        if due == 0 { return "Nothing to review today." }
        if due == 1 { return "1 card to review today." }
        return "\(due) cards to review today."
    }

    private func examCountdown(_ days: Int) -> LocalizedStringKey {
        if days == 0 { return "Exam today" }
        if days == 1 { return "Exam tomorrow" }
        if days > 1 { return "Exam in \(days) days" }
        return "Exam was \(abs(days)) days ago"
    }
}
