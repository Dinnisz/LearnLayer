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

    /// Whether the box intersects any stroke (axes and curves when `faint` is true).
    func crossesStrokes(_ box: Rect, faint: Bool = true) -> Bool {
        let padded = box.padded(padding)
        if strokes.contains(where: { padded.crosses($0.0, $0.1) }) { return true }
        if faint, faintStrokes.contains(where: { padded.crosses($0.0, $0.1) }) { return true }
        return false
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

    /// Takes `box` where it is written, or the nearest clear spot within
    /// `reach` when that one touches a label, a dot or a stroke; where it
    /// is written when none is.
    mutating func nudge(_ box: Rect, step: Double, reach: Double) -> Rect {
        let written = box.kept(inside: bounds)
        var taken = written
        if cost(of: written) > 0 {
            for candidate in Self.around(written, step: step, reach: reach).dropFirst() {
                let moved = candidate.kept(inside: bounds)
                if cost(of: moved) == 0 {
                    taken = moved
                    break
                }
            }
        }
        labels.append(taken)
        return taken
    }

    /// A long label as two lines: before the coordinates it ends with,
    /// "g(0) = 4−e³ < 0" over "(0; −16,1)", else at the space nearest its
    /// middle. Nil for a single word.
    static func twoLines(_ text: String) -> (String, String)? {
        let words = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard words.count > 1 else { return nil }
        if words.last?.hasSuffix(")") == true,
           let open = words.lastIndex(where: { $0.hasPrefix("(") }), open > 0 {
            return (words[..<open].joined(separator: " "), words[open...].joined(separator: " "))
        }
        let total = words.joined(separator: " ").count
        var best = 1, bestImbalance = Int.max
        for split in 1..<words.count {
            let first = words[..<split].joined(separator: " ").count
            let imbalance = abs(2 * first + 1 - total)
            if imbalance < bestImbalance { (best, bestImbalance) = (split, imbalance) }
        }
        return (words[..<best].joined(separator: " "), words[best...].joined(separator: " "))
    }

    /// How a picture is drawn smaller and shifted so its fixed-size labels
    /// fit: a point (x, y) of it goes to centre + scale·(point − centre) + (dx, dy).
    struct Fit: Equatable {
        var scale: Double
        var dx: Double
        var dy: Double

        static let identity = Fit(scale: 1, dx: 0, dy: 0)

        func apply(_ point: Point, centre: Point) -> Point {
            (x: centre.x + scale * (point.x - centre.x) + dx, y: centre.y + scale * (point.y - centre.y) + dy)
        }
    }

    /// The largest scale, down to `minimumScale`, and the shift that keep
    /// every box inside `bounds` beside its point, and the picture inside
    /// `canvas`. Each box keeps its size and its offset from its point:
    /// text a small window draws larger than the picture's proportion (to
    /// stay legible) can spill over the edge, and only the picture, drawn a
    /// little smaller, makes room for it. The identity when all fits.
    static func fit(
        _ boxes: [(point: Point, box: Rect)], picture: Rect, canvas: Rect, bounds: Rect, minimumScale: Double = 0.7
    ) -> Fit {
        struct Item {
            var at: Double, low: Double, high: Double, min: Double, max: Double
        }
        func items(horizontal: Bool) -> [Item] {
            var items = boxes.map { entry -> Item in
                let at = horizontal ? entry.point.x : entry.point.y
                return Item(
                    at: at,
                    low: (horizontal ? entry.box.minX : entry.box.minY) - at,
                    high: (horizontal ? entry.box.maxX : entry.box.maxY) - at,
                    min: horizontal ? bounds.minX : bounds.minY, max: horizontal ? bounds.maxX : bounds.maxY
                )
            }
            for edge in horizontal ? [picture.minX, picture.maxX] : [picture.minY, picture.maxY] {
                items.append(Item(at: edge, low: 0, high: 0,
                                  min: horizontal ? canvas.minX : canvas.minY, max: horizontal ? canvas.maxX : canvas.maxY))
            }
            return items
        }
        let horizontal = items(horizontal: true), vertical = items(horizontal: false)
        let centre = (x: canvas.midX, y: canvas.midY)
        func shifts(_ items: [Item], scale: Double, centre: Double) -> (low: Double, high: Double) {
            var low = -Double.infinity, high = Double.infinity
            for item in items {
                let moved = centre + scale * (item.at - centre)
                low = Swift.max(low, item.min - moved - item.low)
                high = Swift.min(high, item.max - moved - item.high)
            }
            return (low, high)
        }
        func fits(_ scale: Double) -> Bool {
            let x = shifts(horizontal, scale: scale, centre: centre.x), y = shifts(vertical, scale: scale, centre: centre.y)
            return x.low <= x.high + 1e-9 && y.low <= y.high + 1e-9
        }
        var scale = 1.0
        if !fits(1) {
            var low = minimumScale, high = 1.0
            if fits(low) {
                for _ in 0..<40 {
                    let middle = (low + high) / 2
                    if fits(middle) { low = middle } else { high = middle }
                }
            }
            scale = low
        }
        func shift(_ range: (low: Double, high: Double)) -> Double {
            range.low <= range.high ? Swift.min(Swift.max(0, range.low), range.high) : (range.low + range.high) / 2
        }
        return Fit(
            scale: scale,
            dx: shift(shifts(horizontal, scale: scale, centre: centre.x)),
            dy: shift(shifts(vertical, scale: scale, centre: centre.y))
        )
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
