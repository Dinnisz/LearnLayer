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
    /// Extra clearance past the stroke centre line for antialiased ink at `TypesetInk.scale`.
    static let strokeFringe = 0.5 / 3.0
    /// Wall-clock budget for one glyph's ring search (`TypesetInk.glyph`).
    static let glyphBudgetMs = 20.0

    /// A hard time limit for ring placement so one symbol cannot spin forever.
    struct Budget: Sendable {
        private let endNanoseconds: UInt64

        init(milliseconds: Double = PenRing.glyphBudgetMs) {
            let now = DispatchTime.now().uptimeNanoseconds
            endNanoseconds = now + UInt64(max(1, milliseconds) * 1_000_000)
        }

        var expired: Bool { DispatchTime.now().uptimeNanoseconds > endNanoseconds }
    }

    private static var glyphBudget: Budget?

    /// Runs `body` with a per-glyph time budget for every `PenRing` search loop.
    static func withGlyphBudget<T>(_ milliseconds: Double = glyphBudgetMs, _ body: () throws -> T) rethrows -> T {
        glyphBudget = Budget(milliseconds: milliseconds)
        defer { glyphBudget = nil }
        return try body()
    }

    private static var budgetExpired: Bool { glyphBudget?.expired == true }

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
    /// The least measured gap a drawn ring must keep, in points, once spread and lift
    /// are settled. Slightly above `clearance` so the stroke clears antialiased edges.
    static let ringGap = 2.0
    /// The least gap, in points, between the glyph's own ink and the inside of its stroke.
    static let margin = 1.0
    /// The most a ring may be wider than tall, or taller than wide.
    static let maximumAspect = 1.4
    /// The furthest, in points, the neighbours move aside for a ring.
    static let maximumSpread = 8.0

    /// The loop's ellipse has radii `rect.width / 2 + padX` and `rect.height / 2 + padY`.
    private static let padX = 3.0
    private static let padY = 2.0
    /// The loop's smallest wobble, as a share of its ellipse.
    private static let narrowest = 0.955

    /// How far the neighbours on each side move away while a glyph is ringed, in points.
    struct Spread: Equatable, Sendable {
        var left: Double
        var right: Double

        static let none = Spread(left: 0, right: 0)
        var isNone: Bool { left <= 0 && right <= 0 }
    }

    /// The rect to hand `HandDrawnCircle` for a round ring around one glyph: the
    /// smallest loop, at most `maximumAspect` wide or tall, whose stroke keeps
    /// `margin` points off every ink pixel of the glyph and goes all the way around
    /// it. The neighbours do not squeeze it; when they are too close the formula is
    /// spread apart around the glyph instead (`spread`). `own` is the glyph's ink;
    /// without it the glyph's box stands in.
    static func ring(around glyph: MarkRect, own: InkMask? = nil) -> MarkRect {
        guard glyph.width > 0, glyph.height > 0 else { return glyph }
        let ink = inkPoints(of: glyph, own: own)
        let hull = convexHull(of: ink.points)
        let pixel = 0.5 * 2.0.squareRoot() / ink.scale
        let inset = lineWidth / 2 + margin + pixel
        let centreX = glyph.x + glyph.width / 2
        let centreY = glyph.y + glyph.height / 2
        var ratios: [Double] = []
        for step in -8...8 { ratios.append(pow(maximumAspect, Double(step) / 8)) }
        var best: (cost: Double, x: Double, y: Double, radiusX: Double, radiusY: Double)?
        for shiftX in outward(limit: 1.5, step: 0.25) {
            guard !budgetExpired else { break }
            for shiftY in outward(limit: 1.5, step: 0.25) {
                guard !budgetExpired else { break }
                let x = centreX + shiftX, y = centreY + shiftY
                for ratio in ratios {
                    var reach = 0.0
                    for point in hull {
                        let dx = point.x - x, dy = (point.y - y) / ratio
                        reach = max(reach, dx * dx + dy * dy)
                    }
                    reach = reach.squareRoot()
                    let radiusX = max(padX + 0.1, (reach + inset) / narrowest)
                    let radiusY = max(padY + 0.1, (ratio * reach + inset) / narrowest)
                    guard max(radiusX, radiusY) / min(radiusX, radiusY) <= maximumAspect else { continue }
                    let cost = radiusX * radiusY + 0.5 * (abs(shiftX) + abs(shiftY))
                    if best == nil || cost < best!.cost { best = (cost, x, y, radiusX, radiusY) }
                }
            }
        }
        guard var shape = best else { return glyph }
        func rect() -> MarkRect {
            MarkRect(
                x: shape.x - shape.radiusX + padX, y: shape.y - shape.radiusY + padY,
                width: 2 * (shape.radiusX - padX), height: 2 * (shape.radiusY - padY)
            )
        }
        for _ in 0..<24 where !budgetExpired && !encloses(rect(), ink: ink.points, pixel: pixel, margin: margin) {
            shape.radiusX += 0.25
            shape.radiusY += 0.25
        }
        // The fit assumed the loop's narrowest wobble all round; take back what the real loop allows.
        var shrinking = true
        while shrinking && !budgetExpired {
            shrinking = false
            for axis in 0..<2 {
                let before = shape
                if axis == 0 { shape.radiusX -= 0.1 } else { shape.radiusY -= 0.1 }
                let fits = shape.radiusX > padX && shape.radiusY > padY
                    && max(shape.radiusX, shape.radiusY) / min(shape.radiusX, shape.radiusY) <= maximumAspect
                    && encloses(rect(), ink: ink.points, pixel: pixel, margin: margin)
                if fits { shrinking = true } else { shape = before }
            }
        }
        return rect()
    }

    /// True when the loop drawn for `ring` goes round every ink pixel of `mask`, its
    /// stroke at least `margin` points from each.
    static func encloses(_ ring: MarkRect, ink mask: InkMask, margin: Double = PenRing.margin) -> Bool {
        let ink = inkPoints(of: MarkRect(x: 0, y: 0, width: 1, height: 1), own: mask)
        let pixel = 0.5 * 2.0.squareRoot() / ink.scale
        return encloses(ring, ink: ink.points, pixel: pixel, margin: margin)
    }

    private static func encloses(_ ring: MarkRect, ink: [(x: Double, y: Double)], pixel: Double, margin: Double) -> Bool {
        let loop = points(in: ring)
        let reach = lineWidth / 2 + margin + pixel
        for point in ink {
            guard winding(of: point, around: loop) != 0 else { return false }
            if distance(from: point, to: loop) < reach { return false }
        }
        return true
    }

    /// Width over height of the ring's ellipse, or the other way, whichever is at least 1.
    static func aspect(of ring: MarkRect) -> Double {
        let shape = ellipse(of: ring)
        return max(shape.radiusX, shape.radiusY) / max(min(shape.radiusX, shape.radiusY), 1e-9)
    }

    /// The other ink in three parts: whole glyphs left of `glyph`, whole glyphs right
    /// of it, and anything that straddles it, such as a bar drawn over it, which stays put.
    struct Parts: Equatable, Sendable {
        var left: InkMask
        var middle: InkMask
        var right: InkMask
        /// Per row of the mask, the first column that does not move left. Nil when
        /// no line through the gaps keeps the left glyphs whole; they then stay put.
        var leftCut: [Int]?
        /// Per row, the first column that moves right. Nil like `leftCut`.
        var rightCut: [Int]?

        /// The part a pixel of the formula image belongs to: -1 left, 0 middle, 1 right.
        /// Every pixel of a glyph, its faint edge too, goes with the glyph.
        func side(row: Int, column: Int) -> Int {
            if let leftCut, leftCut.indices.contains(row), column < leftCut[row] { return -1 }
            if let rightCut, rightCut.indices.contains(row), column >= rightCut[row] { return 1 }
            return 0
        }
    }

    /// `others` split around the glyph, with the lines that cut the formula image
    /// between the parts through the blank between glyphs. `own` is the glyph's ink;
    /// without it the glyph's box stands in.
    static func split(_ others: InkMask, own: InkMask? = nil, around glyph: MarkRect) -> Parts {
        let width = others.width, height = others.height
        var left = [Bool](repeating: false, count: others.bits.count)
        var right = left
        var middle = left
        let centre = glyph.x + glyph.width / 2
        var pieces: [(indices: [Int], low: Int, high: Int, side: Int)] = components(of: others).map { component in
            let columns = component.map { $0 % width }
            let lowColumn = columns.min() ?? 0, highColumn = columns.max() ?? 0
            let low = Double(lowColumn) / others.scale, high = Double(highColumn + 1) / others.scale
            let middleX = (low + high) / 2
            let side: Int
            if middleX < centre, high < glyph.x + glyph.width * 0.75 {
                side = -1
            } else if middleX > centre, low > glyph.x + glyph.width * 0.25 {
                side = 1
            } else {
                side = 0
            }
            return (component, lowColumn, highColumn, side)
        }
        // Ink that straddles the glyph, such as a fraction bar or a radical, holds
        // what sits over or under it: those glyphs stay with it.
        var holding = true
        while holding {
            holding = false
            let held = pieces.filter { $0.side == 0 }
            for index in pieces.indices where pieces[index].side != 0 {
                let piece = pieces[index]
                if held.contains(where: { $0.low <= piece.high && piece.low <= $0.high }) {
                    pieces[index].side = 0
                    holding = true
                }
            }
        }
        // A thin neighbour, such as `=`, is not a bar over the glyph: it moves with its side.
        // Anything still tied to a wide middle piece, such as a numerator on a fraction bar, stays.
        let narrow = max(0.35 * glyph.height, 0.5)
        let wideMiddle = pieces.filter {
            $0.side == 0 && Double($0.high - $0.low + 1) / others.scale > narrow
        }
        func sharesColumns(_ a: (low: Int, high: Int), _ b: (low: Int, high: Int)) -> Bool {
            a.low <= b.high && b.low <= a.high
        }
        for index in pieces.indices where pieces[index].side == 0 {
            let piece = pieces[index]
            let pieceWidth = Double(piece.high - piece.low + 1) / others.scale
            guard pieceWidth <= narrow else { continue }
            if wideMiddle.contains(where: { sharesColumns((piece.low, piece.high), ($0.low, $0.high)) }) { continue }
            let middleX = (Double(piece.low) + Double(piece.high + 1)) / (2 * others.scale)
            pieces[index].side = middleX < centre ? -1 : 1
        }
        for piece in pieces {
            for index in piece.indices {
                switch piece.side {
                case -1: left[index] = true
                case 1: right[index] = true
                default: middle[index] = true
                }
            }
        }
        var symbol = [Bool](repeating: false, count: others.bits.count)
        if let own, own.width == width, own.height == height {
            symbol = own.bits
        } else {
            let x0 = max(0, Int((glyph.x * others.scale).rounded(.down)))
            let x1 = min(width, Int(((glyph.x + glyph.width) * others.scale).rounded(.up)))
            let y0 = max(0, Int((glyph.y * others.scale).rounded(.down)))
            let y1 = min(height, Int(((glyph.y + glyph.height) * others.scale).rounded(.up)))
            for row in y0..<max(y0, y1) {
                for column in x0..<max(x0, x1) { symbol[row * width + column] = true }
            }
        }
        let still: [Bool] = zip(symbol, middle).map { $0 || $1 }
        let fixedForLeft: [Bool] = zip(still, right).map { $0 || $1 }
        let fixedForRight: [Bool] = zip(still, left).map { $0 || $1 }
        let leftCut = cut(moving: left, from: fixedForLeft, width: width, height: height, towardsLeft: true)
        let rightCut = cut(moving: right, from: fixedForRight, width: width, height: height, towardsLeft: false)
        if leftCut == nil {
            for index in left.indices where left[index] { middle[index] = true; left[index] = false }
        }
        if rightCut == nil {
            for index in right.indices where right[index] { middle[index] = true; right[index] = false }
        }
        func mask(_ bits: [Bool]) -> InkMask { InkMask(width: width, height: height, scale: others.scale, bits: bits) }
        return Parts(left: mask(left), middle: mask(middle), right: mask(right), leftCut: leftCut, rightCut: rightCut)
    }

    /// Thin ink left in `middle`, such as `=`, that should move with a side but was
    /// held by a bar. It is peeled onto `left` or `right` when it does not share
    /// columns with a wide middle piece.
    static func peelThinMiddle(_ parts: Parts, around glyph: MarkRect) -> Parts {
        let width = parts.middle.width, height = parts.middle.height
        let scale = parts.middle.scale
        let narrow = max(0.35 * glyph.height, 0.5)
        let centre = glyph.x + glyph.width / 2
        func sharesColumns(_ a: (Int, Int), _ b: (Int, Int)) -> Bool { a.0 <= b.1 && b.0 <= a.1 }
        let wide = PenRing.components(of: parts.middle).compactMap { component -> (Int, Int)? in
            let columns = component.map { $0 % width }
            let low = columns.min() ?? 0, high = columns.max() ?? 0
            let pieceWidth = Double(high - low + 1) / scale
            return pieceWidth > narrow ? (low, high) : nil
        }
        var middle = parts.middle.bits, left = parts.left.bits, right = parts.right.bits
        for component in PenRing.components(of: parts.middle) {
            let columns = component.map { $0 % width }
            let low = columns.min() ?? 0, high = columns.max() ?? 0
            let pieceWidth = Double(high - low + 1) / scale
            guard pieceWidth <= narrow else { continue }
            if wide.contains(where: { sharesColumns((low, high), $0) }) { continue }
            let middleX = (Double(low) + Double(high + 1)) / (2 * scale)
            for index in component {
                middle[index] = false
                if middleX < centre { left[index] = true } else { right[index] = true }
            }
        }
        func mask(_ bits: [Bool]) -> InkMask { InkMask(width: width, height: height, scale: scale, bits: bits) }
        return Parts(
            left: mask(left), middle: mask(middle), right: mask(right),
            leftCut: parts.leftCut, rightCut: parts.rightCut
        )
    }

    /// Per row, a column between the moving ink and the fixed ink, in the middle of
    /// the blank between them. Nil when in some row fixed ink lies on the moving side.
    private static func cut(moving: [Bool], from fixed: [Bool], width: Int, height: Int, towardsLeft: Bool) -> [Int]? {
        guard moving.contains(true) else { return nil }
        var bounds: [(low: Int, high: Int)?] = []
        for row in 0..<height {
            var movingEdge: Int?, fixedEdge: Int?
            for column in 0..<width {
                let index = row * width + column
                if moving[index] {
                    movingEdge = towardsLeft ? column : (movingEdge ?? column)
                }
                if fixed[index] {
                    fixedEdge = towardsLeft ? (fixedEdge ?? column) : column
                }
            }
            // The cut is a column boundary: on the left side, columns before it move.
            let low: Int, high: Int
            if towardsLeft {
                low = movingEdge.map { $0 + 1 } ?? 0
                high = fixedEdge ?? width
            } else {
                low = fixedEdge.map { $0 + 1 } ?? 0
                high = movingEdge ?? width
            }
            guard low <= high else { return nil }
            bounds.append(movingEdge == nil && fixedEdge == nil ? nil : (low, high))
        }
        let known = bounds.compactMap { $0 }
        let lows = known.map(\.low).max() ?? 0, highs = known.map(\.high).min() ?? width
        let middle = (lows + highs) / 2
        return bounds.map { bound in
            guard var bound else { return middle }
            if bound.high - bound.low >= 2 {
                bound.low += 1
                bound.high -= 1
            }
            return min(max(middle, bound.low), bound.high)
        }
    }

    /// Each glyph of `mask`: its connected ink, as indices into the mask.
    static func components(of mask: InkMask) -> [[Int]] {
        let width = mask.width, height = mask.height
        var seen = [Bool](repeating: false, count: mask.bits.count)
        var found: [[Int]] = []
        for start in mask.bits.indices where mask.bits[start] && !seen[start] {
            var component: [Int] = []
            var queue = [start]
            seen[start] = true
            while let index = queue.popLast() {
                component.append(index)
                let row = index / width, column = index % width
                for dy in -1...1 {
                    for dx in -1...1 {
                        let r = row + dy, c = column + dx
                        guard r >= 0, r < height, c >= 0, c < width else { continue }
                        let next = r * width + c
                        if mask.bits[next], !seen[next] {
                            seen[next] = true
                            queue.append(next)
                        }
                    }
                }
            }
            found.append(component)
        }
        return found
    }

    /// The least gap between moved neighbours and the glyphs that stay, in points.
    static let glyphGap = 1.0

    /// How far the left and the right neighbours must move, in quarter points up to
    /// `limit`, so the ring keeps `clearance` from them. Ink that straddles the glyph
    /// does not move. `fixed` is the ink that stays put, the glyph's own included: a
    /// side stops short rather than ever pass within `glyphGap` of it on the way,
    /// unless it started closer and only moves away.
    static func spread(
        ring: MarkRect, left: InkMask, right: InkMask, fixed: InkMask? = nil,
        clearance: Double = PenRing.clearance, limit: Double = PenRing.maximumSpread
    ) -> Spread {
        let near = outerBounds(of: ring)
        let window = MarkRect(
            x: near.x - clearance - limit - 1, y: near.y - clearance - 1,
            width: near.width + 2 * (clearance + limit + 1), height: near.height + 2 * (clearance + 1)
        )
        func needed(_ mask: InkMask, direction: Double) -> Double {
            let squares = inkSquares(of: mask, within: window)
            guard !squares.isEmpty else { return 0 }
            let reach = clearance + lineWidth / 2
            let moving = edgeSquares(of: mask)
            let still = fixed.map(edgeSquares(of:)) ?? []
            let floor = min(glyphGap, gap(moving, offsetX: 0, to: still, upTo: glyphGap))
            var shift = 0.0
            var steps = 0
            while shift < limit, steps < 40, !budgetExpired,
                  nearest(ring, squares: squares, offsetX: direction * shift, below: reach) < reach {
                let next = shift + 0.25
                if gap(moving, offsetX: direction * next, to: still, upTo: glyphGap) < floor { break }
                shift = next
                steps += 1
            }
            return min(shift, limit)
        }
        return Spread(left: needed(left, direction: -1), right: needed(right, direction: 1))
    }

    /// The least gap from the ring to other ink once the neighbours have moved by `spread`.
    /// Only middle ink that overlaps `middleBand` counts, so a rule above the ring does
    /// not block a ring that sits under it with room between.
    static func gap(
        of ring: MarkRect, left: InkMask, middle: InkMask, right: InkMask, spread: Spread,
        middleBand: MarkRect? = nil
    ) -> Double {
        let mid = middleBand.map { gap(of: ring, to: middle, within: $0) } ?? gap(of: ring, to: middle)
        return min(
            gap(of: ring, to: left, offsetX: -spread.left),
            mid,
            gap(of: ring, to: right, offsetX: spread.right)
        )
    }

    /// The vertical band of middle ink that can block a ring around `glyph`.
    static func middleBand(around ring: MarkRect) -> MarkRect {
        let pad = clearance + lineWidth / 2
        return MarkRect(x: ring.x - pad, y: ring.y - pad, width: ring.width + 2 * pad, height: ring.height + 2 * pad)
    }

    /// When middle ink sits only above the ring, such as a radical rule, ink higher up
    /// does not block the ring under it. When ink is both above and below, every middle
    /// pixel still counts, so a glyph walled in by bars cannot lift away.
    static func liftMiddleBand(ring: MarkRect, middle: InkMask) -> MarkRect? {
        let size = 1 / middle.scale
        let top = ring.y - clearance
        let bottom = ring.y + ring.height + clearance
        var above = false, below = false
        for row in 0..<middle.height {
            let y = Double(row) * size
            for column in 0..<middle.width where middle.bits[row * middle.width + column] {
                if y + size <= top { above = true }
                if y >= bottom { below = true }
            }
        }
        if above && below { return nil }
        return above ? middleBand(around: ring) : nil
    }

    /// Nudges `spread` until the ring keeps `clearance` from every side, or `limit`.
    static func refineSpread(
        ring: MarkRect, left: InkMask, middle: InkMask, right: InkMask, fixed: InkMask, spread: Spread,
        middleBand: MarkRect? = nil, minimumClearance: Double = clearance, limit: Double = maximumSpread
    ) -> Spread {
        var spread = spread
        let iterations = min(Int(limit * 8), 32)
        for _ in 0..<iterations where !budgetExpired {
            let clear = gap(of: ring, left: left, middle: middle, right: right, spread: spread, middleBand: middleBand)
            if clear >= minimumClearance { return spread }
            let gl = gap(of: ring, to: left, offsetX: -spread.left)
            let gm = middleBand.map { gap(of: ring, to: middle, within: $0) } ?? gap(of: ring, to: middle)
            let gr = gap(of: ring, to: right, offsetX: spread.right)
            var next = spread
            if gl <= gm && gl <= gr && spread.left + 0.25 <= limit { next.left += 0.25 }
            else if gr <= gm && gr <= gl && spread.right + 0.25 <= limit { next.right += 0.25 }
            else if gm <= gl && gm <= gr {
                if spread.left + 0.25 <= limit { next.left += 0.25 }
                if spread.right + 0.25 <= limit { next.right += 0.25 }
            } else { break }
            if next.left == spread.left && next.right == spread.right { break }
            spread = next
        }
        return spread
    }

    /// Shifts the ring sideways when spread alone cannot reach `minimumClearance`.
    static func nudgeRing(
        ring: MarkRect, left: InkMask, middle: InkMask, right: InkMask, fixed: InkMask, spread aside: Spread,
        minimumClearance: Double = ringGap
    ) -> (ring: MarkRect, spread: Spread, clear: Double) {
        func scored(_ ring: MarkRect, _ spread: Spread) -> (Spread, Double) {
            let clear = gap(of: ring, left: left, middle: middle, right: right, spread: spread)
            return (spread, clear)
        }
        var bestRing = ring
        var (bestSpread, bestClear) = scored(ring, aside)
        for shift in outward(limit: 2.5, step: 0.25) where shift != 0 && !budgetExpired {
            let candidate = MarkRect(x: ring.x + shift, y: ring.y, width: ring.width, height: ring.height)
            var spread = PenRing.spread(ring: candidate, left: left, right: right, fixed: fixed)
            spread = refineSpread(
                ring: candidate, left: left, middle: middle, right: right, fixed: fixed, spread: spread,
                minimumClearance: minimumClearance
            )
            let clear = gap(of: candidate, left: left, middle: middle, right: right, spread: spread)
            if clear >= minimumClearance { return (candidate, spread, clear) }
            if clear > bestClear { bestRing = candidate; bestSpread = spread; bestClear = clear }
        }
        return (bestRing, bestSpread, bestClear)
    }

    /// The most the glyph itself moves up or down off a bar that straddles it.
    static let maximumLift = 8.0

    /// When ink that straddles the glyph, such as a fraction bar or the rule of a
    /// radical, leaves no room for its ring, the glyph moves up or down off it, the
    /// least it can, one pixel row at a time up to `limit`. Returns that move in points
    /// (down is positive) and the sideways spread that goes with it, or nil when no
    /// move gives the ring `clearance` from all other ink without bringing the glyph
    /// closer to any of it.
    static func lift(
        ring: MarkRect, own: InkMask, parts: Parts, limit: Double = PenRing.maximumLift
    ) -> (lift: Double, spread: Spread)? {
        let rows = Int((limit * own.scale).rounded(.down))
        guard rows > 0 else { return nil }
        let ownEdges = edgeSquares(of: own)
        let othersEdges = edgeSquares(of: parts.left) + edgeSquares(of: parts.middle) + edgeSquares(of: parts.right)
        let floor = min(glyphGap, gap(ownEdges, offsetX: 0, to: othersEdges, upTo: glyphGap))
        for step in 1...rows where !budgetExpired {
            for sign in [1, -1] {
                guard !budgetExpired else { break }
                let rowsMoved = sign * step
                let lift = Double(rowsMoved) / own.scale
                let lifted = MarkRect(x: ring.x, y: ring.y + lift, width: ring.width, height: ring.height)
                let outer = outerBounds(of: lifted)
                let near = MarkRect(x: outer.x - 3, y: outer.y - 3, width: outer.width + 6, height: outer.height + 6)
                guard gap(of: lifted, to: parts.middle, within: near) >= clearance else { continue }
                guard gap(ownEdges, offsetX: 0, offsetY: lift, to: othersEdges, upTo: glyphGap) >= floor else { continue }
                let moved = shifted(own, rows: rowsMoved)
                let fixed = InkMask(
                    width: own.width, height: own.height, scale: own.scale,
                    bits: zip(moved.bits, parts.middle.bits).map { $0 || $1 }
                )
                let aside = PenRing.spread(ring: lifted, left: parts.left, right: parts.right, fixed: fixed)
                if gap(of: lifted, left: parts.left, middle: parts.middle, right: parts.right, spread: aside) >= clearance {
                    return (lift, aside)
                }
            }
        }
        return nil
    }

    /// True when the ring keeps `ringGap` to other ink on the stroked loop, within the glyph budget.
    static func meetsRingGap(
        of ring: MarkRect, left: InkMask, middle: InkMask, right: InkMask, spread: Spread
    ) -> Bool {
        let fast = gap(of: ring, left: left, middle: middle, right: right, spread: spread)
        if fast >= ringGap { return true }
        if fast < clearance || budgetExpired { return false }
        return strokedGap(of: ring, left: left, middle: middle, right: right, spread: spread) >= ringGap
    }

    /// Gap from the stroked loop to edge ink only, including line width and antialias fringe.
    static func strokedGap(
        of ring: MarkRect, left: InkMask, middle: InkMask, right: InkMask, spread: Spread
    ) -> Double {
        min(
            strokedGap(of: ring, to: left, offsetX: -spread.left),
            strokedGap(of: ring, to: middle),
            strokedGap(of: ring, to: right, offsetX: spread.right)
        )
    }

    static func strokedGap(of ring: MarkRect, to mask: InkMask, within: MarkRect? = nil, offsetX: Double = 0) -> Double {
        let squares = inkEdgeSquares(of: mask, within: within.map {
            MarkRect(x: $0.x - offsetX, y: $0.y, width: $0.width, height: $0.height)
        })
        guard !squares.isEmpty else { return .infinity }
        return strokeClearance(ring: ring, squares: squares, offsetX: offsetX)
    }

    private static func inkEdgeSquares(of mask: InkMask, within: MarkRect?) -> [MarkRect] {
        let size = 1 / mask.scale
        return edgeIndices(of: mask).compactMap { index in
            let square = MarkRect(
                x: Double(index % mask.width) * size, y: Double(index / mask.width) * size, width: size, height: size
            )
            if let within, !SpeechMarkLayout.intersects(square, within) { return nil }
            return square
        }
    }

    /// `mask` moved `rows` pixel rows down (up when negative). Ink moved off the image is dropped.
    static func shifted(_ mask: InkMask, rows: Int) -> InkMask {
        var bits = [Bool](repeating: false, count: mask.bits.count)
        for row in 0..<mask.height {
            let target = row + rows
            guard target >= 0, target < mask.height else { continue }
            for column in 0..<mask.width where mask.bits[row * mask.width + column] {
                bits[target * mask.width + column] = true
            }
        }
        return InkMask(width: mask.width, height: mask.height, scale: mask.scale, bits: bits)
    }

    /// The least gap, in points, between the ink of `moved`, shifted `offsetX`, and
    /// the ink of `fixed`, or `limit` when none is closer than that.
    static func inkGap(_ moved: InkMask, offsetX: Double = 0, offsetY: Double = 0, to fixed: InkMask, upTo limit: Double) -> Double {
        gap(edgeSquares(of: moved), offsetX: offsetX, offsetY: offsetY, to: edgeSquares(of: fixed), upTo: limit)
    }

    private static func gap(_ moved: [MarkRect], offsetX: Double, offsetY: Double = 0, to b: [MarkRect], upTo limit: Double) -> Double {
        let a = moved.map { MarkRect(x: $0.x + offsetX, y: $0.y + offsetY, width: $0.width, height: $0.height) }
        guard let boxA = bounds(of: a), let boxB = bounds(of: b) else { return limit }
        func near(_ square: MarkRect, _ box: MarkRect) -> Bool {
            square.x < box.x + box.width + limit && box.x < square.x + square.width + limit
                && square.y < box.y + box.height + limit && box.y < square.y + square.height + limit
        }
        let nearA = a.filter { near($0, boxB) }, nearB = b.filter { near($0, boxA) }
        var least = limit
        for p in nearA {
            for q in nearB {
                let dx = max(0, q.x - p.x - p.width, p.x - q.x - q.width)
                let dy = max(0, q.y - p.y - p.height, p.y - q.y - q.height)
                least = min(least, (dx * dx + dy * dy).squareRoot())
            }
        }
        return least
    }

    /// Every pair of glyphs that move apart, one of them moved: a glyph of a moving
    /// side and a glyph that stays (the symbol and the ink over it), or one of each
    /// side. The gaps are in points, before and with the sides moved `fraction` of
    /// the way, capped at `limit`. Glyphs that move together keep their gap.
    static func glyphGaps(
        own: InkMask, parts: Parts, spread: Spread, fraction: Double = 1, upTo limit: Double = 3
    ) -> [(before: Double, after: Double)] {
        let fixed = InkMask(
            width: own.width, height: own.height, scale: own.scale,
            bits: zip(own.bits, parts.middle.bits).map { $0 || $1 }
        )
        func glyphs(_ mask: InkMask, offset: Double) -> [(squares: [MarkRect], offset: Double)] {
            let edges = Set(edgeIndices(of: mask))
            let size = 1 / mask.scale
            return components(of: mask).map { component in
                let squares = component.filter { edges.contains($0) }.map { index in
                    MarkRect(x: Double(index % mask.width) * size, y: Double(index / mask.width) * size, width: size, height: size)
                }
                return (squares, offset)
            }
        }
        let left = glyphs(parts.left, offset: -spread.left * fraction)
        let still = glyphs(fixed, offset: 0)
        let right = glyphs(parts.right, offset: spread.right * fraction)
        var pairs: [(before: Double, after: Double)] = []
        for (moving, others) in [(left, still + right), (right, still)] {
            for a in moving {
                for b in others {
                    let before = gap(a.squares, offsetX: 0, to: b.squares, upTo: limit)
                    let after = gap(a.squares, offsetX: a.offset - b.offset, to: b.squares, upTo: limit)
                    pairs.append((before, after))
                }
            }
        }
        return pairs
    }

    /// The squares of the pixels on the edge of the ink: the gap between two inks is
    /// always between two of these.
    private static func edgeSquares(of mask: InkMask) -> [MarkRect] {
        let size = 1 / mask.scale
        return edgeIndices(of: mask).map { index in
            MarkRect(x: Double(index % mask.width) * size, y: Double(index / mask.width) * size, width: size, height: size)
        }
    }

    private static func edgeIndices(of mask: InkMask) -> [Int] {
        func ink(_ row: Int, _ column: Int) -> Bool {
            row >= 0 && column >= 0 && row < mask.height && column < mask.width && mask.bits[row * mask.width + column]
        }
        var indices: [Int] = []
        for row in 0..<mask.height {
            for column in 0..<mask.width where mask.bits[row * mask.width + column] {
                guard !(ink(row - 1, column) && ink(row + 1, column) && ink(row, column - 1) && ink(row, column + 1)) else { continue }
                indices.append(row * mask.width + column)
            }
        }
        return indices
    }

    private static func bounds(of squares: [MarkRect]) -> MarkRect? {
        guard let first = squares.first else { return nil }
        var minX = first.x, minY = first.y, maxX = first.x + first.width, maxY = first.y + first.height
        for square in squares {
            minX = min(minX, square.x); minY = min(minY, square.y)
            maxX = max(maxX, square.x + square.width); maxY = max(maxY, square.y + square.height)
        }
        return MarkRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// The least distance, in points, from the edge of the loop drawn for `ring` to
    /// the ink of `mask`, counting only ink inside `within` when it is given, with
    /// that ink moved `offsetX` points sideways. Infinite when there is no such ink.
    static func gap(of ring: MarkRect, to mask: InkMask, within: MarkRect? = nil, offsetX: Double = 0) -> Double {
        let squares = inkSquares(of: mask, within: within.map {
            MarkRect(x: $0.x - offsetX, y: $0.y, width: $0.width, height: $0.height)
        })
        guard !squares.isEmpty else { return .infinity }
        return nearest(ring, squares: squares, offsetX: offsetX) - lineWidth / 2
    }

    private static func inkSquares(of mask: InkMask, within: MarkRect?) -> [MarkRect] {
        let size = 1 / mask.scale
        var squares: [MarkRect] = []
        for row in 0..<mask.height {
            for column in 0..<mask.width where mask.bits[row * mask.width + column] {
                let square = MarkRect(x: Double(column) * size, y: Double(row) * size, width: size, height: size)
                if let within, !SpeechMarkLayout.intersects(square, within) { continue }
                squares.append(square)
            }
        }
        return squares
    }

    /// The least distance from the loop's centre line to the squares moved `offsetX`.
    /// Stops early, with some distance under `below`, once one is that close.
    private static func nearest(_ ring: MarkRect, squares: [MarkRect], offsetX: Double, below: Double = -1) -> Double {
        let loop = points(in: ring)
        var samples: [(x: Double, y: Double)] = []
        for (start, end) in zip(loop, loop.dropFirst()) {
            for step in 0..<8 {
                let fraction = Double(step) / 8
                samples.append((start.x + (end.x - start.x) * fraction, start.y + (end.y - start.y) * fraction))
            }
        }
        if let last = loop.last { samples.append(last) }
        let minX = samples.map(\.x).min() ?? 0, maxX = samples.map(\.x).max() ?? 0
        let minY = samples.map(\.y).min() ?? 0, maxY = samples.map(\.y).max() ?? 0
        let ordered = squares.map { square -> (bound: Double, x: Double, square: MarkRect) in
            let x = square.x + offsetX
            let dx = max(0, x - maxX, minX - x - square.width)
            let dy = max(0, square.y - maxY, minY - square.y - square.height)
            return ((dx * dx + dy * dy).squareRoot(), x, square)
        }
        .sorted { $0.bound < $1.bound }
        var nearest = Double.infinity
        for entry in ordered {
            if entry.bound >= nearest { break }
            let square = entry.square
            for point in samples {
                let dx = max(0, entry.x - point.x, point.x - entry.x - square.width)
                let dy = max(0, square.y - point.y, point.y - square.y - square.height)
                nearest = min(nearest, (dx * dx + dy * dy).squareRoot())
            }
            if nearest < below { return nearest }
        }
        return nearest
    }

    /// Gap from the outer edge of the stroked loop to the ink squares, including antialias.
    private static func strokeClearance(ring: MarkRect, squares: [MarkRect], offsetX: Double) -> Double {
        let loop = points(in: ring)
        guard !loop.isEmpty, !squares.isEmpty else { return .infinity }
        let half = lineWidth / 2 + strokeFringe
        var nearest = Double.infinity
        for square in squares {
            let x0 = square.x + offsetX, x1 = x0 + square.width
            let y0 = square.y, y1 = y0 + square.height
            let probes: [(x: Double, y: Double)] = [
                ((x0 + x1) / 2, (y0 + y1) / 2),
                (x0, y0), (x1, y0), (x0, y1), (x1, y1),
            ]
            for point in probes {
                nearest = min(nearest, distance(from: point, to: loop))
            }
            if nearest <= half { return 0 }
        }
        return max(0, nearest - half)
    }

    private static func distance(from point: (x: Double, y: Double), to loop: [(x: Double, y: Double)]) -> Double {
        var nearest = Double.infinity
        for (start, end) in zip(loop, loop.dropFirst()) {
            nearest = min(nearest, distance(from: point, toSegmentFrom: start, to: end))
        }
        return nearest
    }

    private static func distance(
        from point: (x: Double, y: Double), toSegmentFrom start: (x: Double, y: Double), to end: (x: Double, y: Double)
    ) -> Double {
        let ex = end.x - start.x, ey = end.y - start.y
        let length = ex * ex + ey * ey
        let t = length > 0 ? min(1, max(0, ((point.x - start.x) * ex + (point.y - start.y) * ey) / length)) : 0
        let dx = start.x + t * ex - point.x, dy = start.y + t * ey - point.y
        return (dx * dx + dy * dy).squareRoot()
    }

    /// How many times the closed loop winds round `point`. The pen's overlap winds twice.
    private static func winding(of point: (x: Double, y: Double), around loop: [(x: Double, y: Double)]) -> Int {
        guard let first = loop.first else { return 0 }
        var count = 0
        for (start, end) in zip(loop, loop.dropFirst() + [first]) {
            let cross = (end.x - start.x) * (point.y - start.y) - (point.x - start.x) * (end.y - start.y)
            if start.y <= point.y {
                if end.y > point.y, cross > 0 { count += 1 }
            } else if end.y <= point.y, cross < 0 {
                count -= 1
            }
        }
        return count
    }

    /// The centres of the glyph's edge ink pixels, or a grid over its box.
    private static func inkPoints(of glyph: MarkRect, own: InkMask?) -> (points: [(x: Double, y: Double)], scale: Double) {
        if let own {
            let size = 1 / own.scale
            func ink(_ row: Int, _ column: Int) -> Bool {
                row >= 0 && column >= 0 && row < own.height && column < own.width && own.bits[row * own.width + column]
            }
            // Only the edge: the ink nearest anything outside it is always on its edge.
            var points: [(x: Double, y: Double)] = []
            for row in 0..<own.height {
                for column in 0..<own.width where own.bits[row * own.width + column] {
                    guard !(ink(row - 1, column) && ink(row + 1, column) && ink(row, column - 1) && ink(row, column + 1)) else { continue }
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

    /// The corners of the smallest convex outline round the points. The farthest any
    /// point reaches in any stretched direction is reached at one of these.
    private static func convexHull(of points: [(x: Double, y: Double)]) -> [(x: Double, y: Double)] {
        let sorted = points.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        guard sorted.count > 2 else { return sorted }
        func cross(_ o: (x: Double, y: Double), _ a: (x: Double, y: Double), _ b: (x: Double, y: Double)) -> Double {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        var lower: [(x: Double, y: Double)] = []
        for point in sorted {
            while lower.count >= 2, cross(lower[lower.count - 2], lower[lower.count - 1], point) <= 0 { lower.removeLast() }
            lower.append(point)
        }
        var upper: [(x: Double, y: Double)] = []
        for point in sorted.reversed() {
            while upper.count >= 2, cross(upper[upper.count - 2], upper[upper.count - 1], point) <= 0 { upper.removeLast() }
            upper.append(point)
        }
        return Array(lower.dropLast() + upper.dropLast())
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
