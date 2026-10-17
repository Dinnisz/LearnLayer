//
//  PremadeFigureAnimatedMultivariable.swift
//  LearnLayer
//

import Foundation

/// A view of space on the page: turn about the z axis, then tilt towards the viewer.
struct Projection3D {
    var azimuth: Double
    var elevation: Double

    /// Page coordinates (right, up) of a point of space.
    func project(_ x: Double, _ y: Double, _ z: Double) -> Point2D {
        let across = x * cos(azimuth) - y * sin(azimuth)
        let depth = x * sin(azimuth) + y * cos(azimuth)
        return Point2D(x: across, y: z * cos(elevation) + depth * sin(elevation))
    }
}

extension Anim {
    /// Where something that walks the world-space `points` is at time t: it leaves the first
    /// at `start` and reaches the last `duration` seconds later, at an even pace per leg.
    static func walk(_ points: [Point2D], start: Double, duration: Double) -> (x: String, y: String) {
        guard let first = points.first else { return ("0", "0") }
        var x = n(first.x), y = n(first.y)
        let legs = max(points.count - 1, 1)
        for index in 1..<max(points.count, 1) {
            let begin = start + duration * Double(index - 1) / Double(legs)
            let finish = start + duration * Double(index) / Double(legs)
            let ramp = Anim.ramp(begin, finish)
            x += " + (\(n(points[index].x - points[index - 1].x)))*\(ramp)"
            y += " + (\(n(points[index].y - points[index - 1].y)))*\(ramp)"
        }
        return (x, y)
    }
}

struct VectorSample: Equatable {
    var x: Double
    var y: Double
    var dx: Double
    var dy: Double
}

extension PremadeFigure {
    // MARK: Numerics

    /// The line segments where f = level, by marching squares on a grid over the box.
    static func contourSegments(_ field: PlottedField, level: Double, xLow: Double, xHigh: Double, yLow: Double, yHigh: Double,
                                columns: Int = 40, rows: Int = 24) -> [Segment2D] {
        let dx = (xHigh - xLow) / Double(columns), dy = (yHigh - yLow) / Double(rows)
        var values: [[Double]] = []
        for i in 0...columns {
            var column: [Double] = []
            for j in 0...rows { column.append(field.value(xLow + dx * Double(i), yLow + dy * Double(j))) }
            values.append(column)
        }
        func crossing(_ x1: Double, _ y1: Double, _ v1: Double, _ x2: Double, _ y2: Double, _ v2: Double) -> Point2D {
            let t = (level - v1) / (v2 - v1)
            return Point2D(x: x1 + (x2 - x1) * t, y: y1 + (y2 - y1) * t)
        }
        var segments: [Segment2D] = []
        for i in 0..<columns {
            for j in 0..<rows {
                let v00 = values[i][j], v10 = values[i + 1][j], v11 = values[i + 1][j + 1], v01 = values[i][j + 1]
                guard v00.isFinite, v10.isFinite, v11.isFinite, v01.isFinite else { continue }
                let x0 = xLow + dx * Double(i), y0 = yLow + dy * Double(j), x1 = x0 + dx, y1 = y0 + dy
                // Edges: 0 bottom, 1 right, 2 top, 3 left.
                var edge: [Point2D?] = [nil, nil, nil, nil]
                if (v00 >= level) != (v10 >= level) { edge[0] = crossing(x0, y0, v00, x1, y0, v10) }
                if (v10 >= level) != (v11 >= level) { edge[1] = crossing(x1, y0, v10, x1, y1, v11) }
                if (v01 >= level) != (v11 >= level) { edge[2] = crossing(x0, y1, v01, x1, y1, v11) }
                if (v00 >= level) != (v01 >= level) { edge[3] = crossing(x0, y0, v00, x0, y1, v01) }
                let present = edge.indices.filter { edge[$0] != nil }
                func join(_ a: Int, _ b: Int) {
                    if let p = edge[a], let q = edge[b] { segments.append(Segment2D(x1: p.x, y1: p.y, x2: q.x, y2: q.y)) }
                }
                if present.count == 2 {
                    join(present[0], present[1])
                } else if present.count == 4 {
                    let centreHigh = (v00 + v10 + v11 + v01) / 4 >= level
                    if centreHigh == (v00 >= level) { join(0, 1); join(2, 3) } else { join(0, 3); join(1, 2) }
                }
            }
        }
        return segments
    }

    /// ∇f at (x, y) by central differences.
    static func gradient(_ field: PlottedField, at x: Double, _ y: Double) -> Point2D? {
        let hx = 1e-5 * max(1, abs(x)), hy = 1e-5 * max(1, abs(y))
        let gx = (field.value(x + hx, y) - field.value(x - hx, y)) / (2 * hx)
        let gy = (field.value(x, y + hy) - field.value(x, y - hy)) / (2 * hy)
        guard gx.isFinite, gy.isFinite else { return nil }
        return Point2D(x: (gx * 1e6).rounded() / 1e6, y: (gy * 1e6).rounded() / 1e6)
    }

    /// Steps of fixed length uphill, from `start`, while inside the box and still climbing.
    static func gradientAscent(_ field: PlottedField, from start: Point2D, length: Double, steps: Int,
                               xLow: Double, xHigh: Double, yLow: Double, yHigh: Double) -> [Point2D] {
        var path = [start]
        for _ in 0..<steps {
            guard let last = path.last, let slope = gradient(field, at: last.x, last.y) else { break }
            let size = hypot(slope.x, slope.y)
            guard size > 1e-6 else { break }
            let next = Point2D(x: last.x + slope.x / size * length, y: last.y + slope.y / size * length)
            guard next.x >= xLow, next.x <= xHigh, next.y >= yLow, next.y <= yHigh,
                  field.value(next.x, next.y) > field.value(last.x, last.y) else { break }
            path.append(next)
        }
        return path
    }

    /// The vector (P, Q) at the centres of a columns × rows grid of the box.
    static func vectorSamples(_ p: PlottedField, _ q: PlottedField, xLow: Double, xHigh: Double, yLow: Double, yHigh: Double,
                              columns: Int, rows: Int) -> [VectorSample] {
        var samples: [VectorSample] = []
        for column in 0..<columns {
            for row in 0..<rows {
                let x = xLow + (xHigh - xLow) * (Double(column) + 0.5) / Double(columns)
                let y = yLow + (yHigh - yLow) * (Double(row) + 0.5) / Double(rows)
                let dx = p.value(x, y), dy = q.value(x, y)
                if dx.isFinite, dy.isFinite { samples.append(VectorSample(x: x, y: y, dx: dx, dy: dy)) }
            }
        }
        return samples
    }

    /// A path along the field, in steps of fixed length, kept inside the box (fourth-order Runge–Kutta on the unit direction).
    static func flowPath(_ p: PlottedField, _ q: PlottedField, from start: Point2D, length: Double, steps: Int,
                         xLow: Double, xHigh: Double, yLow: Double, yHigh: Double) -> [Point2D] {
        func direction(_ x: Double, _ y: Double) -> Point2D? {
            let dx = p.value(x, y), dy = q.value(x, y)
            let size = hypot(dx, dy)
            guard dx.isFinite, dy.isFinite, size > 1e-9 else { return nil }
            return Point2D(x: dx / size, y: dy / size)
        }
        var path = [start]
        for _ in 0..<steps {
            guard let last = path.last, let k1 = direction(last.x, last.y),
                  let k2 = direction(last.x + length / 2 * k1.x, last.y + length / 2 * k1.y),
                  let k3 = direction(last.x + length / 2 * k2.x, last.y + length / 2 * k2.y),
                  let k4 = direction(last.x + length * k3.x, last.y + length * k3.y) else { break }
            let next = Point2D(x: last.x + length / 6 * (k1.x + 2 * k2.x + 2 * k3.x + k4.x),
                               y: last.y + length / 6 * (k1.y + 2 * k2.y + 2 * k3.y + k4.y))
            guard next.x >= xLow, next.x <= xHigh, next.y >= yLow, next.y <= yHigh else { break }
            path.append(next)
        }
        return path
    }

    /// ∬ f dA over {a ≤ x ≤ b, lower(x) ≤ y ≤ upper(x)} by Simpson's rule in each direction.
    static func doubleIntegral(_ integrand: PlottedField, lower: PlottedFunction, upper: PlottedFunction, a: Double, b: Double,
                               intervals: Int = 80) -> Double? {
        func simpson(_ f: (Double) -> Double, _ from: Double, _ to: Double) -> Double {
            let h = (to - from) / Double(intervals)
            var total = f(from) + f(to)
            for index in 1..<intervals { total += f(from + h * Double(index)) * (index % 2 == 0 ? 2 : 4) }
            return total * h / 3
        }
        let result = simpson({ x in simpson({ y in integrand.value(x, y) }, lower.value(x), upper.value(x)) }, a, b)
        return result.isFinite ? result : nil
    }

    /// Heights z = f(x, y) on the (n + 1) × (n + 1) grid of the box.
    static func surfaceGrid(_ field: PlottedField, xLow: Double, xHigh: Double, yLow: Double, yHigh: Double, n: Int) -> [[Double]] {
        (0...n).map { i in
            (0...n).map { j in field.value(xLow + (xHigh - xLow) * Double(i) / Double(n), yLow + (yHigh - yLow) * Double(j) / Double(n)) }
        }
    }

    static func cylindricalToCartesian(rho: Double, phi: Double, z: Double) -> (x: Double, y: Double, z: Double) {
        (rho * cos(phi), rho * sin(phi), z)
    }

    /// ISO convention: θ is measured from the +z axis, φ round the z axis from +x.
    static func sphericalToCartesian(r: Double, theta: Double, phi: Double) -> (x: Double, y: Double, z: Double) {
        (r * sin(theta) * cos(phi), r * sin(theta) * sin(phi), r * cos(theta))
    }

    /// The segments of the characteristic lines of a·uₓ + b·u_y = 0 from (x, 0) up to y = yMax, cut at the box's sides.
    static func characteristicSegments(a: Double, b: Double, starts: [Double], yMax: Double, xLow: Double, xHigh: Double) -> [Segment2D] {
        guard abs(b) > 1e-9 else { return [] }
        let slope = a / b
        return starts.compactMap { start in
            var top = yMax
            if abs(slope) > 1e-9 {
                let wall = slope > 0 ? xHigh : xLow
                top = min(yMax, (wall - start) / slope)
            }
            return top > 1e-9 ? Segment2D(x1: start, y1: 0, x2: start + slope * top, y2: top) : nil
        }
    }

    /// The lowest and highest value of f over the frame's box, nil when it is flat or undefined.
    static func fieldRange(_ field: PlottedField, in frame: PremadeFrame) -> ClosedRange<Double>? {
        var low = Double.infinity, high = -Double.infinity
        for i in 0...30 {
            for j in 0...20 {
                let x = frame.xLow + (frame.xHigh - frame.xLow) * Double(i) / 30
                let y = frame.yLow + (frame.yHigh - frame.yLow) * Double(j) / 20
                let value = field.value(x, y)
                if value.isFinite {
                    low = min(low, value)
                    high = max(high, value)
                }
            }
        }
        return high - low > 1e-9 ? low...high : nil
    }

    // MARK: Level curves

    func compileLevelCurves(title: String, language: String) -> Illustration? {
        guard let field = PlottedField(textParam("f")) else { return nil }
        let xLow = numberParam("xMin") ?? -3, xHigh = numberParam("xMax") ?? 3
        let yLow = numberParam("yMin") ?? -3, yHigh = numberParam("yMax") ?? 3
        guard xLow < xHigh, yLow < yHigh else { return nil }
        let frame = PremadeFrame.equalScale(minX: xLow, maxX: xHigh, minY: yLow, maxY: yHigh)
        guard let range = Self.fieldRange(field, in: frame) else { return nil }
        let low = range.lowerBound, high = range.upperBound
        let defaults: [Double] = (1...5).map { low + (high - low) * Double($0) / 6 }
        var levels = numbersParam("levels") ?? defaults
        guard (1...6).contains(levels.count) else { return nil }
        levels.sort()
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        var time = 0.6
        var drawn: [Double] = []
        for level in levels {
            let segments = Self.contourSegments(field, level: level, xLow: frame.xLow, xHigh: frame.xHigh, yLow: frame.yLow, yHigh: frame.yHigh)
            guard !segments.isEmpty else { continue }
            drawn.append(level)
            for segment in segments {
                canvas.line(frame.x(segment.x1), frame.y(segment.y1), frame.x(segment.x2), frame.y(segment.y2),
                            color: "accent", visible: Anim.after(time))
            }
            time += 0.8
        }
        guard !drawn.isEmpty else { return nil }
        let separator = canvas.words.decimalComma ? "; " : ", "
        canvas.caption("f(x, y) = " + drawn.map { canvas.number($0) }.joined(separator: separator), row: 0, color: "accent", visible: Anim.after(0.6))
        canvas.caption(canvas.say("Curvas de nível de f(x, y) = \(Self.pretty(field.text))", "Level curves of f(x, y) = \(Self.pretty(field.text))"),
                       row: 1, color: "white", visible: Anim.after(0.4))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: time + 0.4))
    }

    // MARK: Surface

    func compileSurface(title: String, language: String) -> Illustration? {
        guard let field = PlottedField(textParam("f")) else { return nil }
        let xLow = numberParam("xMin") ?? -2, xHigh = numberParam("xMax") ?? 2
        let yLow = numberParam("yMin") ?? -2, yHigh = numberParam("yMax") ?? 2
        let n = Int(numberParam("grid") ?? 10)
        guard xLow < xHigh, yLow < yHigh, (4...14).contains(n) else { return nil }
        let grid = Self.surfaceGrid(field, xLow: xLow, xHigh: xHigh, yLow: yLow, yHigh: yHigh, n: n)
        let flat = grid.flatMap { $0 }
        guard flat.allSatisfy({ $0.isFinite && abs($0) < 1e4 }), let zLow = flat.min(), let zHigh = flat.max() else { return nil }
        let xc = (xLow + xHigh) / 2, yc = (yLow + yHigh) / 2, zc = (zLow + zHigh) / 2
        let radius = max(hypot(hypot(max(xHigh - xc, xc - xLow), max(yHigh - yc, yc - yLow)), max(zHigh - zc, zc - zLow)), 1e-9)
        let k = 2.0 / radius
        let view = Projection3D(azimuth: -0.55, elevation: 0.42)
        let ca = cos(view.azimuth), sa = sin(view.azimuth), ce = cos(view.elevation), se = sin(view.elevation)
        guard let parsed = try? Expression(field.text) else { return nil }
        var canvas = FigureCanvas(language: language)
        let cx = 5.3, cy = 3.1
        func page(_ x: String, _ y: String, _ z: String) -> (x: String, y: String) {
            let across = "((\(x)))*\(Anim.n(ca)) - ((\(y)))*\(Anim.n(sa))"
            let depth = "((\(x)))*\(Anim.n(sa)) + ((\(y)))*\(Anim.n(ca))"
            return (
                "\(Anim.n(cx)) + \(Anim.n(k))*(\(across))",
                "\(Anim.n(cy)) + \(Anim.n(k))*(((\(z)))*\(Anim.n(ce)) + (\(depth))*\(Anim.n(se)))"
            )
        }
        var time = 0.4
        for direction in 0..<2 {
            for index in 0...n {
                let fixed = direction == 0
                    ? yLow + (yHigh - yLow) * Double(index) / Double(n)
                    : xLow + (xHigh - xLow) * Double(index) / Double(n)
                let height = direction == 0
                    ? parsed.text(replacing: ["x": "s", "y": Anim.lit(fixed)])
                    : parsed.text(replacing: ["x": Anim.lit(fixed), "y": "s"])
                let x = direction == 0 ? "(s) - \(Anim.lit(xc))" : "\(Anim.lit(fixed - xc))"
                let y = direction == 0 ? "\(Anim.lit(fixed - yc))" : "(s) - \(Anim.lit(yc))"
                let position = page(x, y, "(\(height)) - \(Anim.lit(zc))")
                let from = direction == 0 ? xLow : yLow, to = direction == 0 ? xHigh : yHigh
                let reach = "\(Anim.n(from)) + \(Anim.n(to - from))*\(Anim.ramp(time, time + 0.9))"
                canvas.curve(x: position.x, y: position.y, from: Anim.n(from), to: reach,
                             color: direction == 0 ? "accent" : "white", visible: Anim.after(time))
                time += 0.12
            }
            time += 0.3
        }
        canvas.caption("z = \(Self.pretty(field.text))", row: 1, color: "accent", visible: Anim.after(0.4))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: time + 0.4))
    }

    // MARK: Gradient field

    func compileGradientField(title: String, language: String) -> Illustration? {
        guard let field = PlottedField(textParam("f")) else { return nil }
        let xLow = numberParam("xMin") ?? -3, xHigh = numberParam("xMax") ?? 3
        let yLow = numberParam("yMin") ?? -3, yHigh = numberParam("yMax") ?? 3
        guard xLow < xHigh, yLow < yHigh else { return nil }
        let frame = PremadeFrame.equalScale(minX: xLow, maxX: xHigh, minY: yLow, maxY: yHigh)
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        // The level curves, faint, so the arrows can be seen crossing them at right angles.
        guard let range = Self.fieldRange(field, in: frame) else { return nil }
        let low = range.lowerBound, high = range.upperBound
        for step in 1...4 {
            let level = low + (high - low) * Double(step) / 5
            for segment in Self.contourSegments(field, level: level, xLow: frame.xLow, xHigh: frame.xHigh, yLow: frame.yLow, yHigh: frame.yHigh, columns: 30, rows: 18) {
                canvas.line(frame.x(segment.x1), frame.y(segment.y1), frame.x(segment.x2), frame.y(segment.y2), color: "muted")
            }
        }
        let columns = 11, rows = 5
        var arrows: [VectorSample] = []
        for column in 0..<columns {
            for row in 0..<rows {
                let x = frame.xLow + (frame.xHigh - frame.xLow) * (Double(column) + 0.5) / Double(columns)
                let y = frame.yLow + (frame.yHigh - frame.yLow) * (Double(row) + 0.5) / Double(rows)
                guard let slope = Self.gradient(field, at: x, y) else { continue }
                arrows.append(VectorSample(x: x, y: y, dx: slope.x, dy: slope.y))
            }
        }
        let arrowLength = 0.38
        for (index, sample) in arrows.enumerated() {
            let size = hypot(sample.dx, sample.dy)
            guard size > 1e-9 else { continue }
            let ux = sample.dx / size, uy = sample.dy / size
            let halfX = ux * arrowLength * frame.kx / 2, halfY = uy * arrowLength * frame.ky / 2
            let centreX = frame.x(sample.x), centreY = frame.y(sample.y)
            canvas.arrow(
                centreX - halfX, centreY - halfY, centreX + halfX, centreY + halfY,
                color: "second", visible: Anim.after(0.5 + 0.03 * Double(index))
            )
        }
        let end = 0.5 + 0.03 * Double(arrows.count)
        // A climber follows the gradient uphill.
        let startPoint: Point2D
        if let objects = objectsParam("start")?.first, let x = objects["x"]?.number, let y = objects["y"]?.number {
            startPoint = Point2D(x: x, y: y)
        } else {
            startPoint = Point2D(x: frame.xLow + (frame.xHigh - frame.xLow) * 0.25, y: frame.yLow + (frame.yHigh - frame.yLow) * 0.25)
        }
        guard startPoint.x >= frame.xLow, startPoint.x <= frame.xHigh, startPoint.y >= frame.yLow, startPoint.y <= frame.yHigh else { return nil }
        let path = Self.gradientAscent(field, from: startPoint, length: (frame.xHigh - frame.xLow) * 0.04, steps: 40,
                                       xLow: frame.xLow, xHigh: frame.xHigh, yLow: frame.yLow, yHigh: frame.yHigh)
        if path.count > 2 {
            let world = path.map { Point2D(x: frame.x($0.x), y: frame.y($0.y)) }
            let legs = min(14, world.count - 1)
            var sampled: [Point2D] = []
            for index in 0...legs { sampled.append(world[Int((Double(index) / Double(legs) * Double(world.count - 1)).rounded())]) }
            let duration = 3.2
            for index in 0..<legs {
                canvas.line(sampled[index].x, sampled[index].y, sampled[index + 1].x, sampled[index + 1].y, color: "accent",
                            visible: Anim.after(end + duration * Double(index) / Double(legs)))
            }
            let walk = Anim.walk(sampled, start: end, duration: duration)
            canvas.dot(walk.x, walk.y, color: "accent", visible: Anim.after(end))
            canvas.caption("f(x, y) = \(Self.pretty(field.text))", row: 1, color: "white", visible: Anim.after(0.35))
            canvas.label("∇f = (∂f/∂x, ∂f/∂y)", 1.0, 0.35, anchor: "leading", color: "second", visible: Anim.after(0.5))
            return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + duration + 0.4))
        }
        canvas.caption("f(x, y) = \(Self.pretty(field.text))", row: 1, color: "white", visible: Anim.after(0.35))
        canvas.label("∇f = (∂f/∂x, ∂f/∂y)", 1.0, 0.35, anchor: "leading", color: "second", visible: Anim.after(0.5))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6))
    }

    // MARK: Double integral

    func compileDoubleIntegral(title: String, language: String) -> Illustration? {
        guard let lower = PlottedFunction(textParam("lower")), let upper = PlottedFunction(textParam("upper")),
              let a = numberParam("a"), let b = numberParam("b"), b > a else { return nil }
        var values: [Double] = []
        for index in 0...60 {
            let x = a + (b - a) * Double(index) / 60
            let low = lower.value(x), high = upper.value(x)
            guard low.isFinite, high.isFinite, high >= low - 1e-9 else { return nil }
            values += [low, high]
        }
        let integrand = textParam("integrand").flatMap { PlottedField($0) }
        if textParam("integrand") != nil, integrand == nil { return nil }
        guard let difference = PlottedFunction("(\(upper.text(replacing: "x")))-(\(lower.text(replacing: "x")))"),
              let area = Self.integral(difference, a: a, b: b) else { return nil }
        var total = area
        if let integrand {
            guard let value = Self.doubleIntegral(integrand, lower: lower, upper: upper, a: a, b: b) else { return nil }
            total = value
        }
        let pad = (b - a) * 0.1
        let frame = PremadeFrame.fitting(values: values, xLow: a - pad, xHigh: b + pad, include: values + [0])
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        canvas.plot(lower, in: frame, from: a, to: b, color: "white", start: 0.4, end: 1.4)
        canvas.plot(upper, in: frame, from: a, to: b, color: "white", start: 0.4, end: 1.4)
        let strips = 40
        let width = (b - a) / Double(strips)
        for index in 0..<strips {
            let x = a + width * (Double(index) + 0.5)
            let low = lower.value(x), high = upper.value(x)
            guard high - low > 1e-9 else { continue }
            canvas.box(frame.x(x - width / 2), frame.y(low), width: width * frame.kx, height: (high - low) * frame.ky,
                       color: "accent", visible: Anim.after(1.6 + 3.0 * Double(index) / Double(strips)))
        }
        let end = 4.8
        let named = a + (b - a) * 0.7
        canvas.labelBeside("y = \(Self.pretty(upper.text))", frame.x(named), frame.y(upper.value(named)), color: "white", visible: Anim.after(1.4))
        canvas.labelBeside("y = \(Self.pretty(lower.text))", frame.x(named), frame.y(lower.value(named)), color: "white", visible: Anim.after(1.4))
        let shown = Anim.after(end)
        if integrand != nil {
            canvas.caption("∬ f dA = \(canvas.number(total))", row: 0, color: "accent", visible: shown)
        } else {
            canvas.caption("\(canvas.say("Área", "Area")) = \(canvas.number(total))", row: 0, color: "accent", visible: shown)
        }
        canvas.caption("\(canvas.number(a)) ≤ x ≤ \(canvas.number(b)),  g₁(x) ≤ y ≤ g₂(x)", row: 1, color: "white", visible: Anim.after(0.4))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: end + 0.6))
    }

    // MARK: Cylindrical and spherical coordinates

    func compileCoordinates(title: String, language: String) -> Illustration? {
        let system = textParam("system") ?? "cylindrical"
        guard ["cylindrical", "spherical"].contains(system) else { return nil }
        let degrees = Double.pi / 180
        let point: (x: Double, y: Double, z: Double)
        let spherical = system == "spherical"
        let azimuth: Double
        if spherical {
            guard let r = numberParam("r"), r > 0, let theta = numberParam("theta"), (0...180).contains(theta),
                  let phi = numberParam("phi") else { return nil }
            point = Self.sphericalToCartesian(r: r, theta: theta * degrees, phi: phi * degrees)
            azimuth = phi * degrees
        } else {
            guard let rho = numberParam("rho"), rho > 0, let phi = numberParam("phi"), let z = numberParam("z") else { return nil }
            point = Self.cylindricalToCartesian(rho: rho, phi: phi * degrees, z: z)
            azimuth = phi * degrees
        }
        let view = Projection3D(azimuth: -0.5, elevation: 0.35)
        let reach = max(abs(point.x), abs(point.y), abs(point.z), hypot(point.x, point.y)) * 1.35
        let k = 2.3 / max(reach, 1e-9)
        let origin = Point2D(x: 4.6, y: 2.5)
        func world(_ x: Double, _ y: Double, _ z: Double) -> Point2D {
            let page = view.project(x, y, z)
            return Point2D(x: origin.x + page.x * k, y: origin.y + page.y * k)
        }
        func worldText(_ x: String, _ y: String, _ z: String) -> (x: String, y: String) {
            let across = "(\(x))*\(Anim.n(cos(view.azimuth))) - (\(y))*\(Anim.n(sin(view.azimuth)))"
            let depth = "(\(x))*\(Anim.n(sin(view.azimuth))) + (\(y))*\(Anim.n(cos(view.azimuth)))"
            return ("\(Anim.n(origin.x)) + \(Anim.n(k))*(\(across))",
                    "\(Anim.n(origin.y)) + \(Anim.n(k))*((\(z))*\(Anim.n(cos(view.elevation))) + (\(depth))*\(Anim.n(sin(view.elevation))))")
        }
        var canvas = FigureCanvas(language: language)
        for (name, x, y, z) in [("x", reach, 0.0, 0.0), ("y", 0.0, reach, 0.0), ("z", 0.0, 0.0, reach)] {
            let tip = world(x, y, z)
            canvas.arrow(origin.x, origin.y, tip.x, tip.y, color: "muted")
            canvas.label(name, tip.x + (name == "z" ? 0.2 : 0.18), tip.y + (name == "z" ? 0.1 : -0.12), anchor: "leading", color: "white")
        }
        let p = world(point.x, point.y, point.z)
        let foot = world(point.x, point.y, 0)
        let angle = azimuth
        let planar = hypot(point.x, point.y)
        // The arc of φ in the xy plane, at about 40 % of the way out.
        let arcRadius = max(planar, reach * 0.25) * 0.45
        let arcSweep = angle
        var time = 0.6
        func arc(_ x: String, _ y: String, _ z: String, to: Double, from start: Double = 0, color: String, at begin: Double) {
            let position = worldText(x, y, z)
            let sweep = "\(Anim.n(start)) + (\(Anim.n(to - start)))*\(Anim.ramp(begin, begin + 0.8))"
            canvas.curve(x: position.x, y: position.y, from: Anim.n(start), to: sweep, color: color)
        }
        let drawn = Anim.after(time)
        // φ: round the z axis, in the plane.
        if abs(arcSweep) > 1e-6 {
            arc("\(Anim.n(arcRadius))*cos(s)", "\(Anim.n(arcRadius))*sin(s)", "0", to: arcSweep, color: "second", at: time)
            let middle = world(arcRadius * cos(arcSweep / 2), arcRadius * sin(arcSweep / 2), 0)
            canvas.labelBeside("φ", middle.x, middle.y, color: "second", visible: Anim.after(time + 0.8))
        }
        time += 1.0
        if spherical {
            // OP, then θ between the z axis and OP.
            let reachNow = Anim.ramp(time, time + 0.8)
            canvas.line(origin.x, origin.y, "\(Anim.n(origin.x)) + \(Anim.n(p.x - origin.x))*\(reachNow)",
                        "\(Anim.n(origin.y)) + \(Anim.n(p.y - origin.y))*\(reachNow)", color: "accent")
            let r = hypot(planar, point.z)
            canvas.labelBeside("r", (origin.x + p.x) / 2, (origin.y + p.y) / 2, color: "accent", visible: Anim.after(time + 0.8))
            time += 1.0
            let theta = atan2(planar, point.z)
            let radiusT = r * 0.4
            arc("\(Anim.n(radiusT))*sin(s)*\(Anim.n(cos(angle)))", "\(Anim.n(radiusT))*sin(s)*\(Anim.n(sin(angle)))", "\(Anim.n(radiusT))*cos(s)",
                to: theta, color: "second", at: time)
            let mark = world(radiusT * sin(theta / 2) * cos(angle), radiusT * sin(theta / 2) * sin(angle), radiusT * cos(theta / 2))
            canvas.labelBeside("θ", mark.x, mark.y, color: "second", visible: Anim.after(time + 0.8))
            time += 1.0
            let footReach = Anim.ramp(time, time + 0.8)
            canvas.line(p.x, p.y, "\(Anim.n(p.x)) + \(Anim.n(foot.x - p.x))*\(footReach)", "\(Anim.n(p.y)) + \(Anim.n(foot.y - p.y))*\(footReach)",
                        color: "muted", dashed: true)
            canvas.line(origin.x, origin.y, "\(Anim.n(origin.x)) + \(Anim.n(foot.x - origin.x))*\(footReach)",
                        "\(Anim.n(origin.y)) + \(Anim.n(foot.y - origin.y))*\(footReach)", color: "muted", dashed: true)
            time += 1.0
        } else {
            // ρ along the plane, then z up to P.
            let along = Anim.ramp(time, time + 0.8)
            canvas.line(origin.x, origin.y, "\(Anim.n(origin.x)) + \(Anim.n(foot.x - origin.x))*\(along)",
                        "\(Anim.n(origin.y)) + \(Anim.n(foot.y - origin.y))*\(along)", color: "accent")
            canvas.labelBeside("ρ", (origin.x + foot.x) / 2, (origin.y + foot.y) / 2, color: "accent", visible: Anim.after(time + 0.8))
            time += 1.0
            let up = Anim.ramp(time, time + 0.8)
            canvas.line(foot.x, foot.y, "\(Anim.n(foot.x)) + \(Anim.n(p.x - foot.x))*\(up)", "\(Anim.n(foot.y)) + \(Anim.n(p.y - foot.y))*\(up)",
                        color: "accent", dashed: true)
            canvas.labelBeside("z", (foot.x + p.x) / 2, (foot.y + p.y) / 2, color: "accent", visible: Anim.after(time + 0.8))
            time += 1.0
        }
        canvas.dot(p.x, p.y, color: "accent", visible: drawn)
        let numbers: String
        if spherical {
            numbers = "(" + canvas.list([canvas.number(numberParam("r") ?? 0), canvas.number(numberParam("theta") ?? 0) + "°",
                                         canvas.number(numberParam("phi") ?? 0) + "°"]) + ")"
        } else {
            numbers = "(" + canvas.list([canvas.number(numberParam("rho") ?? 0), canvas.number(numberParam("phi") ?? 0) + "°",
                                         canvas.number(numberParam("z") ?? 0)]) + ")"
        }
        canvas.labelBeside("P", p.x, p.y + 0.1, color: "white", visible: drawn)
        canvas.caption("P = \(numbers)  =  (" + canvas.list([canvas.number(point.x), canvas.number(point.y), canvas.number(point.z)]) + ")",
                       row: 0, color: "accent", visible: Anim.after(time))
        canvas.caption(spherical ? "(r, θ, φ)" : "(ρ, φ, z)", row: 1, color: "white", visible: Anim.after(0.4))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: time + 0.4))
    }

    // MARK: Vector field

    func compileVectorField(title: String, language: String) -> Illustration? {
        guard let p = PlottedField(textParam("P")), let q = PlottedField(textParam("Q")) else { return nil }
        let xLow = numberParam("xMin") ?? -3, xHigh = numberParam("xMax") ?? 3
        let yLow = numberParam("yMin") ?? -3, yHigh = numberParam("yMax") ?? 3
        guard xLow < xHigh, yLow < yHigh else { return nil }
        let frame = PremadeFrame.equalScale(minX: xLow, maxX: xHigh, minY: yLow, maxY: yHigh)
        let columns = 11, rows = 5
        let samples = Self.vectorSamples(p, q, xLow: frame.xLow, xHigh: frame.xHigh, yLow: frame.yLow, yHigh: frame.yHigh, columns: columns, rows: rows)
        let strongest = samples.map { hypot($0.dx, $0.dy) }.max() ?? 0
        guard strongest > 1e-9 else { return nil }
        var canvas = FigureCanvas(language: language)
        canvas.axes(frame)
        for sample in samples {
            let size = hypot(sample.dx, sample.dy)
            guard size > 1e-9 else { continue }
            let length = max(0.12, 0.62 * size / strongest)
            let ux = sample.dx * frame.kx, uy = sample.dy * frame.ky
            let norm = hypot(ux, uy)
            let column = Int(((sample.x - frame.xLow) / (frame.xHigh - frame.xLow) * Double(columns)).rounded(.down))
            canvas.arrow(frame.x(sample.x) - ux / norm * length / 2, frame.y(sample.y) - uy / norm * length / 2,
                         frame.x(sample.x) + ux / norm * length / 2, frame.y(sample.y) + uy / norm * length / 2,
                         color: "white", visible: Anim.after(0.4 + 0.12 * Double(column)))
        }
        let end = 0.4 + 0.12 * Double(columns)
        var seeds = [Point2D(x: 1, y: 0)]
        if let objects = objectsParam("seeds") {
            seeds = []
            for object in objects {
                guard let x = object["x"]?.number, let y = object["y"]?.number else { return nil }
                seeds.append(Point2D(x: x, y: y))
            }
        }
        guard (1...2).contains(seeds.count) else { return nil }
        var finish = end
        for (index, seed) in seeds.enumerated() {
            let path = Self.flowPath(p, q, from: seed, length: (frame.xHigh - frame.xLow) * 0.012, steps: 50,
                                     xLow: frame.xLow, xHigh: frame.xHigh, yLow: frame.yLow, yHigh: frame.yHigh)
            guard path.count > 3 else { continue }
            let world = path.map { Point2D(x: frame.x($0.x), y: frame.y($0.y)) }
            let legs = min(40, world.count - 1)
            var sampled: [Point2D] = []
            for step in 0...legs { sampled.append(world[Int((Double(step) / Double(legs) * Double(world.count - 1)).rounded())]) }
            let duration = 3.6
            for step in 0..<legs {
                canvas.line(sampled[step].x, sampled[step].y, sampled[step + 1].x, sampled[step + 1].y, color: index == 0 ? "accent" : "second",
                            visible: Anim.after(end + duration * Double(step) / Double(legs)))
            }
            let walk = Anim.walk(sampled, start: end, duration: duration)
            canvas.dot(walk.x, walk.y, color: index == 0 ? "accent" : "second", visible: Anim.after(end))
            finish = end + duration
        }
        canvas.caption("F = (\(Self.pretty(p.text)),  \(Self.pretty(q.text)))", row: 0, color: "accent", visible: Anim.after(0.3))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: finish + 0.4))
    }

    // MARK: Characteristics of a first-order PDE

    func compileCharacteristics(title: String, language: String) -> Illustration? {
        guard let a = numberParam("a"), let b = numberParam("b"), abs(b) > 1e-9 else { return nil }
        let profileText = textParam("phi") ?? "exp(-x^2)"
        guard let profile = PlottedFunction(profileText) else { return nil }
        let xLow = numberParam("xMin") ?? -3, xHigh = numberParam("xMax") ?? 3
        let yMax = numberParam("yMax") ?? 3
        let count = Int(numberParam("lines") ?? 7)
        guard xLow < xHigh, yMax > 0, (2...12).contains(count) else { return nil }
        let slope = a / b
        // Left: the (x, y) plane with the characteristics. Right: u along x at y = 0 and at y₁.
        let plane = PremadeFrame(xLow: xLow, xHigh: xHigh, yLow: 0, yHigh: yMax, left: 1.1, right: 4.9, bottom: 1.35, top: 5.0)
        var canvas = FigureCanvas(language: language)
        canvas.axes(plane, ticks: true)
        let starts = (0..<count).map { xLow + (xHigh - xLow) * Double($0) / Double(count - 1) }
        let segments = Self.characteristicSegments(a: a, b: b, starts: starts, yMax: yMax, xLow: xLow, xHigh: xHigh)
        guard !segments.isEmpty else { return nil }
        for (index, segment) in segments.enumerated() {
            let reach = Anim.ramp(0.5 + 0.15 * Double(index), 2.2 + 0.15 * Double(index))
            let x = plane.x(segment.x1), y = plane.y(segment.y1)
            canvas.line(x, y, "\(Anim.n(x)) + \(Anim.n(plane.x(segment.x2) - x))*\(reach)", "\(Anim.n(y)) + \(Anim.n(plane.y(segment.y2) - y))*\(reach)",
                        color: "accent")
        }
        // The profile and where it has been carried to at y₁.
        var values: [Double] = []
        for index in 0...100 { values.append(profile.value(xLow + (xHigh - xLow) * Double(index) / 100)) }
        guard let peak = values.filter(\.isFinite).max(), let valley = values.filter(\.isFinite).min() else { return nil }
        // y₁ is chosen so the carried profile stays inside the box.
        let y1 = abs(slope) < 1e-9 ? yMax * 0.75 : min(yMax * 0.75, 0.35 * (xHigh - xLow) / abs(slope))
        let shift = slope * y1
        let low = min(valley, 0), high = max(peak, low + 1e-6)
        let shifted = PlottedFunction(profile.text(replacing: "x - \(Anim.lit(shift))"))
        guard let carried = shifted else { return nil }
        let curves = PremadeFrame(xLow: xLow, xHigh: xHigh, yLow: low - (high - low) * 0.1, yHigh: high + (high - low) * 0.2,
                                  left: 5.9, right: 9.4, bottom: 1.35, top: 5.0)
        canvas.arrow(curves.left, curves.y(0), curves.right + 0.2, curves.y(0), color: "muted")
        canvas.label("x", curves.right + 0.05, curves.y(0) + 0.3, anchor: "trailing", color: "white")
        canvas.label("u", curves.left + 0.15, curves.top - 0.1, anchor: "leading", color: "white")
        canvas.plot(profile, in: curves, from: xLow, to: xHigh, color: "white", start: 0.5, end: 1.6)
        canvas.plot(carried, in: curves, from: xLow, to: xHigh, color: "second", start: 3.2, end: 4.6)
        canvas.label("u(x, 0)", 6.6, 0.5, anchor: "center", color: "white", visible: Anim.after(1.6))
        canvas.label("u(x, y₁)", 8.5, 0.5, anchor: "center", color: "second", visible: Anim.after(3.2))
        canvas.caption("u(x, y₁) = u(x − \(canvas.number(slope))·y₁, 0)", row: 0, color: "second", visible: Anim.after(4.6))
        // The carried profile's peak has moved by the same amount.
        var peakX = xLow
        var best = -Double.infinity
        for index in 0...200 {
            let x = xLow + (xHigh - xLow) * Double(index) / 200
            let value = profile.value(x)
            if value.isFinite, value > best { best = value; peakX = x }
        }
        if peakX + shift >= xLow, peakX + shift <= xHigh, abs(shift) > 1e-6 {
            let level = curves.y(best) + 0.2
            let reach = Anim.ramp(4.6, 5.2)
            canvas.arrow(curves.x(peakX), level, "\(Anim.n(curves.x(peakX))) + \(Anim.n(curves.x(peakX + shift) - curves.x(peakX)))*\(reach)", level,
                         color: "second")
        }
        // The plane's own level y₁.
        let level = plane.y(y1)
        let across = Anim.ramp(2.6, 3.2)
        canvas.line(plane.left, level, "\(Anim.n(plane.left)) + \(Anim.n(plane.right - plane.left))*\(across)", level, color: "second", dashed: true)
        canvas.label("y₁", plane.left + 0.12, level + 0.28, anchor: "leading", color: "second", visible: Anim.after(3.2))
        let pde = "\(canvas.number(a)) ∂u/∂x + \(canvas.number(b)) ∂u/∂y = 0"
        canvas.label(pde, 3.0, 0.5, anchor: "center", color: "accent", visible: Anim.after(0.4))
        return canvas.illustration(title: title, duration: Anim.duration(endingAt: 5.8))
    }
}
