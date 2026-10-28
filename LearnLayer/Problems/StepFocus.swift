//
//  StepFocus.swift
//  LearnLayer
//

import SwiftUI

/// Where in the question's crop a step is about, from the model's normalised box.
nonisolated enum StepFocusGeometry {
    /// The least a side is given, as a share of the crop, so a point is still a spot.
    static let minimumShare = 0.08
    /// How far the region is magnified, at most.
    static let maximumZoom: CGFloat = 2.4

    /// The box in a crop drawn at `size` (origin top-left), kept inside it; nil when it is
    /// not a box (not numbers, empty, or wholly outside).
    static func rect(_ focus: ProblemSolution.Focus, in size: CGSize) -> CGRect? {
        let values = [focus.x, focus.y, focus.w, focus.h]
        guard size.width > 1, size.height > 1, values.allSatisfy(\.isFinite) else { return nil }
        let w = min(max(focus.w, minimumShare), 1), h = min(max(focus.h, minimumShare), 1)
        let x = min(max(focus.x, 0), 1 - w), y = min(max(focus.y, 0), 1 - h)
        guard focus.x < 1, focus.y < 1, focus.x + focus.w > 0, focus.y + focus.h > 0 else { return nil }
        return CGRect(x: x * size.width, y: y * size.height, width: w * size.width, height: h * size.height)
    }

    /// How far to magnify `region` in a crop of `size`: to about half its width, within
    /// reason and never past the crop.
    static func zoom(for region: CGRect, in size: CGSize) -> CGFloat {
        guard region.width > 0, region.height > 0 else { return 1 }
        let wanted = 0.5 * size.width / region.width
        let fits = min(size.width / region.width, size.height / region.height) * 0.95
        return max(1, min(maximumZoom, wanted, fits))
    }

    /// `region` scaled about its centre, which is where the loupe puts it.
    static func scaled(_ region: CGRect, by scale: CGFloat) -> CGRect {
        let width = region.width * scale, height = region.height * scale
        return CGRect(x: region.midX - width / 2, y: region.midY - height / 2, width: width, height: height)
    }

    static func isArrow(_ focus: ProblemSolution.Focus) -> Bool {
        focus.mark?.lowercased() == "arrow"
    }
}

/// A hand-drawn arrow that ends at `tip`, coming from `tail` in a slight curve.
struct FocusArrow: Shape {
    var tail: CGPoint
    var tip: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: tail)
        let mid = CGPoint(x: (tail.x + tip.x) / 2, y: (tail.y + tip.y) / 2)
        let dx = tip.x - tail.x, dy = tip.y - tail.y
        let length = max(hypot(dx, dy), 1)
        path.addQuadCurve(to: tip, control: CGPoint(x: mid.x - dy / length * 8, y: mid.y + dx / length * 8))
        let angle = atan2(dy, dx)
        for side in [-1.0, 1.0] {
            let wing = angle + .pi + side * 0.45
            path.move(to: tip)
            path.addLine(to: CGPoint(x: tip.x + cos(wing) * 10, y: tip.y + sin(wing) * 10))
        }
        return path
    }
}

/// The mark and label for the spot a step is about, drawn over the crop at `region`
/// (already where it is shown, magnified or not), in the accent: a ring or an arrow that
/// draws itself, and a few words beside it.
struct StepFocusMarks: View {
    let focus: ProblemSolution.Focus
    let region: CGRect
    /// The crop it is on, so the label stays inside it.
    let bounds: CGRect

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            if StepFocusGeometry.isArrow(focus) {
                let tip = CGPoint(x: region.midX, y: region.midY)
                // From the side with more room, ending on the middle of the spot.
                let fromAbove = region.minY - bounds.minY > bounds.maxY - region.maxY
                let tail = CGPoint(x: region.midX - 34, y: fromAbove ? region.minY - 34 : region.maxY + 34)
                FocusArrow(tail: tail, tip: arrowTip(from: tail, to: tip))
                    .trim(from: 0, to: reduceMotion ? 1 : progress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            } else {
                HandDrawnMark(style: .circle, rect: region.insetBy(dx: -6, dy: -6), color: .accentColor, delay: 0.1)
            }
            if let note = focus.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                let below = bounds.maxY - region.maxY >= region.minY - bounds.minY
                Text(verbatim: note)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1))
                    .fixedSize()
                    .position(labelCenter(note: note, below: below))
                    .opacity(progress)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(reduceMotion ? .easeIn(duration: 0.25) : .easeInOut(duration: 0.6).delay(0.1)) { progress = 1 }
        }
    }

    /// The tip stops at the edge of the spot, not in its middle, so the arrow does not cover it.
    private func arrowTip(from tail: CGPoint, to centre: CGPoint) -> CGPoint {
        let dx = centre.x - tail.x, dy = centre.y - tail.y
        let length = max(hypot(dx, dy), 1)
        let reach = min(region.width, region.height) / 2
        return CGPoint(x: centre.x - dx / length * reach, y: centre.y - dy / length * reach)
    }

    private func labelCenter(note: String, below: Bool) -> CGPoint {
        let width = CGFloat(note.count) * 7.5 + 20
        let x = min(max(region.midX, bounds.minX + width / 2), max(bounds.minX + width / 2, bounds.maxX - width / 2))
        return CGPoint(x: x, y: below ? region.maxY + 22 : region.minY - 22)
    }
}
