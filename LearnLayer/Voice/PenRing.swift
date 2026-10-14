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
        let centerX = rect.x + rect.width / 2
        let centerY = rect.y + rect.height / 2
        let radiusX = rect.width / 2 + 3
        let radiusY = rect.height / 2 + 2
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

    /// The rect to hand `HandDrawnCircle` so its loop goes around `glyph` and keeps
    /// `clearance` points between the stroke and every other glyph. Italic letters
    /// such as the `m` and `a` of `ma` almost touch, so on that side the loop moves
    /// in over the edge of its own glyph, and grows taller to stay around it.
    static func rect(around glyph: MarkRect, avoiding others: InkMask?, clearance: Double = 0.6) -> MarkRect {
        guard let others, glyph.width > 0, glyph.height > 0 else { return glyph }
        let blocked = others.dilated(by: lineWidth / 2 + clearance)
        func hits(_ rect: MarkRect) -> Int {
            points(in: rect).reduce(0) { $0 + (blocked.contains(x: $1.x, y: $1.y) ? 1 : 0) }
        }
        if hits(glyph) == 0 { return glyph }
        let sideLimit = 3 + glyph.width * 0.3
        let edgeLimit = 2 + glyph.height * 0.3
        let sides = Array(stride(from: 0.0, through: sideLimit, by: 0.5))
        let edges = Array(stride(from: -4.0, through: edgeLimit, by: 1))
        var best: (rect: MarkRect, hits: Int, cost: Double)?
        for left in sides {
            for right in sides where glyph.width - left - right > 1 {
                for top in edges {
                    for bottom in edges where glyph.height - top - bottom > 1 {
                        let rect = MarkRect(
                            x: glyph.x + left,
                            y: glyph.y + top,
                            width: glyph.width - left - right,
                            height: glyph.height - top - bottom
                        )
                        let cost = left + right + max(0, top) + max(0, bottom) + 0.25 * (max(0, -top) + max(0, -bottom))
                        if let best, best.hits == 0, cost >= best.cost { continue }
                        let count = hits(rect)
                        if let current = best, count > current.hits || (count == current.hits && cost >= current.cost) {
                            continue
                        }
                        best = (rect, count, cost)
                    }
                }
            }
        }
        return best?.rect ?? glyph
    }
}
