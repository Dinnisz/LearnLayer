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

    /// How far past the crop's bottom edge the label and arrow may reach (the lesson's: the room under a
    /// question is free, while above a spot they would cover the question's own words).
    var overshoot: CGFloat = 0

    /// How much ink the question has in a box of the crop (stage coordinates), 0...1; nil = no map.
    var inkIn: ((CGRect) -> Double)?

    private enum Side: CaseIterable { case below, above, trailing, leading }

    /// The gap that puts the label just outside the crop on that side, where nothing is written.
    private func edgeGap(_ side: Side) -> CGFloat {
        switch side {
        case .below: return max(bounds.maxY - region.maxY, 0) + 22
        case .above: return max(region.minY - bounds.minY, 0) + 22
        case .trailing: return max(bounds.maxX - region.maxX, 0) + 12
        case .leading: return max(region.minX - bounds.minX, 0) + 12
        }
    }

    private struct Placement {
        var side: Side
        var tail: CGPoint
        var label: CGPoint
        var cost: Double
    }

    /// Where the arrow starts and the label sits: the side of the spot where they cover the least of
    /// the question's ink (the free room under the crop counts), under the spot when it is a tie.
    private func placement(note: String?, arrow: Bool) -> Placement {
        let width = CGFloat((note ?? "").count) * 7.5 + 20, height: CGFloat = 26
        let near: CGFloat = arrow ? 30 : 12
        var best: Placement?
        for (order, choice) in (Side.allCases.flatMap { side in [(side, near), (side, near + 40), (side, edgeGap(side) )] }).enumerated() {
            let (side, gap) = choice
            let tail: CGPoint, label: CGPoint
            switch side {
            case .below:
                tail = CGPoint(x: region.midX, y: region.maxY + gap)
                label = CGPoint(x: region.midX, y: region.maxY + gap + 4 + height / 2)
            case .above:
                tail = CGPoint(x: region.midX, y: region.minY - gap)
                label = CGPoint(x: region.midX, y: region.minY - gap - 4 - height / 2)
            case .trailing:
                tail = CGPoint(x: region.maxX + gap, y: region.midY)
                label = CGPoint(x: region.maxX + gap + 4 + width / 2, y: region.midY)
            case .leading:
                tail = CGPoint(x: region.minX - gap, y: region.midY)
                label = CGPoint(x: region.minX - gap - 4 - width / 2, y: region.midY)
            }
            let box = note == nil ? CGRect.null : CGRect(x: label.x - width / 2, y: label.y - height / 2, width: width, height: height)
            let run: CGRect
            switch side {
            case .below: run = arrow ? CGRect(x: region.midX - 3, y: region.maxY, width: 6, height: gap) : .null
            case .above: run = arrow ? CGRect(x: region.midX - 3, y: region.minY - gap, width: 6, height: gap) : .null
            case .trailing: run = arrow ? CGRect(x: region.maxX, y: region.midY - 3, width: gap, height: 6) : .null
            case .leading: run = arrow ? CGRect(x: region.minX - gap, y: region.midY - 3, width: gap, height: 6) : .null
            }
            var cost = Double(order) * 0.02 + (gap > near ? 0.1 + Double(gap) / 2000 : 0)
            for (index, part) in [box, run].enumerated() where !part.isNull {
                // The label must not cover words; a thin arrow may cross a drawing.
                cost += (inkIn?(part.insetBy(dx: -3, dy: -2)) ?? 0) * (index == 0 ? 40 : 6)
                // Off the stage's room: the crop's width, and its bottom plus the free strip under it.
                if part.minX < bounds.minX - 4 || part.maxX > bounds.maxX + 4 || part.maxY > bounds.maxY + overshoot || part.minY < bounds.minY - 4 { cost += 10 }
            }
            if best == nil || cost < best!.cost { best = Placement(side: side, tail: tail, label: label, cost: cost) }
        }
        return best!
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if StepFocusGeometry.isArrow(focus) {
                let tip = CGPoint(x: region.midX, y: region.midY)
                // From the side where it covers the least, ending on the spot.
                let tail = placement(note: focus.note?.trimmingCharacters(in: .whitespacesAndNewlines), arrow: true).tail
                FocusArrow(tail: tail, tip: arrowTip(from: tail, to: tip))
                    .trim(from: 0, to: reduceMotion ? 1 : progress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            } else {
                HandDrawnMark(style: .circle, rect: region.insetBy(dx: -6, dy: -6), color: .accentColor, delay: 0.1)
            }
            if let note = focus.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                let place = placement(note: note, arrow: StepFocusGeometry.isArrow(focus))
                Text(verbatim: note)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1))
                    .fixedSize()
                    .position(place.label)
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
}
