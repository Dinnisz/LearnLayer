//
//  ExplanationLayout.swift
//  LearnLayer
//

import CoreGraphics
import Foundation

/// How an open explanation is laid out under the question: its words on the left in a
/// readable measure, the drawings, animations and figures on the right. A window too
/// narrow for both stacks them in one column. Also where the tutor's body rests while
/// the explanation is open: beside the content, not in a far corner.
struct ExplanationLayout: Equatable {
    enum Arrangement: Equatable {
        /// Words on the left, figures on the right.
        case sideBySide
        /// One column: the figures follow the words.
        case stacked
    }

    var arrangement: Arrangement
    /// The whole explanation: words, gutter and figures.
    var panelWidth: CGFloat
    /// The column of words.
    var textWidth: CGFloat
    /// The column of figures on the right. Nil when stacked.
    var figureWidth: CGFloat?
    /// Between the words and the figures.
    var gutter: CGFloat
    /// Where the body's centre rests, from the panel's top-left corner.
    var mascotHome: CGPoint

    /// Narrower windows stack the figures under the words, unless they are short (compact),
    /// where stacking would push the figure out of sight.
    static let sideBySideMinimumWidth: CGFloat = 720
    /// Lines longer than this are hard to read; the figures take the rest.
    static let readableMeasure: CGFloat = 720
    static let compactReadableMeasure: CGFloat = 800
    /// Below this the words would wrap every few words: stack instead.
    static let textMinimum: CGFloat = 300
    static let compactTextMinimum: CGFloat = 200
    /// The figure column's usual share of the width, and its sizes.
    static let figureShare: CGFloat = 0.42
    static let compactFigureShare: CGFloat = 0.38
    static let figureMaximum: CGFloat = 520
    static let compactFigureMaximum: CGFloat = 190
    /// A wide window gives the figure what the words cannot use, up to this.
    static let wideFigureMaximum: CGFloat = 640

    /// Whether the figures may go beside the words. They do, unless the words would then
    /// be too narrow to read (`make` decides that).
    static func wantsSideBySide(windowWidth: CGFloat, hasFigure: Bool, compact: Bool, scale: CGFloat = 1) -> Bool {
        hasFigure && (compact || windowWidth >= sideBySideMinimumWidth * scale)
    }

    /// - Parameters:
    ///   - windowWidth: the stage's width.
    ///   - margin: the stage's margin on each side.
    ///   - stackedWidth: the width of the work when it is one column (`Stage.workWidth`).
    ///   - hasFigure: the explanation has a figure, a graph or a drawing to show.
    ///   - compact: a short window (`Stage.isCompact`).
    ///   - mascotSize: the body's side, in points.
    ///   - scale: the stage's `StageScale` factor: every measure here grows with the letters.
    static func make(
        windowWidth: CGFloat, margin: CGFloat, stackedWidth: CGFloat, hasFigure: Bool, compact: Bool,
        mascotSize: CGFloat = CGFloat(VoiceMascot.size), scale: CGFloat = 1
    ) -> ExplanationLayout {
        let content = max(0, windowWidth - 2 * margin)
        let gutter: CGFloat = (compact ? 12 : 32) * scale
        if wantsSideBySide(windowWidth: windowWidth, hasFigure: hasFigure, compact: compact, scale: scale) {
            let share = compact ? compactFigureShare : figureShare
            let cap = (compact ? compactFigureMaximum : figureMaximum) * scale
            let measure = (compact ? compactReadableMeasure : readableMeasure) * scale
            var figure = min(cap, content * share)
            let text = min(measure, content - gutter - figure)
            if text >= (compact ? compactTextMinimum : textMinimum) * scale {
                if !compact, text >= measure {
                    // The words are at their measure: the figure takes the spare room.
                    figure = max(figure, min(wideFigureMaximum * scale, content - gutter - text))
                }
                let panel = text + gutter + figure
                return ExplanationLayout(
                    arrangement: .sideBySide, panelWidth: panel, textWidth: text, figureWidth: figure, gutter: gutter,
                    mascotHome: home(panelWidth: panel, contentWidth: content, mascotSize: mascotSize)
                )
            }
        }
        let width = min(max(0, stackedWidth), content)
        return ExplanationLayout(
            arrangement: .stacked, panelWidth: width, textWidth: width, figureWidth: nil, gutter: 0,
            mascotHome: home(panelWidth: width, contentWidth: content, mascotSize: mascotSize)
        )
    }

    /// Beside the panel's top-right corner when the window has room on that side; otherwise
    /// just above that corner, over the figures, never out past the stage's margin.
    static func home(panelWidth: CGFloat, contentWidth: CGFloat, mascotSize: CGFloat) -> CGPoint {
        let half = mascotSize / 2
        let spare = contentWidth - panelWidth
        if spare >= mascotSize + 16 {
            return CGPoint(x: panelWidth + 12 + half, y: half)
        }
        return CGPoint(x: max(half, min(panelWidth, contentWidth) - half), y: -half - 4)
    }
}

/// How much of a view the Dock and the menu bar cover. `viewOnScreen` and `visibleFrame`
/// are AppKit screen rectangles (origin at the bottom left, y up); the result is the
/// covered strip on each edge, in the view's own points (origin at the top left, y down).
/// A Dock on the bottom, left or right, and a Dock that auto-hides, all show up here:
/// auto-hide leaves `visibleFrame` the same as the screen on that edge, so the strip is zero.
nonisolated struct MascotScreenClearance: Equatable, Sendable {
    var left: CGFloat = 0
    var top: CGFloat = 0
    var right: CGFloat = 0
    var bottom: CGFloat = 0

    static let none = MascotScreenClearance()

    /// Gap kept between the body and the Dock or the menu bar, past the covered strip.
    static let margin: CGFloat = 12

    static func overlap(viewOnScreen: CGRect, visibleFrame: CGRect) -> MascotScreenClearance {
        MascotScreenClearance(
            left: max(0, visibleFrame.minX - viewOnScreen.minX),
            top: max(0, viewOnScreen.maxY - visibleFrame.maxY),
            right: max(0, viewOnScreen.maxX - visibleFrame.maxX),
            bottom: max(0, visibleFrame.minY - viewOnScreen.minY)
        )
    }

    /// Distance from an edge to the body's centre. `base` is that distance with nothing
    /// covering the edge (it already includes half the body). A covered strip pushes the
    /// centre out to the visible edge, plus `margin`.
    func centerInset(base: Double, overlap: CGFloat, half: Double) -> Double {
        guard overlap > 0 else { return base }
        return max(base, half + Double(overlap) + Double(Self.margin))
    }
}

/// Where the tutor's body rests on the exercise stage: beside the open explanation when the
/// stage gives a spot near it, else in the corner the student chose. There is one body;
/// this only says where it waits, and a figure's trip starts from that same point.
/// `clearance` is the part of the stage the Dock or menu bar covers, so a corner on that
/// edge sits in `visibleFrame` instead of under the Dock.
enum MascotHome {
    /// Kept this far from the stage's edges, so the whole body stays in view.
    static let edgeInset: CGFloat = 4

    /// `anchor`: the spot beside the content, in the stage's coordinates, or nil.
    static func point(
        corner: MascotCorner, in size: CGSize, anchor: CGPoint?,
        mascotSize: Double = VoiceMascot.size, clearance: MascotScreenClearance = .none
    ) -> MascotPoint {
        let half = mascotSize / 2
        if let anchor, anchor.x.isFinite, anchor.y.isFinite {
            let inset = half + Double(edgeInset)
            let minX = clearance.centerInset(base: inset, overlap: clearance.left, half: half)
            let minY = clearance.centerInset(base: inset, overlap: clearance.top, half: half)
            let maxX = max(minX, Double(size.width) - clearance.centerInset(base: inset, overlap: clearance.right, half: half))
            let maxY = max(minY, Double(size.height) - clearance.centerInset(base: inset, overlap: clearance.bottom, half: half))
            return MascotPoint(x: min(max(Double(anchor.x), minX), maxX), y: min(max(Double(anchor.y), minY), maxY))
        }
        let inset = 20 + half
        let left = clearance.centerInset(base: inset, overlap: clearance.left, half: half)
        let right = Double(size.width) - clearance.centerInset(base: inset, overlap: clearance.right, half: half)
        let top = clearance.centerInset(base: inset, overlap: clearance.top, half: half)
        let bottom = Double(size.height) - clearance.centerInset(base: inset, overlap: clearance.bottom, half: half)
        switch corner {
        case .bottomTrailing: return MascotPoint(x: right, y: bottom)
        case .bottomLeading: return MascotPoint(x: left, y: bottom)
        case .topTrailing: return MascotPoint(x: right, y: top)
        case .topLeading: return MascotPoint(x: left, y: top)
        }
    }
}
