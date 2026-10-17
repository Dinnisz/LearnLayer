//
//  MascotStart.swift
//  LearnLayer
//

import CoreGraphics
import Foundation

/// Where the tutor's body is, in a figure's own units, when a figure whose sphere is that
/// body begins its trip.
enum MascotStart {
    /// `resting`: the body's resting point in window coordinates. `canvas`: where the figure is
    /// drawn, in the same coordinates. The figure fills the canvas edge to edge (width and
    /// height keep the canvas's aspect). The point is kept inside the picture, a sphere's
    /// radius from the edge, so the sphere starts in view. Nil when either is unknown.
    static func world(
        resting: CGPoint?, canvas: CGRect, width: Double, height: Double, radius: Double = 0.3
    ) -> Point2D? {
        guard let resting, canvas.width > 1, canvas.height > 1, width > 0, height > 0 else { return nil }
        let scale = min(Double(canvas.width) / width, Double(canvas.height) / height)
        guard scale > 0 else { return nil }
        let offsetX = (Double(canvas.width) - width * scale) / 2
        let offsetY = (Double(canvas.height) - height * scale) / 2
        let x = (Double(resting.x - canvas.minX) - offsetX) / scale
        let y = (Double(canvas.height) - (Double(resting.y - canvas.minY)) - offsetY) / scale
        let margin = min(radius, width / 2, height / 2)
        return Point2D(x: min(max(x, margin), width - margin), y: min(max(y, margin), height - margin))
    }
}
