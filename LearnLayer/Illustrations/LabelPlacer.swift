//
//  LabelPlacer.swift
//  LearnLayer
//

import Foundation

/// Where a label goes in a picture: the nearest spot to its anchor that
/// covers no other label, dot or stroke and stays inside the picture; when
/// no spot is clear, the one that covers least. Any units work: view points
/// for the renderers, world units for the templates.
struct LabelPlacer {
    struct Rect: Equatable {
        var minX: Double
        var minY: Double
        var maxX: Double
        var maxY: Double

        init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
            self.minX = minX
            self.minY = minY
            self.maxX = maxX
            self.maxY = maxY
        }

        init(centreX: Double, centreY: Double, width: Double, height: Double) {
            self.init(minX: centreX - width / 2, minY: centreY - height / 2, maxX: centreX + width / 2, maxY: centreY + height / 2)
        }

        var width: Double { maxX - minX }
        var height: Double { maxY - minY }
        var midX: Double { (minX + maxX) / 2 }
        var midY: Double { (minY + maxY) / 2 }

        func padded(_ amount: Double) -> Rect {
            Rect(minX: minX - amount, minY: minY - amount, maxX: maxX + amount, maxY: maxY + amount)
        }

        func moved(_ dx: Double, _ dy: Double) -> Rect {
            Rect(minX: minX + dx, minY: minY + dy, maxX: maxX + dx, maxY: maxY + dy)
        }

        func intersects(_ other: Rect) -> Bool {
            minX < other.maxX && maxX > other.minX && minY < other.maxY && maxY > other.minY
        }

        func contains(_ x: Double, _ y: Double) -> Bool {
            x >= minX && x <= maxX && y >= minY && y <= maxY
        }

        /// How far `point` is from the box: 0 inside it.
        func distance(to point: (x: Double, y: Double)) -> Double {
            let dx = Swift.max(minX - point.x, 0, point.x - maxX), dy = Swift.max(minY - point.y, 0, point.y - maxY)
            return (dx * dx + dy * dy).squareRoot()
        }

        /// The segment a–b passes through the box.
        func crosses(_ a: (Double, Double), _ b: (Double, Double)) -> Bool { entry(a, b) != nil }

        /// How far along a–b (0 at a, 1 at b) the segment first meets the box;
        /// nil when it misses it (Liang–Barsky clipping).
        func entry(_ a: (Double, Double), _ b: (Double, Double)) -> Double? {
            if max(a.0, b.0) < minX || min(a.0, b.0) > maxX || max(a.1, b.1) < minY || min(a.1, b.1) > maxY { return nil }
            var low = 0.0, high = 1.0
            let dx = b.0 - a.0, dy = b.1 - a.1
            for (p, q) in [(-dx, a.0 - minX), (dx, maxX - a.0), (-dy, a.1 - minY), (dy, maxY - a.1)] {
                if abs(p) < 1e-12 {
                    if q < 0 { return nil }
                    continue
                }
                let t = q / p
                if p < 0 { low = max(low, t) } else { high = min(high, t) }
                if low > high { return nil }
            }
            return low
        }

        /// Moved the least to lie inside `bounds` (its top-left corner when it is bigger).
        func kept(inside bounds: Rect) -> Rect {
            let dx = maxX > bounds.maxX ? bounds.maxX - maxX : 0
            let dy = maxY > bounds.maxY ? bounds.maxY - maxY : 0
            var rect = moved(dx, dy)
            if rect.minX < bounds.minX { rect = rect.moved(bounds.minX - rect.minX, 0) }
            if rect.minY < bounds.minY { rect = rect.moved(0, bounds.minY - rect.minY) }
            return rect
        }
    }

    typealias Point = (x: Double, y: Double)

    /// The picture, already inset by its margin.
    var bounds: Rect
    /// Labels already placed. A new label never covers one.
    var labels: [Rect] = []
    /// Dots of points, which a label must not cover either.
    var dots: [Rect] = []
    /// Lines, edges and curves as segments: a label sits beside them.
    var strokes: [(Point, Point)] = []
    /// Light lines (an axis, a plane's outline) a label may cross rather
    /// than sit far from its point.
    var faintStrokes: [(Point, Point)] = []
    /// Space kept between a label and anything it must not touch.
    var padding: Double = 0

    init(bounds: Rect, padding: Double = 0) {
        self.bounds = bounds
        self.padding = padding
    }

    /// A polyline as strokes: a curve's samples, an outline.
    mutating func addStroke(_ points: [Point]) {
        for (a, b) in zip(points, points.dropFirst()) { strokes.append((a, b)) }
    }

    /// What a box covers: a label or a dot outweighs any number of strokes,
    /// and a stroke thirty faint ones. The name of the point `owner` also
    /// pays for lying nearer another dot, where it would be read as that
    /// one's. Counting stops once it reaches `limit`, which is all a comparison needs.
    func cost(of box: Rect, limit: Int = .max, owner: Point? = nil) -> Int {
        let padded = box.padded(padding)
        var cost = 0
        for label in labels where label.intersects(padded) {
            cost += 10_000
            if cost >= limit { return cost }
        }
        for dot in dots where dot.intersects(padded) {
            cost += 10_000
            if cost >= limit { return cost }
        }
        if let owner {
            let own = box.distance(to: owner)
            if dots.contains(where: { box.distance(to: (x: $0.midX, y: $0.midY)) < own - 1e-9 }) {
                cost += 5_000
                if cost >= limit { return cost }
            }
        }
        for stroke in strokes where padded.crosses(stroke.0, stroke.1) {
            cost += 90
            if cost >= limit { return cost }
        }
        for stroke in faintStrokes where padded.crosses(stroke.0, stroke.1) {
            cost += 3
            if cost >= limit { return cost }
        }
        return cost
    }

    /// The first clear box in `candidates`, each kept inside the picture;
    /// else the one covering least, the earlier on a tie. It is then taken.
    /// A label naming the point `owner` also pays for distance: a line and a
    /// half further from it costs as much as crossing a faint stroke.
    @discardableResult
    mutating func place(_ candidates: [Rect], for owner: Point? = nil) -> Rect {
        var best: (box: Rect, cost: Int)?
        for candidate in candidates {
            let box = candidate.kept(inside: bounds)
            let far = owner.map { Int(2 * box.distance(to: $0) / max(box.height, 1e-9)) } ?? 0
            if let best, best.cost <= far { continue }
            let cost = far + cost(of: box, limit: best.map { $0.cost - far } ?? .max, owner: owner)
            if best == nil || cost < best!.cost { best = (box, cost) }
            if owner == nil, cost == 0 { break }
        }
        let box = best?.box ?? candidates.first?.kept(inside: bounds) ?? bounds
        labels.append(box)
        return box
    }

    /// Takes `box` where it is, so later labels keep clear of it.
    mutating func pin(_ box: Rect) -> Rect {
        let kept = box.kept(inside: bounds)
        labels.append(kept)
        return kept
    }

    /// Sixteen directions, in degrees: the corners first (above right, above
    /// left, below right, below left), then the sides, then between.
    static let directions: [Double] = [45, 135, -45, -135, 0, 180, 90, -90, 22.5, 157.5, -22.5, -157.5, 67.5, 112.5, -67.5, -112.5]

    /// Boxes of `width` × `height` beside `anchor`, nearest first: the box's
    /// near corner or side `gap` from it, then one `step` further each ring,
    /// out to `reach`. `towards` (degrees) puts that side first in each ring.
    /// `yUp` says which way "above" is: world units grow up, view points down.
    static func beside(
        _ anchor: Point, width: Double, height: Double, gap: Double, step: Double, reach: Double,
        towards preferred: Double? = nil, yUp: Bool
    ) -> [Rect] {
        let order: [Double] = preferred.map { angle in
            directions.sorted { difference($0, angle) < difference($1, angle) }
        } ?? directions
        var boxes: [Rect] = []
        var radius = gap
        while radius <= reach + 1e-9 {
            for degrees in order {
                let angle = degrees * .pi / 180
                let cx = cos(angle), cy = sin(angle) * (yUp ? 1 : -1)
                let sx = abs(cx) < 1e-9 ? 0 : (cx > 0 ? 1.0 : -1.0)
                let sy = abs(cy) < 1e-9 ? 0 : (cy > 0 ? 1.0 : -1.0)
                boxes.append(Rect(
                    centreX: anchor.x + cx * radius + sx * width / 2,
                    centreY: anchor.y + cy * radius + sy * height / 2,
                    width: width, height: height
                ))
            }
            radius += step
        }
        return boxes
    }

    /// `box` where it is, then moved one `step` further each ring, out to `reach`.
    static func around(_ box: Rect, step: Double, reach: Double) -> [Rect] {
        var boxes = [box]
        var radius = step
        while radius <= reach + 1e-9 {
            for degrees in directions {
                let angle = degrees * .pi / 180
                boxes.append(box.moved(cos(angle) * radius, sin(angle) * radius))
            }
            radius += step
        }
        return boxes
    }

    private static func difference(_ a: Double, _ b: Double) -> Double {
        let d = abs((a - b).truncatingRemainder(dividingBy: 360))
        return min(d, 360 - d)
    }
}
