//
//  TimingOverlay.swift
//  LearnLayer
//

import SwiftUI

/// The filled-in rows of a printed timing diagram, drawn in blue exactly on
/// the diagram, one row after another like a pen.
struct TimingOverlay: View {
    let diagram: TimingDiagram
    let levels: [String: [Int]]
    /// Converts a point on the PDF page to this view.
    let place: (CGPoint) -> CGPoint

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(diagram.rowsToFill.enumerated()), id: \.offset) { index, row in
                if let rowLevels = levels[row.name] {
                    Waveform(path: path(for: row, levels: rowLevels), delay: Double(index) * 0.7, reduceMotion: reduceMotion)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func path(for row: TimingDiagram.Row, levels: [Int]) -> Path {
        var path = Path()
        func y(_ level: Int) -> CGFloat { level == 1 ? row.highY : row.lowY }
        let xs = [diagram.xStart] + diagram.boundaries.map(\.x) + [diagram.xEnd]
        var level = levels.first ?? 0
        path.move(to: place(CGPoint(x: xs[0], y: y(level))))
        for interval in 0..<min(levels.count, xs.count - 1) {
            let next = levels[interval]
            if next != level {
                path.addLine(to: place(CGPoint(x: xs[interval], y: y(next))))
                level = next
            }
            path.addLine(to: place(CGPoint(x: xs[interval + 1], y: y(level))))
        }
        return path
    }

    private struct Waveform: View {
        let path: Path
        let delay: Double
        let reduceMotion: Bool

        @State private var progress: CGFloat = 0

        var body: some View {
            path
                .trim(from: 0, to: reduceMotion ? 1 : progress)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .opacity(reduceMotion ? progress : 1)
                .shadow(color: Color.accentColor.opacity(0.4), radius: 3)
                .onAppear {
                    withAnimation((reduceMotion ? Animation.easeIn(duration: 0.3) : .easeInOut(duration: 1.0)).delay(delay)) {
                        progress = 1
                    }
                }
        }
    }
}
