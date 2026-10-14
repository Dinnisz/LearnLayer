//
//  PenRing.swift
//  LearnLayer
//

import Foundation

/// Ink in a typeset formula, at `scale` pixels per point, origin at the top left.
nonisolated struct InkMask: Equatable, Sendable {
    var width: Int
    var height: Int
    var scale: Double
    var bits: [Bool]

    init(width: Int, height: Int, scale: Double, bits: [Bool]) {
        self.width = max(0, width)
        self.height = max(0, height)
        self.scale = scale > 0 ? scale : 1
        self.bits = bits.count == self.width * self.height ? bits : [Bool](repeating: false, count: self.width * self.height)
    }

    /// Boxes in points painted as ink.
    init(boxes: [MarkRect], width: Double, height: Double, scale: Double = 4) {
        let columns = Int((width * scale).rounded(.up))
        let rows = Int((height * scale).rounded(.up))
        var bits = [Bool](repeating: false, count: max(0, columns * rows))
        for box in boxes {
            let x0 = max(0, Int((box.x * scale).rounded(.down)))
            let x1 = min(columns, Int(((box.x + box.width) * scale).rounded(.up)))
            let y0 = max(0, Int((box.y * scale).rounded(.down)))
            let y1 = min(rows, Int(((box.y + box.height) * scale).rounded(.up)))
            guard x0 < x1, y0 < y1 else { continue }
            for row in y0..<y1 {
                for column in x0..<x1 { bits[row * columns + column] = true }
            }
        }
        self.init(width: columns, height: rows, scale: scale, bits: bits)
    }

    /// True when the point, in points, is on ink. Outside the mask is blank.
    func contains(x: Double, y: Double) -> Bool {
        guard x.isFinite, y.isFinite else { return false }
        let column = Int((x * scale).rounded(.down))
        let row = Int((y * scale).rounded(.down))
        guard column >= 0, row >= 0, column < width, row < height else { return false }
        return bits[row * width + column]
    }

    /// Ink grown by `radius` points on every side, as a square pen.
    func dilated(by radius: Double) -> InkMask {
        let reach = max(0, Int((radius * scale).rounded(.up)))
        guard reach > 0, width > 0, height > 0 else { return self }
        var across = [Bool](repeating: false, count: bits.count)
        for row in 0..<height {
            var counts = [Int](repeating: 0, count: width + 1)
            for column in 0..<width {
                counts[column + 1] = counts[column] + (bits[row * width + column] ? 1 : 0)
            }
            for column in 0..<width {
                let low = max(0, column - reach)
                let high = min(width, column + reach + 1)
                across[row * width + column] = counts[high] - counts[low] > 0
            }
        }
        var grown = [Bool](repeating: false, count: bits.count)
        for column in 0..<width {
            var counts = [Int](repeating: 0, count: height + 1)
            for row in 0..<height {
                counts[row + 1] = counts[row] + (across[row * width + column] ? 1 : 0)
            }
            for row in 0..<height {
                let low = max(0, row - reach)
                let high = min(height, row + reach + 1)
                grown[row * width + column] = counts[high] - counts[low] > 0
            }
        }
        return InkMask(width: width, height: height, scale: scale, bits: grown)
    }
}

/// The loop a teacher draws around one symbol. `HandDrawnCircle` strokes these points.
nonisolated enum PenRing {
    static let lineWidth = 2.2

    /// A loop a little larger than `rect`, wobbling, that does not quite close on itself.
    static func points(in rect: MarkRect, samples: Int = 72) -> [(x: Double, y: Double)] {
        let (centerX, centerY, radiusX, radiusY) = ellipse(of: rect)
        let start = -0.65 * Double.pi
        let sweep = 2.18 * Double.pi
        let count = max(samples, 8)
        return (0...count).map { index in
            let fraction = Double(index) / Double(count)
            let angle = start + sweep * fraction
            let wobble = 1 + 0.045 * sin(angle * 3 + 0.7) + 0.05 * fraction
            return (centerX + radiusX * wobble * cos(angle), centerY + radiusY * wobble * sin(angle))
        }
    }

    /// The ellipse the loop for `rect` wobbles around.
    static func ellipse(of rect: MarkRect) -> (centreX: Double, centreY: Double, radiusX: Double, radiusY: Double) {
        (rect.x + rect.width / 2, rect.y + rect.height / 2, rect.width / 2 + padX, rect.height / 2 + padY)
    }

    /// True when the point is inside the loop's ellipse.
    static func encloses(_ rect: MarkRect, x: Double, y: Double) -> Bool {
        let shape = ellipse(of: rect)
        let dx = (x - shape.centreX) / shape.radiusX
        let dy = (y - shape.centreY) / shape.radiusY
        return dx * dx + dy * dy < 1
    }

    /// Everything the loop for `rect` covers, the stroke width included.
    static func outerBounds(of rect: MarkRect) -> MarkRect {
        let loop = points(in: rect)
        let half = lineWidth / 2
        let xs = loop.map(\.x)
        let ys = loop.map(\.y)
        let minX = (xs.min() ?? rect.x) - half
        let minY = (ys.min() ?? rect.y) - half
        return MarkRect(
            x: minX, y: minY,
            width: (xs.max() ?? rect.x + rect.width) + half - minX,
            height: (ys.max() ?? rect.y + rect.height) + half - minY
        )
    }

    /// The least gap, in points, between the edge of the stroke and other ink.
    static let clearance = 1.5

    /// The loop's ellipse has radii `rect.width / 2 + padX` and `rect.height / 2 + padY`.
    private static let padX = 3.0
    private static let padY = 2.0

    /// The rect to hand `HandDrawnCircle` so its loop goes around `glyph` and keeps
    /// `clearance` points between the stroke and every other glyph. When the usual
    /// loop would come closer, as with the italic `m` and `a` of `ma`, the loop is an
    /// ellipse fitted to the glyph's own ink: it may be narrower, taller or off
    /// centre, and cuts over the edge of its own glyph rather than near a neighbour.
    /// `own` is the glyph's ink; without it the glyph's box stands in.
    static func rect(
        around glyph: MarkRect, own: InkMask? = nil, avoiding others: InkMask?, clearance: Double = PenRing.clearance
    ) -> MarkRect {
        guard let others, glyph.width > 0, glyph.height > 0 else { return glyph }
        let blocked = others.dilated(by: lineWidth / 2 + clearance)
        func hits(_ rect: MarkRect, upTo limit: Int) -> Int {
            var count = 0
            for point in points(in: rect) where blocked.contains(x: point.x, y: point.y) {
                count += 1
                if count >= limit { break }
            }
            return count
        }
        if hits(glyph, upTo: 1) == 0 { return glyph }

        let ink = inkPoints(of: glyph, own: own)
        let unit = 1 / (ink.scale * ink.scale)
        let centreX = glyph.x + glyph.width / 2
        let centreY = glyph.y + glyph.height / 2
        let naturalX = glyph.width / 2 + padX
        let naturalY = glyph.height / 2 + padY
        let half = lineWidth / 2
        let minimumX = padX + 0.25
        let minimumY = max(padY + 0.25, naturalY - 2)
        let maximumY = naturalY + glyph.height * 0.6 + 2

        var best: (rect: MarkRect, hits: Int, cost: Double, shape: Ellipse)?
        func search(widths: [Double], shifts: [Double], lifts: [Double], heights: [Double]) {
            for radiusX in widths where radiusX >= minimumX && radiusX <= naturalX {
                for shift in shifts where abs(shift) <= glyph.width / 2 {
                    for lift in lifts {
                        for radiusY in heights where radiusY >= minimumY && radiusY <= maximumY {
                            let shape = 0.2 * (naturalX - radiusX) + 0.1 * abs(radiusY - naturalY)
                                + 0.3 * abs(shift) + 0.3 * abs(lift)
                            if let best, best.hits == 0, shape >= best.cost { continue }
                            let rect = MarkRect(
                                x: centreX + shift - radiusX + padX,
                                y: centreY + lift - radiusY + padY,
                                width: 2 * (radiusX - padX),
                                height: 2 * (radiusY - padY)
                            )
                            let count = hits(rect, upTo: best.map { $0.hits + 1 } ?? .max)
                            if let current = best, count > current.hits { continue }
                            let ceiling = best.flatMap { count == $0.hits ? $0.cost : nil } ?? .infinity
                            let innerX = radiusX - half
                            let innerY = radiusY - half
                            var cost = shape
                            for point in ink.points {
                                let dx = (point.x - centreX - shift) / innerX
                                let dy = (point.y - centreY - lift) / innerY
                                if dx * dx + dy * dy > 1 {
                                    cost += unit
                                    if cost >= ceiling { break }
                                }
                            }
                            if cost >= ceiling { continue }
                            best = (rect, count, cost, Ellipse(radiusX: radiusX, shift: shift, lift: lift, radiusY: radiusY))
                        }
                    }
                }
            }
        }
        search(
            widths: Array(stride(from: naturalX, through: minimumX, by: -0.5)),
            shifts: outward(limit: glyph.width / 2, step: 0.5),
            lifts: outward(limit: 2, step: 1),
            heights: Array(stride(from: minimumY, through: maximumY, by: 1))
        )
        if let coarse = best?.shape {
            func around(_ value: Double, reach: Double, step: Double) -> [Double] {
                outward(limit: reach, step: step).map { value + $0 }
            }
            search(
                widths: around(coarse.radiusX, reach: 0.5, step: 0.125),
                shifts: around(coarse.shift, reach: 0.5, step: 0.125),
                lifts: around(coarse.lift, reach: 1, step: 0.25),
                heights: around(coarse.radiusY, reach: 1, step: 0.25)
            )
        }
        return best?.rect ?? glyph
    }

    private struct Ellipse {
        var radiusX: Double
        var shift: Double
        var lift: Double
        var radiusY: Double
    }

    /// The least distance, in points, from the edge of the loop drawn for `ring` to
    /// the ink of `mask`, counting only ink inside `within` when it is given.
    /// Infinite when there is no such ink.
    static func gap(of ring: MarkRect, to mask: InkMask, within: MarkRect? = nil) -> Double {
        let size = 1 / mask.scale
        var squares: [MarkRect] = []
        for row in 0..<mask.height {
            for column in 0..<mask.width where mask.bits[row * mask.width + column] {
                let square = MarkRect(x: Double(column) * size, y: Double(row) * size, width: size, height: size)
                if let within, !SpeechMarkLayout.intersects(square, within) { continue }
                squares.append(square)
            }
        }
        guard !squares.isEmpty else { return .infinity }
        let loop = points(in: ring)
        var nearest = Double.infinity
        for (start, end) in zip(loop, loop.dropFirst()) {
            for step in 0...8 {
                let fraction = Double(step) / 8
                let x = start.x + (end.x - start.x) * fraction
                let y = start.y + (end.y - start.y) * fraction
                for square in squares {
                    let dx = max(0, square.x - x, x - square.x - square.width)
                    let dy = max(0, square.y - y, y - square.y - square.height)
                    nearest = min(nearest, (dx * dx + dy * dy).squareRoot())
                }
            }
        }
        return nearest - lineWidth / 2
    }

    /// The centres of the glyph's ink pixels, or a grid over its box.
    private static func inkPoints(of glyph: MarkRect, own: InkMask?) -> (points: [(x: Double, y: Double)], scale: Double) {
        if let own {
            let size = 1 / own.scale
            var points: [(x: Double, y: Double)] = []
            for row in 0..<own.height {
                for column in 0..<own.width where own.bits[row * own.width + column] {
                    points.append(((Double(column) + 0.5) * size, (Double(row) + 0.5) * size))
                }
            }
            if !points.isEmpty { return (points, own.scale) }
        }
        let scale = 4.0
        let columns = max(1, Int((glyph.width * scale).rounded(.up)))
        let rows = max(1, Int((glyph.height * scale).rounded(.up)))
        var points: [(x: Double, y: Double)] = []
        for row in 0..<rows {
            for column in 0..<columns {
                points.append((glyph.x + (Double(column) + 0.5) / scale, glyph.y + (Double(row) + 0.5) / scale))
            }
        }
        return (points, scale)
    }

    /// 0, then ±step, ±2·step, … up to `limit`, so the nearest offsets are tried first.
    private static func outward(limit: Double, step: Double) -> [Double] {
        var values = [0.0]
        var offset = step
        while offset <= limit + 1e-9 {
            values.append(offset)
            values.append(-offset)
            offset += step
        }
        return values
    }
}
