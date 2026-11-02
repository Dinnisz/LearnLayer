//
//  SolveProgressLine.swift
//  LearnLayer
//
//  The line under «Resolução» while the solve is still going. One short phrase,
//  crossfaded into the next, in the same type and accent as the rest of the panel.
//

import SwiftUI

struct SolveProgressLine: View {
    var clock: SolveClock
    var startedAt: Date

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The furthest phrase already shown, so a late equation does not walk backwards.
    @State private var floor: SolveStage?

    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 0.4)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startedAt)
            let stage = SolveProgress.stage(clock: clock, elapsed: elapsed, notBefore: floor)
            phrase(stage)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: stage)
                .onChange(of: stage) { _, next in raise(next) }
                .onAppear { raise(stage) }
        }
        .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
        .accessibilityElement(children: .combine)
        .onChange(of: startedAt) { floor = nil }
    }

    private func raise(_ stage: SolveStage?) {
        guard let stage else { return }
        if floor.map({ stage.rawValue > $0.rawValue }) ?? true { floor = stage }
    }

    @ViewBuilder private func phrase(_ stage: SolveStage?) -> some View {
        if let stage {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .tint(.accentColor)
                Text(LocalizedStringKey(SolveProgress.phrase(stage, kind: clock.kind)))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(stage)
            .transition(reduceMotion ? .identity : .opacity)
        }
    }
}
