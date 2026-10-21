//
//  WeakSpotsView.swift
//  LearnLayer
//

import SwiftUI

/// The topics the student found hardest, each with its cards to practise again.
struct WeakSpotsView: View {
    let store: StudyStore
    let onOpen: ((ReviewCard) -> Void)?
    let onClose: () -> Void

    @State private var practising: StudyStore.TopicStanding?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let practising {
            ReviewView(store: store, cards: practising.cards, onOpen: onOpen) { self.practising = nil }
        } else {
            list
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Weak spots")
                .font(.title2.weight(.semibold))
            if store.weakSpots.isEmpty {
                Spacer()
                Text("Nothing yet. Topics where you needed help will show up here.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(store.weakSpots.prefix(12)) { standing in
                            row(standing)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 36)
        .padding(.top, 34)
        .padding(.bottom, 24)
        .frame(width: 620, height: 540, alignment: .topLeading)
        .background(.ultraThinMaterial)
        .foregroundStyle(.white)
        .background(Button("", action: onClose).keyboardShortcut(.cancelAction).opacity(0))
    }

    private func row(_ standing: StudyStore.TopicStanding) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: standing.topic)
                    .font(.system(size: 16, weight: .medium))
                Group {
                    if standing.topic == standing.subject {
                        Text("Needed help on \(standing.struggles) of \(standing.cards.count)")
                    } else {
                        Text("\(standing.subject) · needed help on \(standing.struggles) of \(standing.cards.count)")
                    }
                }
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            // How weak, as a short bar: full means help every time.
            Capsule()
                .fill(.white.opacity(0.15))
                .frame(width: 70, height: 5)
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.accentColor).frame(width: 70 * min(1, standing.weakness), height: 5)
                }
            Button("Practise") {
                if reduceMotion {
                    practising = standing
                } else {
                    withAnimation(.easeInOut(duration: 0.2)) { practising = standing }
                }
            }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
        }
    }
}
